import Combine
import Foundation
import UIKit

struct SyncStatus: Equatable {
  var status: Bool
  var message: String
}

struct SyncKeyInfo: Codable, Equatable {
  let clientId: String
  let key: String
  let serverName: String
}

enum SyncClientError: Error, Equatable {
  case connectServiceFailed
  case getServiceIdFailed
  case missingAuthCode
  case authFailed
  case blockedIp
  case disconnected
  case timeout
  case remote(String)
  case unknownHandler(String)

  var message: String {
    switch self {
    case .connectServiceFailed: return "Connect service failed"
    case .getServiceIdFailed: return "Get service id failed"
    case .missingAuthCode: return "Missing auth code"
    case .authFailed: return "Auth failed"
    case .blockedIp: return "Blocked IP"
    case .disconnected: return "disconnected"
    case .timeout: return "timeout"
    case .remote(let message): return message
    case .unknownHandler(let name): return "\(name) is not defined"
    }
  }
}

enum PingWatchdog {
  static let timeout: TimeInterval = 31

  static func isExpired(last: Date, now: Date) -> Bool {
    now.timeIntervalSince(last) >= timeout
  }
}

// MARK: - List wire codec

struct SyncMusicInfo: Decodable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let albumName: String?
  let picUrl: String?
  let meta: [String: JSONValue]

  enum CodingKeys: String, CodingKey {
    case id, name, singer, source, interval, albumName, picUrl, meta
  }

  init(_ info: MusicInfo) {
    id = info.id
    name = info.name
    singer = info.singer
    source = info.source
    interval = info.interval
    albumName = info.albumName
    picUrl = info.picUrl
    meta = info.meta
  }

  var musicInfo: MusicInfo {
    MusicInfo(id: id, name: name, singer: singer, source: source, interval: interval, albumName: albumName, picUrl: picUrl, meta: meta)
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    name = try container.decode(String.self, forKey: .name)
    singer = try container.decode(String.self, forKey: .singer)
    source = try container.decode(String.self, forKey: .source)
    interval = try container.decodeIfPresent(String.self, forKey: .interval)
    albumName = try container.decodeIfPresent(String.self, forKey: .albumName)
    picUrl = try container.decodeIfPresent(String.self, forKey: .picUrl)
    meta = try container.decodeIfPresent([String: JSONValue].self, forKey: .meta) ?? [:]
  }
}

struct SyncUserList: Decodable {
  let id: String
  let name: String
  let source: String?
  let sourceListId: String?
  let locationUpdateTime: Int?
  let list: [SyncMusicInfo]
}

struct SyncListData: Decodable {
  var defaultList: [SyncMusicInfo]
  var loveList: [SyncMusicInfo]
  var userList: [SyncUserList]
}

private enum SyncJSON {
  static func string(_ value: String) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes]
    return String(data: try encoder.encode(value), encoding: .utf8) ?? "\"\""
  }
}

@MainActor
enum SyncListCodec {
  static func listData(from library: UserLibraryStore) -> SyncListData {
    listData(playlists: library.playlists)
  }

  static func listData(playlists: [UserPlaylist]) -> SyncListData {
    let love = playlists.first(where: { $0.isLoved })?.songs ?? []
    let defaultSongs = playlists.first(where: { $0.id == UserLibraryStore.defaultID })?.songs ?? []
    let users = playlists.filter { !$0.isLoved && $0.id != UserLibraryStore.defaultID }
    return SyncListData(
      defaultList: defaultSongs.map(SyncMusicInfo.init),
      loveList: love.map(SyncMusicInfo.init),
      userList: users.map { playlist in
        SyncUserList(
          id: LxmcImporter.exportListID(playlist.id),
          name: playlist.name,
          source: playlist.source,
          sourceListId: playlist.sourceListId,
          locationUpdateTime: nil,
          list: playlist.songs.map(SyncMusicInfo.init)
        )
      }
    )
  }

  // JSONEncoder 不保证键序；md5 交换要求与 Android JSON.stringify 的插入序一致，故手写有序序列化
  static func encode(_ data: SyncListData) throws -> Data {
    var json = "{\"defaultList\":\(try encodeSongs(data.defaultList))"
    json += ",\"loveList\":\(try encodeSongs(data.loveList))"
    json += ",\"userList\":["
    json += try data.userList.map { user in
      var entry = "{\"id\":\(try SyncJSON.string(user.id)),\"name\":\(try SyncJSON.string(user.name))"
      if let source = user.source { entry += ",\"source\":\(try SyncJSON.string(source))" }
      if let sourceListId = user.sourceListId { entry += ",\"sourceListId\":\(try SyncJSON.string(sourceListId))" }
      if let locationUpdateTime = user.locationUpdateTime { entry += ",\"locationUpdateTime\":\(locationUpdateTime)" }
      entry += ",\"list\":\(try encodeSongs(user.list))}"
      return entry
    }.joined(separator: ",")
    json += "]}"
    return Data(json.utf8)
  }

  private static func encodeSongs(_ songs: [SyncMusicInfo]) throws -> String {
    let metaEncoder = JSONEncoder()
    metaEncoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let entries = try songs.map { song in
      var entry = "{\"id\":\(try SyncJSON.string(song.id))"
      entry += ",\"name\":\(try SyncJSON.string(song.name))"
      entry += ",\"singer\":\(try SyncJSON.string(song.singer))"
      entry += ",\"source\":\(try SyncJSON.string(song.source))"
      if let interval = song.interval { entry += ",\"interval\":\(try SyncJSON.string(interval))" }
      if let albumName = song.albumName { entry += ",\"albumName\":\(try SyncJSON.string(albumName))" }
      if let picUrl = song.picUrl { entry += ",\"picUrl\":\(try SyncJSON.string(picUrl))" }
      let meta = String(data: try metaEncoder.encode(song.meta), encoding: .utf8) ?? "{}"
      entry += ",\"meta\":\(meta)}"
      return entry
    }.joined(separator: ",")
    return "[" + entries + "]"
  }

  static func decode(_ data: Data) throws -> SyncListData {
    try JSONDecoder().decode(SyncListData.self, from: data)
  }

  static func apply(_ data: SyncListData, to library: UserLibraryStore) {
    var playlists: [UserPlaylist] = [
      UserPlaylist(id: UserLibraryStore.loveID, name: "我的收藏", songs: data.loveList.map(\.musicInfo), isLoved: true),
      UserPlaylist(id: UserLibraryStore.defaultID, name: "试听列表", songs: data.defaultList.map(\.musicInfo)),
    ]
    for user in data.userList {
      let id = LxmcImporter.mappedListID(user.id)
      guard id != UserLibraryStore.loveID, id != UserLibraryStore.defaultID else { continue }
      playlists.append(UserPlaylist(
        id: id,
        name: user.name,
        songs: user.list.map(\.musicInfo),
        source: user.source,
        sourceListId: user.sourceListId
      ))
    }
    library.replace(with: UserLibrarySnapshot(playlists: playlists))
  }
}

// MARK: - Client

@MainActor
final class SyncClient: ObservableObject {
  static let authKeysKey = "sync.authKeys"

  @Published private(set) var status = SyncStatus(status: false, message: "")

  private let transport: SyncTransport
  private let library: UserLibraryStore
  private let dislike: DislikeStore
  private let defaults: UserDefaults
  private let deviceName: () -> String
  private let keyPairProvider: () throws -> (publicKey: String, privateKey: String)
  private let selectSyncMode: (String, String) async -> String

  private var running = false
  private var urlInfo: SyncUrlInfo?
  private var keyInfo: SyncKeyInfo?
  private var connection: WSConnection?
  private var receiveTask: Task<Void, Never>?
  private var pingTask: Task<Void, Never>?
  private var reconnectTask: Task<Void, Never>?
  private var lastPing = Date()
  private var pingExpired = false
  private var failedNum = 0
  private var listReady = false
  private var dislikeReady = false
  private var applyingRemote = false
  private var callCounter = 0
  private var pending: [String: CheckedContinuation<JSONValue?, Error>] = [:]
  private var timeoutTasks: [String: Task<Void, Never>] = [:]
  private var listSendQueue: Task<Void, Never> = Task {}
  private var dislikeSendQueue: Task<Void, Never> = Task {}
  private var cancellables: Set<AnyCancellable> = []

  init(
    transport: SyncTransport,
    library: UserLibraryStore,
    dislike: DislikeStore,
    defaults: UserDefaults = .standard,
    deviceName: @escaping () -> String = { UIDevice.current.name },
    keyPairProvider: @escaping () throws -> (publicKey: String, privateKey: String) = SyncCrypto.generateKeyPair,
    selectSyncMode: @escaping (String, String) async -> String = { _, _ in "cancel" }
  ) {
    self.transport = transport
    self.library = library
    self.dislike = dislike
    self.defaults = defaults
    self.deviceName = deviceName
    self.keyPairProvider = keyPairProvider
    self.selectSyncMode = selectSyncMode
    library.$playlists.dropFirst().removeDuplicates().sink { [weak self] playlists in
      self?.pushLocalListOverwrite(playlists)
    }.store(in: &cancellables)
    dislike.$rules.dropFirst().removeDuplicates().sink { [weak self] rules in
      self?.pushLocalDislikeOverwrite(rules)
    }.store(in: &cancellables)
  }

  // MARK: Lifecycle

  func start(host: String, authCode: String?) async throws {
    stop()
    running = true
    status = SyncStatus(status: false, message: "Connecting...")
    do {
      let info = SyncProtocol.parseUrl(host)
      let hello = try await transport.httpGet(url: "\(info.httpProtocol)//\(info.hostPath)/hello", headers: [:])
      guard try SyncProtocol.helloVerdict(hello.text) else { throw SyncClientError.connectServiceFailed }
      let idResponse = try await transport.httpGet(url: "\(info.httpProtocol)//\(info.hostPath)/id", headers: [:])
      guard idResponse.text.hasPrefix(SyncProtocol.idPrefix) else { throw SyncClientError.getServiceIdFailed }
      let serverId = String(idResponse.text.dropFirst(SyncProtocol.idPrefix.count))
      guard !serverId.isEmpty else { throw SyncClientError.getServiceIdFailed }
      let keyInfo = try await auth(urlInfo: info, serverId: serverId, authCode: authCode)
      self.urlInfo = info
      self.keyInfo = keyInfo
      failedNum = 0
      try await connectSocket()
    } catch {
      running = false
      status = SyncStatus(status: false, message: errorMessage(error))
      throw error
    }
  }

  func stop() {
    running = false
    reconnectTask?.cancel()
    reconnectTask = nil
    pingTask?.cancel()
    pingTask = nil
    receiveTask?.cancel()
    receiveTask = nil
    connection?.close(code: 1000)
    connection = nil
    listReady = false
    dislikeReady = false
    failAllPending(error: SyncClientError.disconnected)
    status = SyncStatus(status: false, message: "")
  }

  // MARK: Auth

  private func auth(urlInfo: SyncUrlInfo, serverId: String, authCode: String?) async throws -> SyncKeyInfo {
    if let authCode, !authCode.isEmpty {
      return try await codeAuth(urlInfo: urlInfo, serverId: serverId, authCode: authCode)
    }
    guard let stored = storedKeyInfo(serverId: serverId) else { throw SyncClientError.missingAuthCode }
    try await keyAuth(urlInfo: urlInfo, keyInfo: stored)
    return stored
  }

  private func codeAuth(urlInfo: SyncUrlInfo, serverId: String, authCode: String) async throws -> SyncKeyInfo {
    let key = SyncCrypto.deriveKey(authCode: authCode)
    let pair = try keyPairProvider()
    let pubBody = pair.publicKey
      .replacingOccurrences(of: "-----BEGIN PUBLIC KEY-----", with: "")
      .replacingOccurrences(of: "-----END PUBLIC KEY-----", with: "")
      .replacingOccurrences(of: "\n", with: "")
    guard let msg = SyncCrypto.aesEncrypt(
      "\(SyncProtocol.authMsg)\n\(pubBody)\n\(deviceName())\nlx_music_mobile",
      key: key
    ) else { throw SyncClientError.authFailed }
    let (text, code) = try await transport.httpGet(
      url: "\(urlInfo.httpProtocol)//\(urlInfo.hostPath)/ah",
      headers: ["m": msg]
    )
    if text == "Blocked IP" { throw SyncClientError.blockedIp }
    if text == "Auth failed" || code != 200 { throw SyncClientError.authFailed }
    guard let decrypted = SyncCrypto.rsaDecrypt(text, privateKeyPEM: pair.privateKey),
          let info = try? JSONDecoder().decode(SyncKeyInfo.self, from: Data(decrypted.utf8)) else {
      throw SyncClientError.authFailed
    }
    persistKeyInfo(info, serverId: serverId)
    return info
  }

  private func keyAuth(urlInfo: SyncUrlInfo, keyInfo: SyncKeyInfo) async throws {
    guard let msg = SyncCrypto.aesEncrypt(SyncProtocol.authMsg + deviceName(), key: keyInfo.key) else {
      throw SyncClientError.authFailed
    }
    let (text, code) = try await transport.httpGet(
      url: "\(urlInfo.httpProtocol)//\(urlInfo.hostPath)/ah",
      headers: ["i": keyInfo.clientId, "m": msg]
    )
    guard code == 200, SyncCrypto.aesDecrypt(text, key: keyInfo.key) == SyncProtocol.helloMsg else {
      throw SyncClientError.authFailed
    }
  }

  private func storedKeyInfo(serverId: String) -> SyncKeyInfo? {
    guard let data = defaults.data(forKey: Self.authKeysKey),
          let keys = try? JSONDecoder().decode([String: SyncKeyInfo].self, from: data) else { return nil }
    return keys[serverId]
  }

  private func persistKeyInfo(_ info: SyncKeyInfo, serverId: String) {
    var keys: [String: SyncKeyInfo] = [:]
    if let data = defaults.data(forKey: Self.authKeysKey),
       let stored = try? JSONDecoder().decode([String: SyncKeyInfo].self, from: data) {
      keys = stored
    }
    keys[serverId] = info
    defaults.set(try? JSONEncoder().encode(keys), forKey: Self.authKeysKey)
  }

  // MARK: Socket

  private func connectSocket() async throws {
    guard let urlInfo, let keyInfo else { throw SyncClientError.disconnected }
    guard let connectEnc = SyncCrypto.aesEncrypt(SyncProtocol.msgConnect, key: keyInfo.key) else {
      throw SyncClientError.authFailed
    }
    let clientId = keyInfo.clientId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? keyInfo.clientId
    let token = connectEnc.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? connectEnc
    let url = "\(urlInfo.wsProtocol)//\(urlInfo.hostPath)/socket?i=\(clientId)&t=\(token)"
    let connection = try await transport.wsConnect(url: url)
    self.connection = connection
    listReady = false
    dislikeReady = false
    pingExpired = false
    lastPing = Date()
    status = SyncStatus(status: false, message: "Wait syncing...")
    startPingWatchdog()
    receiveTask = Task { [weak self] in
      await self?.receiveLoop(connection)
    }
  }

  private func receiveLoop(_ connection: WSConnection) async {
    while running {
      do {
        let frame = try await connection.receive()
        if frame == "ping" {
          lastPing = Date()
          continue
        }
        let text = try SyncFrame.decode(frame)
        guard let message = try? JSONDecoder().decode(IncomingMessage.self, from: Data(text.utf8)) else {
          connection.close(code: 4100)
          continue
        }
        await handle(message)
      } catch {
        handleClose(error)
        return
      }
    }
  }

  private func handleClose(_ error: Error) {
    pingTask?.cancel()
    pingTask = nil
    listReady = false
    dislikeReady = false
    connection = nil
    failAllPending(error: SyncClientError.disconnected)
    guard running else {
      status = SyncStatus(status: false, message: "")
      return
    }
    if pingExpired {
      pingExpired = false
      scheduleReconnect()
      return
    }
    var code: Int?
    if let transportError = error as? SyncTransportError, case .closed(let closeCode) = transportError {
      code = closeCode
    }
    switch code {
    case 1000:
      status = SyncStatus(status: false, message: "")
    case 4100:
      if status.message.isEmpty || status.message == "Wait syncing..." {
        status = SyncStatus(status: false, message: "failed")
      }
    default:
      scheduleReconnect()
    }
  }

  private func scheduleReconnect() {
    guard running else { return }
    failedNum += 1
    status = SyncStatus(status: false, message: "Try reconnnect... (\(failedNum))")
    let waitMs = SyncProtocol.backoffMs(failedNum: failedNum)
    reconnectTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: UInt64(waitMs) * 1_000_000)
      guard !Task.isCancelled, let self, self.running else { return }
      do {
        try await self.connectSocket()
      } catch {
        self.scheduleReconnect()
      }
    }
  }

  private func startPingWatchdog() {
    pingTask?.cancel()
    pingTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard let self, self.running else { return }
        if PingWatchdog.isExpired(last: self.lastPing, now: Date()) {
          self.pingExpired = true
          self.connection?.close(code: 4100)
          return
        }
      }
    }
  }

  // MARK: RPC

  private struct IncomingMessage: Decodable {
    let name: String
    let path: [String]?
    let error: String?
    let data: JSONValue?
  }

  private func handle(_ message: IncomingMessage) async {
    if let path = message.path, !path.isEmpty {
      await handleCall(name: message.name, path: path, args: message.data?.arrayValue ?? [])
    } else if let continuation = pending.removeValue(forKey: message.name) {
      timeoutTasks.removeValue(forKey: message.name)?.cancel()
      if let error = message.error {
        continuation.resume(throwing: SyncClientError.remote(error))
      } else {
        continuation.resume(returning: message.data)
      }
    }
  }

  func call(path: [String], data: [JSONValue]) async throws -> JSONValue? {
    let argsJSON = String(data: try JSONEncoder().encode(data), encoding: .utf8) ?? "[]"
    return try await callRaw(path: path, argsJSON: argsJSON)
  }

  private func callRaw(path: [String], argsJSON: String) async throws -> JSONValue? {
    guard connection != nil else { throw SyncClientError.disconnected }
    callCounter += 1
    let name = path.joined(separator: ".") + "__" + String(callCounter) + String(Int.random(in: 0..<1000))
    let pathJSON = String(data: try JSONEncoder().encode(path), encoding: .utf8) ?? "[]"
    let json = "{\"name\":\(try SyncJSON.string(name)),\"path\":\(pathJSON),\"data\":\(argsJSON)}"
    return try await withCheckedThrowingContinuation { continuation in
      pending[name] = continuation
      timeoutTasks[name] = Task { [weak self] in
        try? await Task.sleep(nanoseconds: 120_000_000_000)
        guard !Task.isCancelled else { return }
        self?.failPending(name: name, error: SyncClientError.timeout)
      }
      Task { [weak self] in
        do {
          try await self?.sendFrame(json)
        } catch {
          self?.failPending(name: name, error: error)
        }
      }
    }
  }

  private func failPending(name: String, error: Error) {
    timeoutTasks.removeValue(forKey: name)?.cancel()
    pending.removeValue(forKey: name)?.resume(throwing: error)
  }

  private func failAllPending(error: Error) {
    for task in timeoutTasks.values { task.cancel() }
    timeoutTasks.removeAll()
    for continuation in pending.values { continuation.resume(throwing: error) }
    pending.removeAll()
  }

  private func sendFrame(_ json: String) async throws {
    guard let connection else { throw SyncClientError.disconnected }
    try await connection.send(try SyncFrame.encode(json))
  }

  private func handleCall(name: String, path: [String], args: [JSONValue]) async {
    do {
      let result = try await route(path: path, args: args)
      try await respond(name: name, error: nil, dataJSON: result)
    } catch {
      try? await respond(name: name, error: errorMessage(error), dataJSON: nil)
    }
  }

  private func respond(name: String, error: String?, dataJSON: String?) async throws {
    var json = "{\"name\":\(try SyncJSON.string(name))"
    if let error {
      json += ",\"error\":\(try SyncJSON.string(error))"
    } else {
      json += ",\"error\":null"
      if let dataJSON { json += ",\"data\":\(dataJSON)" }
    }
    json += "}"
    try await sendFrame(json)
  }

  private func route(path: [String], args: [JSONValue]) async throws -> String? {
    switch path.joined(separator: ".") {
    case "getEnabledFeatures":
      return "{\"list\":1,\"dislike\":1}"
    case "finished":
      failedNum = 0
      status = SyncStatus(status: true, message: "")
      return nil
    case "list_sync_get_md5":
      return try SyncJSON.string(SyncCrypto.md5Hex(currentListJSON()))
    case "list_sync_get_sync_mode":
      return try SyncJSON.string(await selectSyncMode(keyInfo?.serverName ?? "", "list"))
    case "list_sync_get_list_data":
      return try currentListJSON()
    case "list_sync_set_list_data":
      try applyRemoteList(args.first)
      return nil
    case "list_sync_finished":
      listReady = true
      return nil
    case "dislike_sync_get_md5":
      let rules = dislike.rules.canonical.trimmingCharacters(in: .whitespacesAndNewlines)
      return try SyncJSON.string(SyncCrypto.md5Hex(rules))
    case "dislike_sync_get_sync_mode":
      return try SyncJSON.string(await selectSyncMode(keyInfo?.serverName ?? "", "dislike"))
    case "dislike_sync_get_list_data":
      return try SyncJSON.string(dislike.rules.canonical)
    case "dislike_sync_set_list_data":
      guard case .string(let text)? = args.first else { throw SyncClientError.remote("invalid dislike data") }
      applyingRemote = true
      dislike.overwrite(text)
      applyingRemote = false
      return nil
    case "dislike_sync_finished":
      dislikeReady = true
      return nil
    case "onListSyncAction":
      try handleRemoteListAction(args.first)
      return nil
    case "onDislikeSyncAction":
      try handleRemoteDislikeAction(args.first)
      return nil
    default:
      throw SyncClientError.unknownHandler(path.last ?? "")
    }
  }

  // MARK: Modules

  private func currentListJSON() throws -> String {
    let data = try SyncListCodec.encode(SyncListCodec.listData(from: library))
    guard let json = String(data: data, encoding: .utf8) else { throw SyncClientError.remote("invalid list data") }
    return json
  }

  private func applyRemoteList(_ value: JSONValue?) throws {
    guard let value else { throw SyncClientError.remote("invalid list data") }
    let listData = try SyncListCodec.decode(JSONEncoder().encode(value))
    applyingRemote = true
    SyncListCodec.apply(listData, to: library)
    applyingRemote = false
  }

  private func handleRemoteListAction(_ value: JSONValue?) throws {
    guard let object = value?.objectValue, case .string(let action)? = object["action"] else {
      throw SyncClientError.remote("invalid list sync action")
    }
    switch action {
    case "list_data_overwrite":
      try applyRemoteList(object["data"])
    default:
      throw SyncClientError.remote("unknown list sync action")
    }
  }

  private func handleRemoteDislikeAction(_ value: JSONValue?) throws {
    guard let object = value?.objectValue, case .string(let action)? = object["action"] else {
      throw SyncClientError.remote("invalid dislike sync action")
    }
    applyingRemote = true
    switch action {
    case "dislike_data_overwrite":
      guard case .string(let text)? = object["data"] else { break }
      dislike.overwrite(text)
    case "dislike_music_add":
      for item in object["data"]?.arrayValue ?? [] {
        guard let name = item.objectValue?["name"]?.stringValue,
              let singer = item.objectValue?["singer"]?.stringValue else { continue }
        dislike.add(name: name, singer: singer)
      }
    case "dislike_music_clear":
      dislike.overwrite("")
    default:
      applyingRemote = false
      throw SyncClientError.remote("unknown dislike sync action")
    }
    applyingRemote = false
  }

  private func pushLocalListOverwrite(_ playlists: [UserPlaylist]) {
    guard running, listReady, !applyingRemote, connection != nil else { return }
    guard let json = (try? SyncListCodec.encode(SyncListCodec.listData(playlists: playlists)))
      .flatMap({ String(data: $0, encoding: .utf8) }) else { return }
    let argsJSON = "[{\"action\":\"list_data_overwrite\",\"data\":\(json)}]"
    let previous = listSendQueue
    listSendQueue = Task { [weak self] in
      await previous.value
      do {
        _ = try await self?.callRaw(path: ["onListSyncAction"], argsJSON: argsJSON)
      } catch {
        self?.listReady = false
        self?.connection?.close(code: 4100)
      }
    }
  }

  private func pushLocalDislikeOverwrite(_ rules: DislikeRules) {
    guard running, dislikeReady, !applyingRemote, connection != nil else { return }
    guard let dataJSON = try? SyncJSON.string(rules.canonical) else { return }
    let argsJSON = "[{\"action\":\"dislike_data_overwrite\",\"data\":\(dataJSON)}]"
    let previous = dislikeSendQueue
    dislikeSendQueue = Task { [weak self] in
      await previous.value
      do {
        _ = try await self?.callRaw(path: ["onDislikeSyncAction"], argsJSON: argsJSON)
      } catch {
        self?.dislikeReady = false
        self?.connection?.close(code: 4100)
      }
    }
  }

  // MARK: Helpers

  private func errorMessage(_ error: Error) -> String {
    if let error = error as? SyncClientError { return error.message }
    if let error = error as? SyncProtocolError {
      switch error {
      case .highServiceVersion: return "Sync server version too high, please upgrade app to latest"
      case .lowServiceVersion: return "Sync server version too low, please upgrade server to latest"
      }
    }
    return error.localizedDescription
  }
}