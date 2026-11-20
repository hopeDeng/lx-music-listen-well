import SwiftUI

struct CommentSheet: View {
  let song: MusicInfo
  let service: OnlineSourceService

  @Environment(\.dismiss) private var dismiss

  @State private var mode: Mode = .hot
  @State private var comments: [OnlineComment] = []
  @State private var total = 0
  @State private var page = 1
  @State private var hasMore = false
  @State private var isLoading = false
  @State private var isLoadingMore = false
  @State private var errorText: String?

  enum Mode: String, CaseIterable, Identifiable {
    case hot = "热门"
    case latest = "最新"

    var id: String { rawValue }
    var isHot: Bool { self == .hot }
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      modePicker
      Divider().overlay(LxTheme.line)
      content
    }
    .background(LxTheme.bg.ignoresSafeArea())
    .task { await reload() }
    .onChange(of: mode) { _ in
      Task { await reload() }
    }
  }

  private var header: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text("评论")
          .font(.system(size: 20, weight: .bold))
          .foregroundColor(LxTheme.text)
        Text(subtitle)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
          .lineLimit(1)
      }
      Spacer()
      Button {
        dismiss()
      } label: {
        Image(systemName: "xmark")
          .font(.system(size: 13, weight: .semibold))
          .foregroundColor(LxTheme.dim)
          .frame(width: 32, height: 32)
          .background(LxTheme.fill)
          .clipShape(Circle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 20)
    .padding(.bottom, 14)
  }

  private var subtitle: String {
    let suffix = total > 0 ? "\(formatted(total)) 条评论" : "暂无评论"
    return "\(song.name) · \(suffix)"
  }

  private var modePicker: some View {
    HStack(spacing: 8) {
      ForEach(Mode.allCases) { item in
        Button {
          mode = item
        } label: {
          Text(item.rawValue)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(mode == item ? LxTheme.bg : LxTheme.dim)
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .background(mode == item ? LxTheme.text : LxTheme.fill)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
      }
      Spacer()
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.bottom, 14)
  }

  @ViewBuilder
  private var content: some View {
    if isLoading && comments.isEmpty {
      VStack(spacing: 10) {
        ProgressView().tint(LxTheme.dim)
        Text("正在加载评论…")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if comments.isEmpty {
      VStack(spacing: 10) {
        Image(systemName: errorText == nil ? "text.bubble" : "exclamationmark.bubble")
          .font(.system(size: 30))
          .foregroundColor(LxTheme.faint)
        Text(errorText ?? "还没有评论，去听歌吧")
          .font(.system(size: 12.5))
          .foregroundColor(LxTheme.dim)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 32)
        if errorText != nil {
          Button("重试") {
            Task { await reload() }
          }
          .font(.system(size: 12.5, weight: .semibold))
          .foregroundColor(LxTheme.cyan)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView(showsIndicators: false) {
        LazyVStack(spacing: 0) {
          ForEach(comments) { comment in
            commentRow(comment)
            Divider()
              .overlay(LxTheme.line)
              .padding(.leading, 58)
          }
          footer
        }
      }
    }
  }

  private func commentRow(_ comment: OnlineComment) -> some View {
    HStack(alignment: .top, spacing: 10) {
      avatar(url: comment.avatar)

      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(comment.userName)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(LxTheme.text)
            .lineLimit(1)
          Spacer(minLength: 6)
          if comment.likedCount > 0 {
            HStack(spacing: 3) {
              Image(systemName: "hand.thumbsup")
                .font(.system(size: 9))
              Text(formatted(comment.likedCount))
                .font(.system(size: 10))
            }
            .foregroundColor(LxTheme.faint)
          }
        }

        Text(comment.text)
          .font(.system(size: 13))
          .foregroundColor(LxTheme.text.opacity(0.88))
          .lineLimit(8)
          .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: 8) {
          if let time = comment.timeStr, !time.isEmpty {
            Text(time)
              .font(.system(size: 10))
              .foregroundColor(LxTheme.faint)
          }
          if let location = comment.location, !location.isEmpty {
            Text(location)
              .font(.system(size: 10))
              .foregroundColor(LxTheme.faint)
          }
        }

        if !comment.replies.isEmpty {
          replyBlock(comment)
        } else if comment.replyCount > 0 {
          Text("\(comment.replyCount) 条回复")
            .font(.system(size: 10.5))
            .foregroundColor(LxTheme.cyan)
        }
      }
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.vertical, 13)
  }

  private func replyBlock(_ comment: OnlineComment) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      ForEach(Array(comment.replies.prefix(2).enumerated()), id: \.offset) { _, reply in
        HStack(alignment: .top, spacing: 4) {
          Text("\(reply.userName)：")
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(LxTheme.dim)
          Text(reply.text)
            .font(.system(size: 11))
            .foregroundColor(LxTheme.dim.opacity(0.9))
            .lineLimit(3)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      if comment.replyCount > 2 {
        Text("共 \(comment.replyCount) 条回复")
          .font(.system(size: 10))
          .foregroundColor(LxTheme.faint)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(9)
    .background(LxTheme.fill)
    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
  }

  private var footer: some View {
    VStack(spacing: 8) {
      if let errorText, !comments.isEmpty {
        Text(errorText)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.pink)
          .multilineTextAlignment(.center)
      }
      if hasMore {
        Button {
          Task { await loadMore() }
        } label: {
          HStack(spacing: 6) {
            if isLoadingMore {
              ProgressView().tint(LxTheme.dim)
            }
            Text(isLoadingMore ? "加载中…" : "加载更多")
              .font(.system(size: 12, weight: .medium))
              .foregroundColor(LxTheme.dim)
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .disabled(isLoadingMore)
      } else {
        Text("没有更多评论了")
          .font(.system(size: 10.5))
          .foregroundColor(LxTheme.faint)
          .padding(.vertical, 16)
      }
    }
    .padding(.horizontal, LxTheme.pagePadding)
  }

  private func avatar(url: String?) -> some View {
    ZStack {
      Circle()
        .fill(LxTheme.fill)
      Image(systemName: "person.fill")
        .font(.system(size: 13))
        .foregroundColor(LxTheme.faint)

      if let url, let parsed = URL(string: url) {
        AsyncImage(url: parsed) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.clear
        }
        .clipShape(Circle())
      }
    }
    .frame(width: 36, height: 36)
    .overlay(Circle().stroke(LxTheme.line, lineWidth: 0.8))
  }

  private func reload() async {
    isLoading = true
    errorText = nil
    do {
      let result = try await service.comments(
        source: song.source,
        song: song,
        page: 1,
        hot: mode.isHot
      )
      comments = result.comments
      total = result.total
      page = result.page
      hasMore = result.hasMore
    } catch {
      comments = []
      total = 0
      page = 1
      hasMore = false
      errorText = error.localizedDescription
    }
    isLoading = false
  }

  private func loadMore() async {
    guard hasMore, !isLoadingMore else { return }
    isLoadingMore = true
    errorText = nil
    defer { isLoadingMore = false }
    do {
      let result = try await service.comments(
        source: song.source,
        song: song,
        page: page + 1,
        hot: mode.isHot
      )
      let existing = Set(comments.map(\.id))
      comments += result.comments.filter { !existing.contains($0.id) }
      total = max(total, result.total)
      page = result.page
      hasMore = result.hasMore && !result.comments.isEmpty
    } catch {
      errorText = error.localizedDescription
    }
  }

  private func formatted(_ count: Int) -> String {
    if count >= 10000 {
      let value = Double(count) / 10000
      return String(format: "%.1f万", value)
    }
    return "\(count)"
  }
}
