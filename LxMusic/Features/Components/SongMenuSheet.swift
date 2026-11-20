import SwiftUI
import UIKit

/// 歌曲 ⋮ 菜单，复刻 Android `OnlineList/ListMenu.tsx` 的 7 项：
/// 播放 / 稍后播放 / 添加到... / 分享歌曲 / 歌曲详情页 / 清理缓存 / 不喜欢。
/// 装配：播放→playSingle；稍后播放→playNext；添加到...→列表选择 sheet（收藏 + 用户歌单）；
/// 分享→UIActivityViewController（歌名-歌手）；详情页→按 source 打开网页 URL。
/// 清理缓存 / 不喜欢 S2 置灰禁用（Backlog S6/S7 补全）。
/// 多选（selectedSongs 非空）时 ⋮ → 批量稍后播放 / 批量添加到...。
struct SongMenuSheet: View {
  /// 点击 ⋮ 的歌曲
  let song: OnlineSong
  /// 多选模式下已选歌曲（空 = 单曲菜单）
  var selectedSongs: [OnlineSong] = []
  @ObservedObject var playback: PlaybackController
  /// 批量动作完成后回调（退出多选等）
  var onFinished: () -> Void = {}

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  @State private var showAddPicker = false
  @State private var showShare = false

  private var isBatch: Bool { !selectedSongs.isEmpty }
  private var targetSongs: [OnlineSong] { isBatch ? selectedSongs : [song] }

  var body: some View {
    VStack(spacing: 0) {
      if isBatch {
        // 批量稍后播放：倒序 playNext 以保持列表顺序（每次插入到当前曲之后）
        menuItem(title: "批量稍后播放") { // i18n 缺批量键，暂用中文
          for target in selectedSongs.reversed() {
            playback.playNext(MusicInfo(onlineSong: target))
          }
          onFinished()
          dismiss()
        }
        menuItem(title: "批量添加到...") { // i18n 缺批量键，暂用中文
          showAddPicker = true
        }
      } else {
        let info = MusicInfo(onlineSong: song)
        menuItem(title: i18n.t("play")) {
          playback.playSingle(info)
          dismiss()
        }
        menuItem(title: i18n.t("play_later")) {
          playback.playNext(info)
          onFinished()
          dismiss()
        }
        menuItem(title: i18n.t("add_to")) {
          showAddPicker = true
        }
        menuItem(title: i18n.t("copy_name")) {
          showShare = true
        }
        menuItem(title: i18n.t("music_source_detail")) {
          if let url = Self.detailPageURL(for: song) {
            UIApplication.shared.open(url)
          }
          dismiss()
        }
        // S2 置灰：清理缓存（Backlog S6）/ 不喜欢（Backlog S7）
        menuItem(title: i18n.t("list_remove_cache"), disabled: true) {}
        menuItem(title: i18n.t("dislike"), disabled: true) {}
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, 12)
    .presentationDetents([.height(isBatch ? 160 : 360)])
    .presentationDragIndicator(.visible)
    .sheet(isPresented: $showAddPicker) {
      AddToPlaylistSheet(songs: targetSongs) {
        onFinished()
        dismiss()
      }
    }
    .sheet(isPresented: $showShare) {
      ShareSheet(items: ["\(song.name) - \(song.singer)"])
    }
  }

  private func menuItem(title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 15))
        .foregroundColor(themeManager.color(disabled ? "c-450" : "c-font"))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .frame(height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }

  /// 按音源拼歌曲详情页 URL，对照 music-sdk 各源 `getMusicDetailPageUrl`。
  static func detailPageURL(for song: OnlineSong) -> URL? {
    let mid = (song.raw["songmid"] ?? song.raw["songId"])?.stringValue ?? song.id
    switch song.source {
    case "kw":
      return URL(string: "http://www.kuwo.cn/play_detail/\(mid)")
    case "kg":
      let hash = song.raw["hash"]?.stringValue ?? mid
      let albumId = song.raw["albumId"]?.stringValue ?? ""
      return URL(string: "https://www.kugou.com/song/#hash=\(hash)&album_id=\(albumId)")
    case "tx":
      return URL(string: "https://y.qq.com/n/yqq/song/\(mid).html")
    case "wy":
      return URL(string: "https://music.163.com/#/song?id=\(mid)")
    case "mg":
      let copyrightId = song.raw["copyrightId"]?.stringValue ?? mid
      return URL(string: "http://music.migu.cn/v3/music/song/\(copyrightId)")
    default:
      return nil
    }
  }
}

/// “添加到...”列表选择 sheet：收藏（toggleLove，仅未收藏时添加）+ 用户歌单（add）。
/// 支持单曲与批量；标题复刻 Android MusicAddModal / MusicMultiAddModal 文案。
struct AddToPlaylistSheet: View {
  let songs: [OnlineSong]
  var onAdded: () -> Void = {}

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  private var infos: [MusicInfo] { songs.map(MusicInfo.init(onlineSong:)) }

  private var title: String {
    if songs.count > 1 {
      return i18n.t("list_multi_add_title_first_add")
        + " \(songs.count) "
        + i18n.t("list_multi_add_title_last")
    }
    return i18n.t("add_to")
  }

  var body: some View {
    NavigationView {
      List {
        // 收藏列表
        playlistRow(
          name: library.loveList.name,
          symbol: "heart.fill",
          added: infos.allSatisfy { library.isLoved($0) }
        ) {
          for info in infos where !library.isLoved(info) {
            library.toggleLove(info)
          }
          finish()
        }
        ForEach(library.userPlaylists) { playlist in
          playlistRow(
            name: playlist.name,
            symbol: "music.note.list",
            added: infos.allSatisfy { library.contains($0, in: playlist.id) }
          ) {
            for info in infos {
              library.add(info, to: playlist.id)
            }
            finish()
          }
        }
      }
      .listStyle(.plain)
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func playlistRow(name: String, symbol: String, added: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: symbol)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-primary"))
        Text(name)
          .font(.system(size: 15))
          .foregroundColor(themeManager.color("c-font"))
        Spacer()
        if added {
          Image(systemName: "checkmark")
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-primary"))
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func finish() {
    onAdded()
    dismiss()
  }
}