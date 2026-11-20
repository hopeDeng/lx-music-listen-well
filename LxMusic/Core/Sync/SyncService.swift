import Foundation

@MainActor
final class SyncService: ObservableObject {
  enum Status: Equatable {
    case idle
    case working(String)
    case success(String)
    case failure(String)
  }

  static let configurationKey = "sync.webdav.configuration"
  static let lastSyncKey = "sync.webdav.lastSync"

  @Published private(set) var status: Status = .idle
  @Published private(set) var lastSyncedAt: Date?
  @Published var configuration: WebDAVConfiguration {
    didSet { persistConfiguration() }
  }

  private let library: UserLibraryStore
  private let transfer: WebDAVTransferring
  private let defaults: UserDefaults

  init(
    library: UserLibraryStore,
    transfer: WebDAVTransferring = URLSessionWebDAVTransfer(),
    defaults: UserDefaults = .standard
  ) {
    self.library = library
    self.transfer = transfer
    self.defaults = defaults

    if let data = defaults.data(forKey: Self.configurationKey),
       let stored = try? JSONDecoder().decode(WebDAVConfiguration.self, from: data) {
      configuration = stored
    } else {
      configuration = WebDAVConfiguration()
    }

    if defaults.object(forKey: Self.lastSyncKey) != nil {
      lastSyncedAt = Date(timeIntervalSince1970: defaults.double(forKey: Self.lastSyncKey))
    }
  }

  var isBusy: Bool {
    if case .working = status { return true }
    return false
  }

  func upload() async {
    guard !isBusy else { return }
    guard configuration.resolvedURL() != nil else {
      status = .failure(WebDAVError.invalidConfiguration.localizedDescription)
      return
    }

    status = .working("正在上传…")
    do {
      let snapshot = library.snapshot
      let data = try JSONEncoder().encode(snapshot)
      try await transfer.upload(data, configuration: configuration)
      markSynced()
      status = .success(
        "已上传 \(snapshot.playlists.count) 个歌单、\(snapshot.recent.count) 首最近播放"
      )
    } catch {
      status = .failure("上传失败：\(error.localizedDescription)")
    }
  }

  func download() async {
    guard !isBusy else { return }
    guard configuration.resolvedURL() != nil else {
      status = .failure(WebDAVError.invalidConfiguration.localizedDescription)
      return
    }

    status = .working("正在下载…")
    do {
      guard let data = try await transfer.download(configuration: configuration) else {
        status = .failure("远端还没有备份文件，请先上传一次")
        return
      }
      let snapshot = try JSONDecoder().decode(UserLibrarySnapshot.self, from: data)
      let added = library.merge(snapshot)
      markSynced()
      status = .success(
        "已合并远端数据：新增 \(added.playlists) 个歌单、\(added.songs) 首歌"
      )
    } catch {
      status = .failure("下载或合并失败：\(error.localizedDescription)")
    }
  }

  func clearStatus() {
    status = .idle
  }

  private func markSynced() {
    let now = Date()
    lastSyncedAt = now
    defaults.set(now.timeIntervalSince1970, forKey: Self.lastSyncKey)
  }

  private func persistConfiguration() {
    guard let data = try? JSONEncoder().encode(configuration) else { return }
    defaults.set(data, forKey: Self.configurationKey)
  }
}
