import SwiftUI
import UIKit

struct LyricDetailView: View {
  @ObservedObject var playback: PlaybackController
  @ObservedObject var player: PlayerEngine
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n

  @State private var fontScale: CGFloat = 1
  @State private var showToast = false
  @State private var toastText = ""

  var body: some View {
    ZStack {
      background

      VStack(spacing: 0) {
        header
        LyricView(
          lyric: playback.lyric,
          currentTime: player.state.currentTime,
          offset: playback.lyricOffset,
          fontScale: fontScale,
          allowsDragSeek: true,
          onSeek: { time in
            player.seek(to: time)
          }
        )
        controls
      }
    }
    .overlay(alignment: .top) {
      if showToast {
        Text(toastText)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundColor(themeManager.color("c-font"))
          .padding(.horizontal, 16)
          .padding(.vertical, 9)
          .background(themeManager.color("c-content-background").opacity(0.96))
          .clipShape(Capsule())
          .overlay(Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1))
          .padding(.top, 64)
          .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
  }

  private var background: some View {
    ZStack {
      LinearGradient(
        colors: [
          themeManager.color("c-primary").opacity(0.28),
          themeManager.color("c-main-background"),
          themeManager.color("c-app-background")
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      RadialGradient(
        colors: [themeManager.color("c-primary").opacity(0.35), .clear],
        center: UnitPoint(x: 0.5, y: -0.05),
        startRadius: 0,
        endRadius: 340
      )
      .blur(radius: 26)
    }
    .ignoresSafeArea()
  }

  private var header: some View {
    ZStack {
      VStack(spacing: 3) {
        Text("歌词")
          .font(.system(size: 14.5, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
        Text(songTitle)
          .font(.system(size: 10.5))
          .foregroundColor(themeManager.color("c-font-label"))
          .lineLimit(1)
      }
      .padding(.horizontal, 52)

      HStack {
        Button {
          dismiss()
        } label: {
          Image(systemName: "chevron.down")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 36, height: 36)
            .background(themeManager.color("c-font").opacity(0.08))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)

        Spacer()

        Button(action: copyLyrics) {
          Image(systemName: "doc.on.doc")
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 36, height: 36)
            .background(themeManager.color("c-font").opacity(0.08))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 20)
    .padding(.top, 10)
  }

  private var controls: some View {
    VStack(spacing: 14) {
      HStack(spacing: 8) {
        Text(settings.bool("playDetail.isShowLyricProgressSetting") ? i18n.t("lyric__drag_hint") : i18n.t("lyric__tap_hint"))
          .font(.system(size: 10.5))
          .foregroundColor(themeManager.color("c-font-label"))
        Spacer()
        Text(offsetText)
          .font(.system(size: 11.5, weight: .medium).monospacedDigit())
          .foregroundColor(themeManager.color("c-primary"))
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(themeManager.color("c-font").opacity(0.07))
          .clipShape(Capsule())
      }

      HStack(spacing: 9) {
        chip("A−") { fontScale = max(0.85, fontScale - 0.1) }
        chip("A+") { fontScale = min(1.5, fontScale + 0.1) }

        Spacer(minLength: 6)

        chip("−0.5s") { playback.adjustLyricOffset(by: -0.5) }
        chip("+0.5s") { playback.adjustLyricOffset(by: 0.5) }
        chip("重置", highlighted: playback.lyricOffset != 0 || fontScale != 1) {
          playback.resetLyricOffset()
          fontScale = 1
        }
      }
    }
    .padding(.horizontal, 20)
    .padding(.top, 14)
    .padding(.bottom, 8)
    .background(
      Rectangle()
        .fill(themeManager.color("c-content-background").opacity(0.35))
        .overlay(
          Rectangle().fill(themeManager.color("c-border-background")).frame(height: 0.5),
          alignment: .top
        )
        .ignoresSafeArea(edges: .bottom)
    )
  }

  private func chip(
    _ title: String,
    highlighted: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
        .foregroundColor(themeManager.color(highlighted ? "c-font" : "c-font-label"))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(themeManager.color("c-font").opacity(highlighted ? 0.15 : 0.07))
        .clipShape(Capsule())
    }
    .buttonStyle(.plain)
  }

  private var songTitle: String {
    guard let song = playback.current ?? player.current else { return "未知歌曲" }
    return "\(song.name) · \(song.singer)"
  }

  private var offsetText: String {
    String(format: "偏移 %+.1fs", playback.lyricOffset)
  }

  private func copyLyrics() {
    guard let lyric = playback.lyric else {
      show(message: "暂无歌词可复制")
      return
    }

    let text: String
    if lyric.lines.isEmpty {
      text = lyric.plainText ?? lyric.raw ?? ""
    } else {
      text = lyric.lines.map { line in
        if let translation = line.translation, !translation.isEmpty {
          return "\(line.text)\n\(translation)"
        }
        return line.text
      }.joined(separator: "\n")
    }

    guard !text.isEmpty else {
      show(message: "暂无歌词可复制")
      return
    }

    UIPasteboard.general.string = text
    show(message: "已复制歌词")
  }

  private func show(message: String) {
    toastText = message
    withAnimation(.easeInOut(duration: 0.2)) { showToast = true }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
      withAnimation(.easeInOut(duration: 0.2)) { showToast = false }
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return LyricDetailView(playback: container.playback, player: container.player)
    .previewEnvironment(container)
}
