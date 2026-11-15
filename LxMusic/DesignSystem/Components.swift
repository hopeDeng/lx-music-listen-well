import SwiftUI

struct CoverImage: View {
  let url: String?
  var size: CGFloat?
  var radius: CGFloat = LxTheme.coverRadius

  var body: some View {
    Group {
      if let url, let parsed = URL(string: url) {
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
  }

  private var placeholder: some View {
    ZStack {
      LinearGradient(
        colors: [LxTheme.red.opacity(0.35), LxTheme.red.opacity(0.08)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
      Image(systemName: "music.note")
        .font(.system(size: (size ?? 40) * 0.32, weight: .semibold))
        .foregroundColor(.white.opacity(0.8))
    }
  }
}

struct Chip: View {
  let title: String
  var selected = false

  var body: some View {
    Text(title)
      .font(.subheadline)
      .fontWeight(selected ? .semibold : .regular)
      .foregroundColor(selected ? .white : .primary)
      .padding(.horizontal, 14)
      .padding(.vertical, 7)
      .background(selected ? LxTheme.red : LxTheme.secondaryBackground)
      .clipShape(Capsule())
  }
}

struct PrimaryButton: View {
  let title: String
  var systemImage = "play.fill"
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label(title, systemImage: systemImage)
        .font(.headline)
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(LxTheme.red)
        .clipShape(Capsule())
    }
    .buttonStyle(.plain)
  }
}

struct SectionHeader: View {
  let title: String
  var actionTitle: String?
  var action: (() -> Void)?

  var body: some View {
    HStack {
      Text(title)
        .font(.headline)
      Spacer()
      if let actionTitle, let action {
        Button(actionTitle, action: action)
          .font(.subheadline)
          .foregroundColor(.secondary)
      }
    }
  }
}

struct EmptyStateView: View {
  let systemImage: String
  let title: String
  var message: String?

  var body: some View {
    VStack(spacing: 8) {
      Image(systemName: systemImage)
        .font(.system(size: 36))
        .foregroundColor(.secondary)
      Text(title)
        .font(.subheadline)
        .foregroundColor(.secondary)
      if let message {
        Text(message)
          .font(.caption)
          .foregroundColor(.secondary)
          .multilineTextAlignment(.center)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 32)
  }
}

struct LoadingRow: View {
  var body: some View {
    HStack {
      Spacer()
      ProgressView()
      Spacer()
    }
    .padding(.vertical, 8)
  }
}

struct SourceBadge: View {
  let source: String

  var body: some View {
    Text(label)
      .font(.system(size: 10, weight: .medium))
      .foregroundColor(LxTheme.red)
      .padding(.horizontal, 5)
      .padding(.vertical, 1)
      .overlay(
        RoundedRectangle(cornerRadius: 3)
          .stroke(LxTheme.red.opacity(0.5), lineWidth: 0.5)
      )
  }

  private var label: String {
    switch source {
    case "kw": return "酷我"
    case "kg": return "酷狗"
    case "tx": return "QQ"
    case "wy": return "网易"
    case "mg": return "咪咕"
    default: return source.uppercased()
    }
  }
}

struct SongRowView: View {
  let song: OnlineSong
  var index: Int?
  var isCurrent = false
  var isLoading = false

  var body: some View {
    HStack(spacing: 12) {
      if let index {
        Text("\(index)")
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(isCurrent ? LxTheme.red : .secondary)
          .frame(width: 24, alignment: .trailing)
      }

      CoverImage(url: song.picUrl, size: 48, radius: 8)

      VStack(alignment: .leading, spacing: 3) {
        Text(song.name)
          .font(.system(size: 16))
          .foregroundColor(isCurrent ? LxTheme.red : .primary)
          .lineLimit(1)
        HStack(spacing: 6) {
          SourceBadge(source: song.source)
          Text(song.singer)
            .font(.system(size: 13))
            .foregroundColor(.secondary)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 4)

      if isLoading {
        ProgressView()
      } else {
        Image(systemName: "ellipsis")
          .font(.system(size: 14))
          .foregroundColor(.secondary.opacity(0.6))
      }
    }
    .padding(.vertical, 7)
    .contentShape(Rectangle())
  }
}

struct SongListCard: View {
  let list: OnlineSongList

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      CoverImage(url: list.img, size: 156, radius: 10)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(list.name)
        .font(.subheadline)
        .lineLimit(2)
        .multilineTextAlignment(.leading)
      if let meta = metaText {
        Text(meta)
          .font(.caption2)
          .foregroundColor(.secondary)
          .lineLimit(1)
      }
    }
  }

  private var metaText: String? {
    var parts: [String] = []
    if let playCount = list.playCount { parts.append(playCount) }
    if let total = list.total { parts.append("\(total) 首") }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }
}

struct SongListRowView: View {
  let list: OnlineSongList

  var body: some View {
    HStack(spacing: 12) {
      CoverImage(url: list.img, size: 56, radius: 8)
      VStack(alignment: .leading, spacing: 3) {
        Text(list.name)
          .font(.system(size: 15))
          .lineLimit(2)
        HStack(spacing: 6) {
          SourceBadge(source: list.source)
          if let author = list.author {
            Text(author)
              .font(.caption)
              .foregroundColor(.secondary)
              .lineLimit(1)
          }
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 4)
  }
}
