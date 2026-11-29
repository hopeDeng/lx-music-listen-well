import SwiftUI

// MARK: - 预览容器工厂

enum PreviewContainer {
  @MainActor
  static func make() -> AppContainer {
    let container = AppContainer(preview: ())
    seedSampleSongs(into: container)
    return container
  }

  @MainActor
  private static func seedSampleSongs(into container: AppContainer) {
    let samples = [
      MusicInfo(id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
                interval: "04:29", albumName: "叶惠美"),
      MusicInfo(id: "p2", name: "海阔天空", singer: "Beyond", source: "wy",
                interval: "05:26", albumName: "乐与怒"),
      MusicInfo(id: "p3", name: "稻香", singer: "周杰伦", source: "wy",
                interval: "03:43", albumName: "魔杰座"),
    ]
    for song in samples { container.library.add(song, to: UserLibraryStore.defaultID) }
  }
}

// MARK: - 预览用在线服务 fake（返回固定数据，不访问网络）

func previewSong(_ id: String, _ name: String, _ singer: String) -> OnlineSong {
  OnlineSong(
    raw: [
      "songmid": .string(id),
      "name": .string(name),
      "singer": .string(singer),
      "source": .string("wy"),
      "interval": .string("04:00"),
    ],
    fallbackSource: "wy"
  )
}

func previewList(_ id: String, _ name: String) -> OnlineSongList {
  OnlineSongList(
    raw: ["id": .string(id), "name": .string(name), "source": .string("wy"),
          "playCount": .string("12.3万")],
    fallbackSource: "wy"
  )
}

struct PreviewFakeSearchService: OnlineSearching {
  func search(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    OnlineSearchResult(
      list: [previewSong("s1", "晴天", "周杰伦"), previewSong("s2", "稻香", "周杰伦")],
      allPage: 1, total: 2, limit: limit, source: source
    )
  }
  func tipSearch(keyword: String) async throws -> [String] { ["晴天", "稻香"] }
  func hotSearch(source: String) async throws -> [String] { ["晴天", "海阔天空", "稻香"] }
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    OnlineSongListResult(
      list: [previewList("l1", "华语经典"), previewList("l2", "深夜单曲")],
      allPage: 1, total: 2, limit: limit, source: source
    )
  }
}

struct PreviewFakeArtistService: OnlineArtistProviding {
  func artistSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineArtistSearchResult {
    let artist = OnlineArtist(
      raw: ["id": .string("artist-1"), "name": .string(text), "source": .string(source)],
      fallbackSource: source
    )
    return OnlineArtistSearchResult(
      list: [artist], allPage: 1, total: 1, limit: limit, source: source
    )
  }
  func artistDetail(source: String, artist: OnlineArtist) async throws -> OnlineArtistDetail {
    OnlineArtistDetail(
      raw: [
        "name": .string(artist.name),
        "desc": .string("华语歌手"),
        "infos": .array([.object(["label": .string("地区"), "value": .string("中国台湾")])]),
      ],
      fallbackSource: source,
      fallback: artist
    )
  }
  func artistSongs(source: String, artist: OnlineArtist, page: Int, limit: Int) async throws -> OnlineSearchResult {
    OnlineSearchResult(
      list: [previewSong("s1", "晴天", artist.name), previewSong("s2", "稻香", artist.name)],
      allPage: 1,
      total: 2,
      limit: limit,
      source: source
    )
  }
  func artistAlbums(source: String, artist: OnlineArtist, page: Int, limit: Int) async throws -> OnlineSongListResult {
    OnlineSongListResult(
      list: [previewList("l1", "叶惠美")],
      allPage: 1,
      total: 1,
      limit: limit,
      source: source
    )
  }
  func artistAlbumSongs(
    source: String,
    artist: OnlineArtist,
    album: OnlineSongList,
    page: Int,
    limit: Int
  ) async throws -> OnlineSearchResult {
    OnlineSearchResult(
      list: [previewSong("s1", "晴天", artist.name)],
      allPage: 1,
      total: 1,
      limit: limit,
      source: source
    )
  }
}

struct PreviewFakeSongListService: OnlineSongListProviding {
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    OnlineSongListResult(
      list: [previewList("l1", "华语经典"), previewList("l2", "深夜单曲")],
      allPage: 1, total: 2, limit: limit, source: source
    )
  }
  func songListTags(source: String) async throws -> OnlineSongListTagInfo {
    OnlineSongListTagInfo(tags: [], hotTag: [])
  }
  func songListByTag(
    source: String, sortId: String, tagId: String, page: Int, limit: Int
  ) async throws -> OnlineSongListResult {
    OnlineSongListResult(list: [], allPage: 1, total: 0, limit: limit, source: source)
  }
  func songListDetail(source: String, id: String, page: Int, limit: Int) async throws -> OnlineSongListDetail {
    OnlineSongListDetail(
      list: [previewSong("s1", "晴天", "周杰伦")],
      allPage: 1, total: 1, limit: limit, source: source, info: nil
    )
  }
}

// MARK: - 统一环境注入

struct PreviewEnvironment: ViewModifier {
  let container: AppContainer

  func body(content: Content) -> some View {
    content
      .environmentObject(container.library)
      .environmentObject(container.favorites)
      .environmentObject(container.localMusic)
      .environmentObject(container.downloads)
      .environmentObject(container.appearance)
      .environmentObject(container.sleepTimer)
      .environmentObject(container.dislike)
      .environmentObject(container.settings)
      .environmentObject(container.i18n)
      .environmentObject(container.themeManager)
      .environmentObject(container.versionModel)
      .environment(\.onlineSourceService, container.onlineService)
  }
}

extension View {
  func previewEnvironment(_ container: AppContainer) -> some View {
    modifier(PreviewEnvironment(container: container))
  }
}

// MARK: - 更多示例数据

func previewOnlineList(_ id: String = "l1", _ name: String = "华语经典") -> OnlineSongList {
  OnlineSongList(
    raw: ["id": .string(id), "name": .string(name), "source": .string("wy"),
          "playCount": .string("12.3万"), "total": .number(10)],
    fallbackSource: "wy"
  )
}

func previewBoard(_ id: String = "b1", _ name: String = "飙升榜") -> OnlineBoard {
  OnlineBoard(
    raw: ["bangid": .string(id), "name": .string(name), "source": .string("wy")],
    fallbackSource: "wy"
  )
}

func previewOnlineComment(_ id: String = "c1") -> OnlineComment {
  OnlineComment(
    id: id,
    text: "这是一条预览评论，用于 Canvas 预览。",
    userName: "预览用户",
    avatar: nil,
    timeStr: "2026-11-23",
    location: nil,
    likedCount: 12,
    replyCount: 1,
    replies: [
      OnlineCommentReply(
        id: "r1",
        text: "预览回复",
        userName: "回复用户",
        timeStr: "2026-11-23",
        likedCount: 2
      )!
    ],
    images: []
  )!
}

func previewLyricLine(_ text: String = "预览歌词", time: Double = 0) -> LyricLine {
  LyricLine(time: time, text: text)
}

// MARK: - 更多 fake service

struct PreviewFakeCommentService: CommentProviding {
  func comments(
    source: String,
    song: MusicInfo,
    page: Int,
    limit: Int,
    hot: Bool
  ) async throws -> OnlineCommentPage {
    OnlineCommentPage(comments: [previewOnlineComment()], total: 1, page: page, hasMore: false)
  }
}

struct PreviewFakeBoardService: OnlineBoardProviding {
  func boards(source: String) async throws -> OnlineBoardListResult {
    OnlineBoardListResult(list: [previewBoard()], source: source)
  }
  func boardSongs(source: String, bangid: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    OnlineSearchResult(
      list: [previewSong("s1", "晴天", "周杰伦")],
      allPage: 1, total: 1, limit: limit, source: source
    )
  }
}

#Preview {
  let container = PreviewContainer.make()
  return Text("预览环境")
    .modifier(PreviewEnvironment(container: container))
}
