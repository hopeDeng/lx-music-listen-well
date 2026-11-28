import SwiftUI

// MARK: - Artwork

struct CoverImage: View {
  let url: String?
  var size: CGFloat?
  var radius: CGFloat = LxTheme.coverRadius
  var seed: String = ""
  var resolveURL: (() async -> String?)? = nil

  @State private var resolvedURL: String?
  @State private var resolvedSeed: String?

  private var effectiveURL: String? {
    guard resolvedSeed == seed else { return url }
    return url ?? resolvedURL
  }

  var body: some View {
    Group {
      if let effectiveURL, let parsed = URL(string: effectiveURL), !effectiveURL.isEmpty {
        AsyncImage(url: parsed) { phase in
          switch phase {
          case .success(let image):
            image.resizable().scaledToFill()
          default:
            placeholder
          }
        }
      } else {
        placeholder
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    .task(id: seed) {
      resolvedURL = nil
      resolvedSeed = seed
      guard url?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true,
            let resolveURL else { return }
      let resolved = await resolveURL()
      guard !Task.isCancelled, resolvedSeed == seed else { return }
      resolvedURL = resolved
    }
  }

  private var placeholder: some View {
    ZStack {
      LxTheme.placeholderGradient(for: seed.isEmpty ? (effectiveURL ?? "lx") : seed)
      LinearGradient(
        colors: [Color.white.opacity(0.28), .clear],
        startPoint: .topLeading,
        endPoint: .center
      )
      Image(systemName: "music.note")
        .font(.system(size: (size ?? 40) * 0.3, weight: .semibold))
        .foregroundColor(.white.opacity(0.85))
    }
  }
}

struct CoverArt: View {
  let url: String?
  let seed: String
  var radius: CGFloat = LxTheme.coverRadius

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        if let url, let parsed = URL(string: url), !url.isEmpty {
          AsyncImage(url: parsed) { phase in
            switch phase {
            case .success(let image):
              image.resizable().scaledToFill()
            default:
              fallback
            }
          }
        } else {
          fallback
        }
      }
      .frame(width: geometry.size.width, height: geometry.size.height)
      .clipped()
    }
    .aspectRatio(1, contentMode: .fit)
    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: radius, style: .continuous)
        .stroke(Color.white.opacity(0.06), lineWidth: 1)
    )
  }

  private var fallback: some View {
    ZStack {
      LxTheme.placeholderGradient(for: seed)
      LinearGradient(
        colors: [Color.white.opacity(0.3), .clear],
        startPoint: .topLeading,
        endPoint: .center
      )
      Image(systemName: "music.note")
        .font(.system(size: 22, weight: .semibold))
        .foregroundColor(.white.opacity(0.9))
    }
  }
}

// MARK: - Bars & Headers

struct AppBar<Trailing: View>: View {
  let title: String
  @ViewBuilder var trailing: () -> Trailing

  var body: some View {
    HStack(spacing: 12) {
      Text(title)
        .font(.system(size: 23, weight: .bold))
        .foregroundColor(LxTheme.text)
        .frame(maxWidth: .infinity, alignment: .center)
        .multilineTextAlignment(.center)
      trailing()
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 6)
    .padding(.bottom, 12)
  }
}

struct NavBackButton: View {
  @Environment(\.presentationMode) private var presentationMode
  var bordered = true

  var body: some View {
    Button {
      presentationMode.wrappedValue.dismiss()
    } label: {
      Image(systemName: "chevron.left")
        .font(.system(size: 17, weight: .semibold))
        .foregroundColor(LxTheme.text)
        .frame(width: 36, height: 36)
        .background(Group {
          if bordered {
            Circle().fill(LxTheme.fill)
          }
        })
    }
    .buttonStyle(.plain)
  }
}

struct RoundIconButton: View {
  let systemImage: String
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 16, weight: .semibold))
        .foregroundColor(LxTheme.text)
        .frame(width: 36, height: 36)
        .background(LxTheme.fill)
        .clipShape(Circle())
    }
    .buttonStyle(.plain)
  }
}

struct AvatarBadge: View {
  var text: String = "动"
  var action: (() -> Void)?

  var body: some View {
    Button {
      action?()
    } label: {
      Text(text)
        .font(.system(size: 13, weight: .bold))
        .foregroundColor(.white)
        .frame(width: 36, height: 36)
        .background(
          LinearGradient(
            colors: [Color(hex: 0xF472B6), LxTheme.violet],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 2))
    }
    .buttonStyle(.plain)
    .disabled(action == nil)
  }
}

struct SectionTitleView: View {
  let title: String
  var actionTitle: String?
  var action: (() -> Void)?

  var body: some View {
    HStack {
      Text(title)
        .font(.system(size: 16.5, weight: .semibold))
        .foregroundColor(LxTheme.text)
      Spacer()
      if let actionTitle {
        Button {
          action?()
        } label: {
          HStack(spacing: 2) {
            Text(actionTitle)
              .font(.system(size: 12))
            Image(systemName: "chevron.right")
              .font(.system(size: 10, weight: .semibold))
          }
          .foregroundColor(LxTheme.faint)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 22)
    .padding(.bottom, 12)
  }
}

// MARK: - Buttons

struct Chip: View {
  let title: String
  var selected = false

  var body: some View {
    Text(title)
      .font(.system(size: 13, weight: selected ? .semibold : .regular))
      .foregroundColor(selected ? .white : LxTheme.dim)
      .padding(.horizontal, 14)
      .padding(.vertical, 7)
      .background(
        Group {
          if selected {
            LxTheme.gradient
          } else {
            LxTheme.fill
          }
        }
      )
      .clipShape(Capsule())
      .overlay(
        Capsule().stroke(selected ? Color.clear : LxTheme.line, lineWidth: 1)
      )
  }
}

struct PrimaryButton: View {
  let title: String
  var systemImage = "play.fill"
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: systemImage)
          .font(.system(size: 15, weight: .bold))
        Text(title)
          .font(.system(size: 15, weight: .semibold))
      }
      .foregroundColor(.white)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 13)
      .background(LxTheme.gradient)
      .clipShape(Capsule())
      .shadow(color: LxTheme.violet.opacity(0.35), radius: 14, x: 0, y: 6)
    }
    .buttonStyle(.plain)
  }
}

struct CircleIconButton: View {
  let systemImage: String
  var size: CGFloat = 44
  var filled = false
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: size * 0.42, weight: .medium))
        .foregroundColor(filled ? LxTheme.bg : LxTheme.text)
        .frame(width: size, height: size)
        .background(filled ? AnyView(LxTheme.text) : AnyView(Color.clear))
        .clipShape(Circle())
    }
    .buttonStyle(.plain)
  }
}

// MARK: - State views

struct EmptyStateView: View {
  let systemImage: String
  let title: String
  var message: String?

  var body: some View {
    VStack(spacing: 10) {
      Image(systemName: systemImage)
        .font(.system(size: 34))
        .foregroundColor(LxTheme.faint)
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(LxTheme.dim)
      if let message {
        Text(message)
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
          .multilineTextAlignment(.center)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 34)
  }
}

struct LoadingRow: View {
  var body: some View {
    HStack {
      Spacer()
      ProgressView().tint(LxTheme.dim)
      Spacer()
    }
    .padding(.vertical, 10)
  }
}

struct SourceBadge: View {
  let source: String

  var body: some View {
    Text(label)
      .font(.system(size: 9.5, weight: .semibold))
      .foregroundColor(LxTheme.dim)
      .padding(.horizontal, 5)
      .padding(.vertical, 1)
      .overlay(
        RoundedRectangle(cornerRadius: 4)
          .stroke(LxTheme.line, lineWidth: 0.8)
      )
  }

  private var label: String {
    switch source {
    case "kw": return "酷我"
    case "kg": return "酷狗"
    case "tx": return "QQ"
    case "wy": return "网易"
    case "mg": return "咪咕"
    case "local": return "本地"
    default: return source.uppercased()
    }
  }
}

// MARK: - Detail header

struct DetailHeaderView: View {
  let title: String
  let subtitle: String
  let songCount: Int
  var coverURL: String?
  var coverSeed: String = ""
  var coverIcon: String?
  var coverColors: [Color] = [LxTheme.violet, LxTheme.blue]
  var isFavorite: Bool?
  var onToggleFavorite: (() -> Void)?
  let onPlayAll: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      cover

      VStack(alignment: .leading, spacing: 0) {
        Text(title)
          .font(.system(size: 16, weight: .bold))
          .foregroundColor(LxTheme.text)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)

        Text(subtitle)
          .font(.system(size: 12))
          .foregroundColor(LxTheme.dim)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 5)

        Spacer(minLength: 6)

        HStack(spacing: 6) {
          if let isFavorite, let onToggleFavorite {
            Button(action: onToggleFavorite) {
              HStack(spacing: 4) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                  .font(.system(size: 10, weight: .bold))
                Text(isFavorite ? "已收藏" : "收藏歌单")
                  .font(.system(size: 11, weight: .semibold))
                  .lineLimit(1)
              }
              .foregroundColor(isFavorite ? LxTheme.cyan : LxTheme.text)
              .padding(.horizontal, 10)
              .frame(height: 30)
              .background(LxTheme.fill)
              .clipShape(Capsule())
              .overlay(
                Capsule().stroke(
                  isFavorite ? LxTheme.cyan.opacity(0.45) : LxTheme.line,
                  lineWidth: 1
                )
              )
            }
            .buttonStyle(.plain)
          }

          Button(action: onPlayAll) {
            HStack(spacing: 4) {
              Image(systemName: "play.fill")
                .font(.system(size: 10, weight: .bold))
              Text("播放全部 \(songCount) 首")
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(LxTheme.gradient)
            .clipShape(Capsule())
            .shadow(color: LxTheme.violet.opacity(0.3), radius: 6, x: 0, y: 3)
          }
          .buttonStyle(.plain)
          .disabled(songCount == 0)
          .opacity(songCount == 0 ? 0.5 : 1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: 124, alignment: .topLeading)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 10)
    .padding(.bottom, 10)
  }

  private var cover: some View {
    Group {
      if let coverIcon {
        ZStack {
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(
              LinearGradient(
                colors: coverColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
          Image(systemName: coverIcon)
            .font(.system(size: 42, weight: .semibold))
            .foregroundColor(.white)
        }
        .frame(width: 124, height: 124)
      } else {
        CoverImage(url: coverURL, size: 124, radius: 20, seed: coverSeed)
      }
    }
    .shadow(color: LxTheme.shadow, radius: 18, x: 0, y: 10)
  }
}

// MARK: - Song rows

struct SongRowView: View {
  let song: OnlineSong
  var index: Int?
  var isCurrent = false
  var isLoading = false

  var body: some View {
    HStack(spacing: 12) {
      ZStack(alignment: .topLeading) {
        CoverImage(url: song.picUrl, size: 46, radius: 10, seed: song.id)

        if let index {
          Text("\(index)")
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
          SourceBadge(source: song.source)
          Text(song.singer)
            .font(.system(size: 11.5))
            .foregroundColor(LxTheme.faint)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 4)

      if isLoading {
        ProgressView().tint(LxTheme.dim)
      } else {
        Image(systemName: "ellipsis")
          .font(.system(size: 14))
          .foregroundColor(LxTheme.faint)
      }
    }
    .padding(.vertical, 7)
    .contentShape(Rectangle())
  }
}

// MARK: - Song list cards

struct SongListCard: View {
  let list: OnlineSongList

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      CoverArt(url: list.img, seed: list.id)
      Text(list.name)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundColor(LxTheme.text)
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(metaText)
        .font(.system(size: 10.5))
        .foregroundColor(LxTheme.faint)
        .lineLimit(1)
    }
  }

  private var metaText: String {
    var parts: [String] = []
    if let author = list.author, !author.isEmpty { parts.append(author) }
    if let playCount = list.playCount, !playCount.isEmpty { parts.append("▶ \(playCount)") }
    return parts.isEmpty ? "精选歌单" : parts.joined(separator: " · ")
  }
}

struct SongListRowView: View {
  let list: OnlineSongList

  var body: some View {
    HStack(spacing: 12) {
      CoverImage(url: list.img, size: 54, radius: 10, seed: list.id)
      VStack(alignment: .leading, spacing: 4) {
        Text(list.name)
          .font(.system(size: 14.5))
          .foregroundColor(LxTheme.text)
          .lineLimit(2)
        HStack(spacing: 6) {
          SourceBadge(source: list.source)
          if let author = list.author {
            Text(author)
              .font(.system(size: 11.5))
              .foregroundColor(LxTheme.faint)
              .lineLimit(1)
          }
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 5)
  }
}

// MARK: - Discovery widgets

struct QuickEntryButton: View {
  let title: String
  let systemImage: String
  let colors: [Color]
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: 7) {
        Image(systemName: systemImage)
          .font(.system(size: 19, weight: .semibold))
          .foregroundColor(.white)
          .frame(width: 46, height: 46)
          .background(
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
          )
          .clipShape(Circle())
          .shadow(color: colors.first?.opacity(0.4) ?? .clear, radius: 10, x: 0, y: 4)
        Text(title)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.dim)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 4)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

struct ChartPreviewCard: View {
  let board: OnlineBoard
  let songs: [OnlineSong]
  let isCurrent: (OnlineSong) -> Bool
  let onPlay: (Int) -> Void
  let onOpen: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Button(action: onOpen) {
        HStack(spacing: 11) {
          CoverImage(url: songs.first?.picUrl, size: 44, radius: 11, seed: board.id)
          VStack(alignment: .leading, spacing: 3) {
            Text(board.name)
              .font(.system(size: 14, weight: .semibold))
              .foregroundColor(LxTheme.text)
              .lineLimit(1)
            Text("实时更新")
              .font(.system(size: 10.5))
              .foregroundColor(LxTheme.faint)
          }
          Spacer(minLength: 0)
          Image(systemName: "chevron.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(LxTheme.faint)
        }
      }
      .buttonStyle(.plain)

      if songs.isEmpty {
        Text("正在加载…")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
          .padding(.vertical, 6)
      } else {
        VStack(spacing: 0) {
          ForEach(Array(songs.prefix(3).enumerated()), id: \.offset) { index, song in
            Button {
              onPlay(index)
            } label: {
              HStack(spacing: 9) {
                Text("\(index + 1)")
                  .font(.system(size: 11.5, weight: .bold))
                  .foregroundColor(rankColor(index))
                  .frame(width: 14, alignment: .leading)
                Text(song.name)
                  .font(.system(size: 12.5, weight: isCurrent(song) ? .semibold : .regular))
                  .foregroundColor(isCurrent(song) ? LxTheme.cyan : LxTheme.text)
                  .lineLimit(1)
                Spacer(minLength: 0)
                Text(song.singer)
                  .font(.system(size: 10.5))
                  .foregroundColor(LxTheme.faint)
                  .lineLimit(1)
                  .frame(maxWidth: 82, alignment: .trailing)
              }
              .padding(.vertical, 6)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
    .lxCard()
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.bottom, 12)
  }

  private func rankColor(_ index: Int) -> Color {
    switch index {
    case 0: return LxTheme.pink
    case 1: return LxTheme.orange
    case 2: return LxTheme.cyan
    default: return LxTheme.faint
    }
  }
}

#Preview("CoverImage") {
  let container = PreviewContainer.make()
  return CoverImage(url: nil, size: 80, seed: "preview-cover")
    .previewEnvironment(container)
}

#Preview("CoverArt") {
  let container = PreviewContainer.make()
  return CoverArt(url: nil, seed: "preview-art")
    .frame(width: 160)
    .previewEnvironment(container)
}

#Preview("AppBar") {
  let container = PreviewContainer.make()
  return AppBar(title: "推荐") {
    Image(systemName: "gearshape")
  }
  .previewEnvironment(container)
}

#Preview("NavBackButton") {
  let container = PreviewContainer.make()
  return NavBackButton()
    .previewEnvironment(container)
}

#Preview("RoundIconButton") {
  let container = PreviewContainer.make()
  return RoundIconButton(systemImage: "heart", action: {})
    .previewEnvironment(container)
}

#Preview("AvatarBadge") {
  let container = PreviewContainer.make()
  return AvatarBadge(text: "动", action: {})
    .previewEnvironment(container)
}

#Preview("SectionTitleView") {
  let container = PreviewContainer.make()
  return SectionTitleView(title: "为你推荐", actionTitle: "更多", action: {})
    .previewEnvironment(container)
}

#Preview("Chip") {
  let container = PreviewContainer.make()
  return Chip(title: "华语", selected: true)
    .previewEnvironment(container)
}

#Preview("PrimaryButton") {
  let container = PreviewContainer.make()
  return PrimaryButton(title: "播放全部", action: {})
    .previewEnvironment(container)
}

#Preview("CircleIconButton") {
  let container = PreviewContainer.make()
  return CircleIconButton(systemImage: "play.fill", filled: true, action: {})
    .previewEnvironment(container)
}

#Preview("EmptyStateView") {
  let container = PreviewContainer.make()
  return EmptyStateView(
    systemImage: "music.note",
    title: "暂无歌曲",
    message: "去搜索页发现好音乐"
  )
  .previewEnvironment(container)
}

#Preview("LoadingRow") {
  let container = PreviewContainer.make()
  return LoadingRow()
    .previewEnvironment(container)
}

#Preview("SourceBadge") {
  let container = PreviewContainer.make()
  return SourceBadge(source: "wy")
    .previewEnvironment(container)
}

#Preview("DetailHeaderView") {
  let container = PreviewContainer.make()
  return DetailHeaderView(
    title: "华语经典",
    subtitle: "周杰伦 · Beyond · 经典重现",
    songCount: 10,
    coverIcon: "music.note.list",
    isFavorite: false,
    onToggleFavorite: {},
    onPlayAll: {}
  )
  .previewEnvironment(container)
}

#Preview("SongRowView") {
  let container = PreviewContainer.make()
  return SongRowView(
    song: previewSong("s1", "晴天", "周杰伦"),
    index: 1,
    isCurrent: true
  )
  .previewEnvironment(container)
}

#Preview("SongListCard") {
  let container = PreviewContainer.make()
  return SongListCard(list: previewOnlineList())
    .frame(width: 160)
    .previewEnvironment(container)
}

#Preview("SongListRowView") {
  let container = PreviewContainer.make()
  return SongListRowView(list: previewOnlineList())
    .previewEnvironment(container)
}

#Preview("QuickEntryButton") {
  let container = PreviewContainer.make()
  return QuickEntryButton(
    title: "排行榜",
    systemImage: "chart.bar.fill",
    colors: [.pink, .purple],
    action: {}
  )
  .previewEnvironment(container)
}

#Preview("ChartPreviewCard") {
  let container = PreviewContainer.make()
  return ChartPreviewCard(
    board: previewBoard(),
    songs: [
      previewSong("s1", "晴天", "周杰伦"),
      previewSong("s2", "稻香", "周杰伦"),
    ],
    isCurrent: { _ in false },
    onPlay: { _ in },
    onOpen: {}
  )
  .previewEnvironment(container)
}
