import SwiftUI
import UIKit

struct LibrarySongRow: View {
  let song: MusicInfo
  var index: Int?
  var isCurrent = false
  var isLoading = false
  var isLoved = false
  var showSource = true
  var isSelected = false
  var onPlay: () -> Void = {}
  var onPlayNext: () -> Void = {}
  var onToggleLove: () -> Void = {}
  var onRemove: (() -> Void)?
  var removeTitle = "从歌单移除"
  var isDisliked = false
  var onDislike: (() -> Void)? = nil

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings
  @Environment(\.onlineCoverResolver) private var coverResolver
  @State private var showAddToPlaylist = false
  @State private var showShare = false
  @State private var showShareCopied = false
  @State private var showDislikeConfirm = false
  @State private var showDislikeAdded = false

  private var displayIndex: Int { (index ?? 0) + 1 }

  private var coverResolveURL: (() async -> String?)? {
    guard song.picUrl?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true else { return nil }
    return { await coverResolver.url(for: song) }
  }

  private var onlineSong: OnlineSong { OnlineSong(musicInfo: song) }

  private var shareText: String {
    let format = settings.string("download.fileName")
    let title = format
      .replacingOccurrences(of: "歌手", with: song.singer)
      .replacingOccurrences(of: "歌名", with: song.name)
    let detail = onlineSong.detailPageURL().map(\.absoluteString) ?? ""
    return detail.isEmpty ? title : "\(title)\n\(detail)"
  }

  private var dislikeTip: String {
    if song.singer.isEmpty {
      return i18n.t("lists_dislike_music_tip", ["name": song.name])
    }
    return i18n.t("lists_dislike_music_singer_tip", ["name": song.name, "singer": song.singer])
  }

  private func performShare() {
    if settings.string("common.shareType") == "clipboard" {
      UIPasteboard.general.string = shareText
      showShareCopied = true
    } else {
      showShare = true
    }
  }

  private func confirmDislike() {
    guard let onDislike else { return }
    onDislike()
    DispatchQueue.main.async { showDislikeAdded = true }
  }

  private var verticalDots: some View {
    Text("⋮")
      .font(.system(size: 16))
      .foregroundColor(themeManager.color("c-350"))
      .padding(.horizontal, 16)
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
  }

  var body: some View {
    HStack(spacing: 12) {
      Button(action: onPlay) {
        HStack(spacing: 12) {
          ZStack(alignment: .topLeading) {
            CoverImage(
              url: song.picUrl,
              size: 46,
              radius: 10,
              seed: song.id,
              resolveURL: coverResolveURL
            )

            if index != nil {
              Text("\(displayIndex)")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(isCurrent ? Color.black.opacity(0.8) : .white)
                .frame(minWidth: 14)
                .padding(.horizontal, 3)
                .padding(.vertical, 1.5)
                .background(isCurrent ? LxTheme.cyan : Color.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .padding(3)
            }
          }

          VStack(alignment: .leading, spacing: 4) {
            Text(song.name)
              .font(.system(size: 14.5, weight: isCurrent ? .semibold : .regular))
              .foregroundColor(isCurrent ? LxTheme.cyan : LxTheme.text)
              .lineLimit(1)
            HStack(spacing: 6) {
              if showSource {
                SourceBadge(source: song.source)
              }
              Text(song.singer)
                .font(.system(size: 11.5))
                .foregroundColor(LxTheme.faint)
                .lineLimit(1)
            }
          }
          Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      if isLoading {
        ProgressView().tint(LxTheme.dim)
      } else {
        Menu {
          Button {
            onToggleLove()
          } label: {
            Label(isLoved ? "取消收藏" : "收藏", systemImage: isLoved ? "heart.slash" : "heart")
          }
          Button {
            showAddToPlaylist = true
          } label: {
            Label(i18n.t("add_to"), systemImage: "folder.badge.plus")
          }
          Button {
            onPlayNext()
          } label: {
            Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
          }
          Button {
            performShare()
          } label: {
            Label(i18n.t("copy_name"), systemImage: "square.and.arrow.up")
          }
          Button {
            if let url = onlineSong.detailPageURL() {
              UIApplication.shared.open(url)
            }
          } label: {
            Label(i18n.t("music_source_detail"), systemImage: "safari")
          }
          Button {
          } label: {
            Label(i18n.t("list_remove_cache"), systemImage: "trash")
          }
          .disabled(true)
          Button {
            showDislikeConfirm = true
          } label: {
            Label(i18n.t("dislike"), systemImage: "hand.raised")
          }
          .disabled(isDisliked)
          if let onRemove {
            Button(role: .destructive, action: onRemove) {
              Label(removeTitle, systemImage: removeTitle.contains("删除") ? "trash" : "minus.circle")
            }
          }
        } label: {
          verticalDots
        }
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background(isSelected ? themeManager.color("c-primary-background-active") : Color.clear)
    .sheet(isPresented: $showAddToPlaylist) {
      AddToPlaylistSheet(songs: [onlineSong])
    }
    .sheet(isPresented: $showShare) {
      ShareSheet(items: [shareText])
    }
    .alert(i18n.t("copy_name_tip"), isPresented: $showShareCopied) {
      Button(i18n.t("ok"), role: .cancel) {}
    }
    .confirmationDialog(i18n.t("dislike"), isPresented: $showDislikeConfirm, titleVisibility: .visible) {
      Button(i18n.t("cancel"), role: .cancel) {}
      Button(i18n.t("confirm"), role: .destructive) {
        confirmDislike()
      }
    } message: {
      Text(dislikeTip)
    }
    .alert(i18n.t("lists_dislike_music_add_tip"), isPresented: $showDislikeAdded) {
      Button(i18n.t("ok"), role: .cancel) {}
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(
    id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
    interval: "04:29", albumName: "叶惠美"
  )
  return LibrarySongRow(
    song: song,
    index: 1,
    isCurrent: false,
    isLoved: true,
    onPlay: {},
    onPlayNext: {},
    onToggleLove: {},
    onRemove: {}
  )
  .previewEnvironment(container)
}
