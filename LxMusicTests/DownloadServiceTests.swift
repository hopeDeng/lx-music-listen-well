import XCTest
@testable import LxMusic

@MainActor
private final class FakeURLSource: SourceURLProviding {
  var isLoaded = true
  var url = URL(string: "https://cdn.test/song.mp3")!
  var error: Error?

  func musicURL(for song: MusicInfo) async throws -> URL {
    if let error { throw error }
    return url
  }
}

private final class FakeDownloader: FileDownloading {
  var mimeType: String? = "audio/mpeg"
  var error: Error?
  var fileURL: URL

  init(fileURL: URL) {
    self.fileURL = fileURL
  }

  func download(from url: URL) async throws -> (file: URL, mimeType: String?) {
    if let error { throw error }
    return (fileURL, mimeType)
  }
}

@MainActor
final class DownloadServiceTests: XCTestCase {
  private var root: URL!
  private var library: URL!
  private var tempFile: URL!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    library = root.appendingPathComponent("library", isDirectory: true)
    try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    tempFile = root.appendingPathComponent("download.bin")
    try Data(repeating: 0x42, count: 24).write(to: tempFile)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root)
  }

  private func song(_ id: String = "1", source: String = "kw") -> MusicInfo {
    MusicInfo(id: id, name: "晴天", singer: "周杰伦", source: source)
  }

  private func waitUntil(timeout: TimeInterval = 1, _ condition: @escaping () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
  }

  func testInferExtensionPrefersPathExtension() {
    let url = URL(string: "https://cdn.test/a.flac?token=1")!
    XCTAssertEqual(DownloadService.inferExtension(mimeType: "audio/mpeg", url: url), "flac")
  }

  func testInferExtensionUsesMimeType() {
    let url = URL(string: "https://cdn.test/stream")!
    XCTAssertEqual(DownloadService.inferExtension(mimeType: "audio/mp4", url: url), "m4a")
    XCTAssertEqual(DownloadService.inferExtension(mimeType: "audio/flac", url: url), "flac")
    XCTAssertEqual(DownloadService.inferExtension(mimeType: nil, url: url), "mp3")
  }

  func testFileNameSanitizesInvalidCharacters() {
    let weird = MusicInfo(id: "1", name: "a/b:c*?", singer: "x\\y", source: "kw")
    XCTAssertEqual(DownloadService.fileName(for: weird, ext: "mp3"), "x_y - a_b_c__.mp3")
  }

  func testDownloadSavesFileAndToasts() async {
    let store = LocalMusicStore(directory: library)
    let source = FakeURLSource()
    let downloader = FakeDownloader(fileURL: tempFile)
    let service = DownloadService(sources: source, local: store, downloader: downloader)

    service.download(song())
    await waitUntil { store.songs.count == 1 }

    XCTAssertEqual(store.songs.first?.name, "晴天")
    XCTAssertEqual(store.songs.first?.singer, "周杰伦")
    XCTAssertEqual(service.toast, "已保存到本地音乐")
    XCTAssertTrue(service.downloadingIDs.isEmpty)
    XCTAssertTrue(service.isDownloaded(song()))
  }

  func testDownloadFailureToastsError() async {
    let store = LocalMusicStore(directory: library)
    let source = FakeURLSource()
    let downloader = FakeDownloader(fileURL: tempFile)
    downloader.error = URLError(.notConnectedToInternet)
    let service = DownloadService(sources: source, local: store, downloader: downloader)

    service.download(song())
    await waitUntil { service.toast != nil }

    XCTAssertTrue(service.toast?.hasPrefix("下载失败") == true)
    XCTAssertTrue(store.songs.isEmpty)
    XCTAssertTrue(service.downloadingIDs.isEmpty)
  }

  func testDownloadRejectsLocalSong() {
    let store = LocalMusicStore(directory: library)
    let service = DownloadService(
      sources: FakeURLSource(),
      local: store,
      downloader: FakeDownloader(fileURL: tempFile)
    )
    service.download(song(source: "local"))
    XCTAssertEqual(service.toast, "本地歌曲无需下载")
    XCTAssertTrue(service.isDownloaded(song(source: "local")))
  }
}
