import Foundation

struct FavoriteSongList: Codable, Identifiable, Equatable {
  enum Kind: String, Codable {
    case songList
    case board
  }

  let source: String
  let listID: String
  var name: String
  var cover: String?
  var subtitle: String?
  var kind: Kind
  var createdAt: Date

  var id: String { "\(kind.rawValue)#\(source)#\(listID)" }
}

@MainActor
final class FavoriteSongListStore: ObservableObject {
  @Published private(set) var items: [FavoriteSongList] = []

  private let fileManager = FileManager.default
  private let directory: URL

  init(directory: URL? = nil) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/Library", isDirectory: true)
    self.directory = base
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
    load()
  }

  func contains(source: String, listID: String, kind: FavoriteSongList.Kind) -> Bool {
    items.contains {
      $0.source == source && $0.listID == listID && $0.kind == kind
    }
  }

  @discardableResult
  func toggle(
    source: String,
    listID: String,
    name: String,
    cover: String?,
    subtitle: String?,
    kind: FavoriteSongList.Kind
  ) -> Bool {
    if let index = items.firstIndex(where: {
      $0.source == source && $0.listID == listID && $0.kind == kind
    }) {
      items.remove(at: index)
      save()
      return false
    }

    items.insert(
      FavoriteSongList(
        source: source,
        listID: listID,
        name: name,
        cover: cover,
        subtitle: subtitle,
        kind: kind,
        createdAt: Date()
      ),
      at: 0
    )
    save()
    return true
  }

  func remove(at offsets: IndexSet) {
    items.remove(atOffsets: offsets)
    save()
  }

  private var dataURL: URL {
    directory.appendingPathComponent("favorites.json")
  }

  private func load() {
    guard let raw = try? Data(contentsOf: dataURL),
          let decoded = try? JSONDecoder().decode([FavoriteSongList].self, from: raw) else {
      return
    }
    items = decoded
  }

  private func save() {
    guard let raw = try? JSONEncoder().encode(items) else { return }
    try? raw.write(to: dataURL, options: .atomic)
  }
}
