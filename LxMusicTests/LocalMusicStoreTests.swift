import XCTest
@testable import LxMusic

@MainActor
final class LocalMusicStoreTests: XCTestCase {
  private var root: URL!
  private var source: URL!
  private var directory: URL!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    source = root.appendingPathComponent("source", isDirectory: true)
    directory = root.appendingPathComponent("library", isDirectory: true)
    try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root)
  }

  private func makeFile(_ name: String, bytes: Int = 16) throws -> URL {
    let url = source.appendingPathComponent(name)
    try Data(repeating: 0x41, count: bytes).write(to: url)
    return url
  }

  func testImportsAudioAndParsesName() throws {
    let store = LocalMusicStore(directory: directory)
    let url = try makeFile("周杰伦 - 晴天.mp3")

    XCTAssertEqual(store.importFiles([url]), 1)
    XCTAssertEqual(store.songs.count, 1)
    XCTAssertEqual(store.songs[0].name, "晴天")
    XCTAssertEqual(store.songs[0].singer, "周杰伦")
    XCTAssertEqual(store.songs[0].source, "local")
    XCTAssertNotNil(store.url(for: store.songs[0]))
  }

  func testFallsBackToFileNameWithoutSinger() throws {
    let store = LocalMusicStore(directory: directory)
    let url = try makeFile("intro.flac")

    store.importFiles([url])
    XCTAssertEqual(store.songs.first?.name, "intro")
    XCTAssertEqual(store.songs.first?.singer, "本地音乐")
  }

  func testIgnoresUnsupportedFiles() throws {
    let store = LocalMusicStore(directory: directory)
    let url = try makeFile("notes.txt")

    XCTAssertEqual(store.importFiles([url]), 0)
    XCTAssertTrue(store.songs.isEmpty)
  }

  func testReimportingSameFileOverwrites() throws {
    let store = LocalMusicStore(directory: directory)
    let url = try makeFile("track.mp3", bytes: 8)
    store.importFiles([url])
    let second = try makeFile("track.mp3", bytes: 32)

    XCTAssertEqual(store.importFiles([second]), 1)
    XCTAssertEqual(store.songs.count, 1)

    let copied = try Data(contentsOf: directory.appendingPathComponent("track.mp3"))
    XCTAssertEqual(copied.count, 32)
  }

  func testDeleteRemovesFileAndSong() throws {
    let store = LocalMusicStore(directory: directory)
    store.importFiles([try makeFile("gone.mp3")])
    XCTAssertEqual(store.songs.count, 1)

    store.delete(store.songs[0])
    XCTAssertTrue(store.songs.isEmpty)
    XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("gone.mp3").path))
  }

  func testReloadPicksUpExistingFiles() throws {
    _ = try makeFile("a.mp3")
    try FileManager.default.copyItem(
      at: source.appendingPathComponent("a.mp3"),
      to: directory.appendingPathComponent("a.mp3")
    )
    let store = LocalMusicStore(directory: directory)
    XCTAssertEqual(store.songs.map(\.id), ["a.mp3"])
  }

  func testProviderReturnsLocalFileURL() async throws {
    let store = LocalMusicStore(directory: directory)
    store.importFiles([try makeFile("local.mp3")])

    let settings = UserDefaults(suiteName: UUID().uuidString)!
    let remote = ScriptSourceManager(
      scriptStore: ScriptStore(directory: root.appendingPathComponent("scripts")),
      httpClient: HTTPClient(),
      preloadScript: "",
      bundledScript: nil,
      defaults: settings
    )
    let provider = LocalAwareSourceProvider(remote: remote, local: store)

    let url = try await provider.musicURL(for: store.songs[0])
    XCTAssertEqual(url.lastPathComponent, "local.mp3")
    XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, directory.standardizedFileURL)
  }
}
