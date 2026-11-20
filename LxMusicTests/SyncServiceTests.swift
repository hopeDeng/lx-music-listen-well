import XCTest
@testable import LxMusic

private final class FakeWebDAVTransfer: WebDAVTransferring {
  var uploads: [Data] = []
  var downloadResult: Data?
  var uploadError: Error?
  var downloadError: Error?
  private(set) var configurations: [WebDAVConfiguration] = []

  func upload(_ data: Data, configuration: WebDAVConfiguration) async throws {
    configurations.append(configuration)
    if let uploadError { throw uploadError }
    uploads.append(data)
  }

  func download(configuration: WebDAVConfiguration) async throws -> Data? {
    configurations.append(configuration)
    if let downloadError { throw downloadError }
    return downloadResult
  }
}

@MainActor
final class SyncServiceTests: XCTestCase {
  private var directory: URL!
  private var defaults: UserDefaults!
  private let suiteName = "SyncServiceTests"

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defaults.removePersistentDomain(forName: suiteName)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
    defaults.removePersistentDomain(forName: suiteName)
  }

  private func song(_ id: String) -> MusicInfo {
    MusicInfo(id: id, name: "歌曲\(id)", singer: "歌手", source: "kw")
  }

  private func makeService(
    _ transfer: FakeWebDAVTransfer
  ) -> (SyncService, UserLibraryStore) {
    let library = UserLibraryStore(directory: directory)
    let service = SyncService(library: library, transfer: transfer, defaults: defaults)
    service.configuration = WebDAVConfiguration(serverURL: "https://dav.test/")
    return (service, library)
  }

  func testUploadSendsSnapshot() async throws {
    let transfer = FakeWebDAVTransfer()
    let (service, library) = makeService(transfer)
    library.toggleLove(song("1"))
    library.recordRecent(song("2"))

    await service.upload()

    XCTAssertEqual(transfer.uploads.count, 1)
    let snapshot = try JSONDecoder().decode(
      UserLibrarySnapshot.self,
      from: try XCTUnwrap(transfer.uploads.first)
    )
    XCTAssertEqual(snapshot.playlists.first?.songs.map(\.id), ["1"])
    XCTAssertEqual(snapshot.recent.map(\.id), ["2"])
    XCTAssertTrue(transfer.configurations.first?.serverURL == "https://dav.test/")
    guard case .success = service.status else {
      return XCTFail("expected success, got \(service.status)")
    }
    XCTAssertNotNil(service.lastSyncedAt)
    XCTAssertNotNil(defaults.object(forKey: SyncService.lastSyncKey))
  }

  func testDownloadMergesRemoteSnapshot() async throws {
    let transfer = FakeWebDAVTransfer()
    let (service, library) = makeService(transfer)
    library.toggleLove(song("local"))

    let remote = UserLibrarySnapshot(
      playlists: [
        UserPlaylist(
          id: UserLibraryStore.loveID,
          name: "我的收藏",
          songs: [song("local"), song("remote")],
          isLoved: true
        ),
        UserPlaylist(id: "p1", name: "远端歌单", songs: [song("r2")]),
      ],
      recent: [song("remote")]
    )
    transfer.downloadResult = try JSONEncoder().encode(remote)

    await service.download()

    XCTAssertEqual(library.lovedSongs.map(\.id), ["local", "remote"])
    XCTAssertEqual(library.playlist(id: "p1")?.songs.map(\.id), ["r2"])
    XCTAssertEqual(library.recent.map(\.id), ["remote"])
    guard case .success(let text) = service.status else {
      return XCTFail("expected success, got \(service.status)")
    }
    XCTAssertTrue(text.contains("新增 1 个歌单"))
    XCTAssertEqual(transfer.uploads.count, 0)
  }

  func testDownloadMissingRemoteFileFails() async {
    let transfer = FakeWebDAVTransfer()
    transfer.downloadResult = nil
    let (service, library) = makeService(transfer)
    library.toggleLove(song("local"))

    await service.download()

    guard case .failure(let text) = service.status else {
      return XCTFail("expected failure, got \(service.status)")
    }
    XCTAssertTrue(text.contains("还没有备份文件"))
    XCTAssertEqual(library.lovedSongs.map(\.id), ["local"])
  }

  func testUploadFailurePropagatesMessage() async {
    let transfer = FakeWebDAVTransfer()
    transfer.uploadError = WebDAVError.unauthorized(401)
    let (service, _) = makeService(transfer)

    await service.upload()

    guard case .failure(let text) = service.status else {
      return XCTFail("expected failure, got \(service.status)")
    }
    XCTAssertTrue(text.contains("认证失败"))
    XCTAssertNil(service.lastSyncedAt)
  }

  func testUnconfiguredServiceDoesNotCallTransfer() async {
    let transfer = FakeWebDAVTransfer()
    let library = UserLibraryStore(directory: directory)
    let service = SyncService(library: library, transfer: transfer, defaults: defaults)

    await service.upload()

    guard case .failure(let text) = service.status else {
      return XCTFail("expected failure, got \(service.status)")
    }
    XCTAssertTrue(text.contains("WebDAV"))
    XCTAssertTrue(transfer.configurations.isEmpty)
  }

  func testConfigurationPersistsAcrossInstances() {
    let transfer = FakeWebDAVTransfer()
    let (service, library) = makeService(transfer)
    service.configuration = WebDAVConfiguration(
      serverURL: "https://dav.test/remote/",
      username: "hope",
      password: "secret",
      remotePath: "/backup/library.json"
    )

    let reloaded = SyncService(
      library: UserLibraryStore(directory: directory),
      transfer: transfer,
      defaults: defaults
    )

    XCTAssertEqual(reloaded.configuration.serverURL, "https://dav.test/remote/")
    XCTAssertEqual(reloaded.configuration.username, "hope")
    XCTAssertEqual(reloaded.configuration.password, "secret")
    XCTAssertEqual(reloaded.configuration.remotePath, "/backup/library.json")
    XCTAssertEqual(library.lovedSongs.count, 0)
  }

  func testConfigurationURLBuilding() throws {
    let configuration = WebDAVConfiguration(
      serverURL: "https://dav.test/remote.php/dav/files/hope",
      remotePath: "/lx-music/library.json"
    )
    XCTAssertEqual(
      configuration.resolvedURL()?.absoluteString,
      "https://dav.test/remote.php/dav/files/hope/lx-music/library.json"
    )

    let trailing = WebDAVConfiguration(
      serverURL: "https://dav.test/files/",
      remotePath: "lx-music/library.json"
    )
    XCTAssertEqual(
      trailing.resolvedURL()?.absoluteString,
      "https://dav.test/files/lx-music/library.json"
    )

    XCTAssertNil(WebDAVConfiguration(serverURL: "  ").resolvedURL())
  }

  func testAuthorizationHeader() throws {
    let configuration = WebDAVConfiguration(
      serverURL: "https://dav.test/",
      username: "hope",
      password: "secret"
    )
    let header = try XCTUnwrap(configuration.authorizationHeader)
    XCTAssertTrue(header.hasPrefix("Basic "))
    let encoded = String(header.dropFirst("Basic ".count))
    XCTAssertEqual(Data(base64Encoded: encoded), "hope:secret".data(using: .utf8))
    XCTAssertNil(WebDAVConfiguration().authorizationHeader)
  }
}
