import Foundation
import XCTest
@testable import LxMusic

@MainActor
final class SyncClientE2ETests: XCTestCase {
  func testFullSyncAgainstMockServer() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["SYNC_E2E"] == "1", "set SYNC_E2E=1 with Tools/sync-mock running")
    let port = ProcessInfo.processInfo.environment["SYNC_E2E_PORT"] ?? "9527"

    let suiteName = "SyncClientE2E.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
    let library = UserLibraryStore(directory: directory)
    library.add(MusicInfo(id: "local1", name: "Local Song", singer: "Local", source: "kw"), to: UserLibraryStore.defaultID)
    let dislike = DislikeStore(settings: LxSettings(defaults: defaults))
    dislike.overwrite("local@rule")
    defer {
      defaults.removePersistentDomain(forName: suiteName)
      try? FileManager.default.removeItem(at: directory)
    }

    let client = SyncClient(
      transport: URLSessionSyncTransport(),
      library: library,
      dislike: dislike,
      defaults: defaults,
      deviceName: { "iPhone" },
      selectSyncMode: { _, _ in "overwrite_local_remote" }
    )
    try await client.start(host: "http://127.0.0.1:\(port)", authCode: "123456")

    let deadline = Date().addingTimeInterval(20)
    while !client.status.status {
      if Date() > deadline { XCTFail("handshake did not reach connected: \(client.status)"); client.stop(); return }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    XCTAssertEqual(client.status.message, "")

    while library.playlist(id: "mock_list") == nil {
      if Date() > deadline { XCTFail("mock list data did not overwrite library"); client.stop(); return }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    XCTAssertEqual(library.playlist(id: "mock_list")?.name, "Mock List")
    XCTAssertEqual(library.lovedSongs.map(\.id), ["mock_love0"])
    XCTAssertEqual(library.defaultList.songs.map(\.id), ["mock_default0"])

    let stored = try XCTUnwrap(defaults.data(forKey: "sync.authKeys"))
    let keys = try JSONDecoder().decode([String: SyncKeyInfo].self, from: stored)
    XCTAssertEqual(keys["mock1"], SyncKeyInfo(clientId: "c1", key: SyncCrypto.deriveKey(authCode: "123456"), serverName: "Mock"))

    let transport = URLSessionSyncTransport()
    let (stateText, code) = try await transport.httpGet(url: "http://127.0.0.1:\(port)/state", headers: [:])
    XCTAssertEqual(code, 200)
    let state = try XCTUnwrap(try JSONDecoder().decode(JSONValue.self, from: Data(stateText.utf8)).objectValue)
    XCTAssertEqual(state["md5Matched"], .bool(true))
    XCTAssertEqual(state["listDataSet"], .bool(true))
    XCTAssertEqual(state["listFinished"], .bool(true))
    XCTAssertEqual(state["mode"], .string("overwrite_local_remote"))
    XCTAssertEqual(state["features"], .object(["list": .number(1), "dislike": .number(1)]))
    XCTAssertEqual(state["dislikeFinished"], .bool(true))

    client.stop()
    let stopDeadline = Date().addingTimeInterval(5)
    while client.status.status {
      if Date() > stopDeadline { XCTFail("status did not reset after stop"); return }
      try await Task.sleep(nanoseconds: 50_000_000)
    }
  }
}