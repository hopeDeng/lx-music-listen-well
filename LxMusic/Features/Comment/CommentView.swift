import SwiftUI

/// 评论页（对照 Android screens/Comment/index.tsx）：
/// 纯 SwiftUI Header（chevron.left + comment_title）+ 34pt TabBar（热门/最新 + 刷新）
/// + TabView(.page) 双懒加载分页。local 源显示 comment_not support。
/// 注意：本视图以 sheet 呈现于 fullScreenCover 之上，禁止 NavigationView/.toolbar
/// （iOS18 模拟器死点击缺陷）。
struct CommentView: View {
  let service: CommentProviding
  /// 当前播放歌曲提供者（刷新时对照 Android refreshComment 语义）。
  var playbackSong: () -> MusicInfo? = { nil }

  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  @State private var displayedSong: MusicInfo
  @State private var activeTab = 0
  @State private var hotTotal = 0
  @State private var newTotal = 0
  @State private var toastText: String?

  init(
    song: MusicInfo,
    service: CommentProviding,
    playbackSong: @escaping () -> MusicInfo? = { nil }
  ) {
    self.service = service
    self.playbackSong = playbackSong
    _displayedSong = State(initialValue: song)
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      if displayedSong.source == "local" {
        Spacer()
        Text(i18n.t("comment_not support"))
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
        Spacer()
      } else {
        tabBar
        CommentPager(
          song: displayedSong,
          service: service,
          activeTab: $activeTab,
          hotTotal: $hotTotal,
          newTotal: $newTotal
        )
        .id(displayedSong.id)
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .overlay(alignment: .top) { toastView }
  }

  // MARK: - Header（对照 components/Header.tsx）

  private var header: some View {
    HStack(spacing: 0) {
      Button {
        dismiss()
      } label: {
        Image(systemName: "chevron.left")
          .font(.system(size: 18, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Text(i18n.t("comment_title", ["name": displayedSong.name]))
        .font(.system(size: 16))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(1)
        .frame(maxWidth: .infinity)

      Color.clear.frame(width: 44, height: 44)
    }
  }

  // MARK: - TabBar（对照 index.tsx tabHeader，BAR_HEIGHT 34）

  private var tabBar: some View {
    HStack(spacing: 0) {
      tabButton(index: 0, label: i18n.t("comment_tab_hot", ["total": totalLabel(hotTotal)]))
      tabButton(index: 1, label: i18n.t("comment_tab_new", ["total": totalLabel(newTotal)]))
      Spacer(minLength: 0)
      Button {
        refreshComment()
      } label: {
        Image(systemName: "arrow.triangle.2.circlepath")
          .font(.system(size: 17))
          .foregroundColor(themeManager.color("c-600"))
          .frame(width: 34, height: 34)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .padding(.trailing, 10)
    }
    .padding(.leading, 5)
    .frame(height: 34)
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  private func totalLabel(_ total: Int) -> String {
    total > 0 ? "(\(total))" : ""
  }

  private func tabButton(index: Int, label: String) -> some View {
    Button {
      activeTab = index
    } label: {
      Text(label)
        .font(.system(size: 14, weight: activeTab == index ? .semibold : .regular))
        .foregroundColor(themeManager.color(activeTab == index ? "c-primary-font-active" : "c-font"))
        .padding(.horizontal, 10)
        .frame(height: 34)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  /// 对照 index.tsx refreshComment：同一首歌 → toast；否则切换到当前播放歌曲重载。
  private func refreshComment() {
    guard let playing = playbackSong() else { return }
    if playing.id == displayedSong.id {
      showToast(i18n.t("comment_refresh", ["name": displayedSong.name]))
    } else {
      hotTotal = 0
      newTotal = 0
      displayedSong = playing
    }
  }

  // MARK: - Toast

  @ViewBuilder
  private var toastView: some View {
    if let toastText {
      Text(toastText)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundColor(themeManager.color("c-font"))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(themeManager.color("c-200").opacity(0.96))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1))
        .padding(.top, 52)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
  }

  private func showToast(_ message: String) {
    withAnimation(.easeInOut(duration: 0.2)) { toastText = message }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
      withAnimation(.easeInOut(duration: 0.2)) { toastText = nil }
    }
  }
}

// MARK: - Pager（对照 index.tsx HotCommentPage/NewCommentPage 懒初始化）

private struct CommentPager: View {
  @Binding var activeTab: Int
  @Binding var hotTotal: Int
  @Binding var newTotal: Int
  @StateObject private var hotModel: CommentPageModel
  @StateObject private var newModel: CommentPageModel

  init(
    song: MusicInfo,
    service: CommentProviding,
    activeTab: Binding<Int>,
    hotTotal: Binding<Int>,
    newTotal: Binding<Int>
  ) {
    _activeTab = activeTab
    _hotTotal = hotTotal
    _newTotal = newTotal
    _hotModel = StateObject(wrappedValue: CommentPageModel(song: song, hot: true, service: service))
    _newModel = StateObject(wrappedValue: CommentPageModel(song: song, hot: false, service: service))
  }

  var body: some View {
    TabView(selection: $activeTab) {
      LazyCommentPage(model: hotModel, isActive: activeTab == 0).tag(0)
      LazyCommentPage(model: newModel, isActive: activeTab == 1).tag(1)
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
    .onChange(of: hotModel.total) { hotTotal = $0 }
    .onChange(of: newModel.total) { newTotal = $0 }
  }
}

/// 首次激活才挂载列表（对照 initedRef），之后保持存活。
private struct LazyCommentPage: View {
  @ObservedObject var model: CommentPageModel
  let isActive: Bool
  @State private var appeared = false

  var body: some View {
    Group {
      if appeared || isActive {
        CommentListPage(model: model)
      } else {
        Color.clear
      }
    }
    .onAppear { if isActive { appeared = true } }
    .onChange(of: isActive) { active in if active { appeared = true } }
  }
}

// MARK: - List（对照 components/List.tsx）

private struct CommentListPage: View {
  @ObservedObject var model: CommentPageModel
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(spacing: 0) {
        ForEach(Array(model.comments.enumerated()), id: \.element.id) { index, comment in
          CommentFloorView(comment: comment, isLast: index == model.comments.count - 1)
            .onAppear {
              // 对照 onEndReached：最后一个楼层出现时加载下一页
              if index == model.comments.count - 1 {
                Task { await model.loadMore() }
              }
            }
        }
        footer
      }
      .padding(.horizontal, 15)
    }
    .refreshable { await model.refresh() }
    .task { await model.load() }
  }

  @ViewBuilder
  private var footer: some View {
    switch model.status {
    case .loading:
      footerLabel(i18n.t("list_loading"))
    case .end:
      footerLabel(i18n.t("list_end"))
    case .error:
      Button {
        Task { await model.loadMore() }
      } label: {
        footerLabel(i18n.t("list_error"))
      }
      .buttonStyle(.plain)
    case .idle, .refreshing:
      EmptyView()
    }
  }

  private func footerLabel(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 12))
      .foregroundColor(themeManager.color("c-font-label"))
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(10)
  }
}

// MARK: - Floor（对照 components/CommentFloor.tsx）

private struct CommentFloorView: View {
  let comment: OnlineComment
  let isLast: Bool
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top, spacing: 10) {
        avatar
        VStack(alignment: .leading, spacing: 0) {
          infoRow
          CommentTextView(text: comment.text)
            .padding(.top, 5)
          if !comment.images.isEmpty {
            HStack(alignment: .top, spacing: 6) {
              ForEach(Array(comment.images.enumerated()), id: \.offset) { _, url in
                CommentImageView(url: url)
              }
            }
            .padding(.top, 5)
          }
        }
      }

      if !comment.replies.isEmpty {
        VStack(alignment: .leading, spacing: 0) {
          DashedLine()
            .stroke(themeManager.color("c-list-header-border-bottom"), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .frame(height: 1)
          ForEach(Array(comment.replies.enumerated()), id: \.element.id) { index, reply in
            CommentReplyFloor(reply: reply, isLast: index == comment.replies.count - 1)
          }
        }
        .padding(.leading, 20)
        .padding(.top, 12)
      }
    }
    .padding(.top, 12)
    .padding(.bottom, isLast ? 0 : 12)
    .overlay(alignment: .bottom) {
      if !isLast {
        DashedLine()
          .stroke(themeManager.color("c-list-header-border-bottom"), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
          .frame(height: 1)
      }
    }
  }

  private var avatar: some View {
    ZStack {
      Image(systemName: "person.crop.circle.fill")
        .resizable()
        .scaledToFit()
        .foregroundColor(themeManager.color("c-450"))
      if let avatar = comment.avatar, let url = URL(string: avatar) {
        AsyncImage(url: url) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.clear
        }
      }
    }
    .frame(width: 36, height: 36)
    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
  }

  private var infoRow: some View {
    HStack(alignment: .center, spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Text(comment.userName)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
        HStack(spacing: 10) {
          if let timeStr = comment.timeStr, !timeStr.isEmpty {
            Text(timeStr)
              .font(.system(size: 12))
              .foregroundColor(themeManager.color("c-450"))
              .lineLimit(1)
          }
          if let location = comment.location, !location.isEmpty {
            Text(i18n.t("location", ["location": location]))
              .font(.system(size: 12))
              .foregroundColor(themeManager.color("c-450"))
              .lineLimit(1)
          }
        }
      }
      Spacer(minLength: 8)
      HStack(spacing: 2) {
        Image(systemName: "hand.thumbsup")
          .font(.system(size: 12))
        Text("\(comment.likedCount)")
          .font(.system(size: 12))
      }
      .foregroundColor(themeManager.color("c-450"))
    }
  }
}

/// 回复迷你楼层（OnlineCommentReply 无头像字段，用 SF 兜底头像）。
private struct CommentReplyFloor: View {
  let reply: OnlineCommentReply
  let isLast: Bool
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "person.crop.circle.fill")
        .resizable()
        .scaledToFit()
        .foregroundColor(themeManager.color("c-450"))
        .frame(width: 28, height: 28)
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .center, spacing: 8) {
          VStack(alignment: .leading, spacing: 2) {
            Text(reply.userName)
              .font(.system(size: 13))
              .foregroundColor(themeManager.color("c-font"))
              .lineLimit(1)
            if let timeStr = reply.timeStr, !timeStr.isEmpty {
              Text(timeStr)
                .font(.system(size: 11))
                .foregroundColor(themeManager.color("c-450"))
                .lineLimit(1)
            }
          }
          Spacer(minLength: 8)
          HStack(spacing: 2) {
            Image(systemName: "hand.thumbsup")
              .font(.system(size: 11))
            Text("\(reply.likedCount)")
              .font(.system(size: 11))
          }
          .foregroundColor(themeManager.color("c-450"))
        }
        CommentTextView(text: reply.text)
          .padding(.top, 4)
      }
    }
    .padding(.top, 10)
    .padding(.bottom, isLast ? 0 : 10)
    .overlay(alignment: .bottom) {
      if !isLast {
        DashedLine()
          .stroke(themeManager.color("c-list-header-border-bottom"), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
          .frame(height: 1)
      }
    }
  }
}

// MARK: - Text（对照 components/CommentText.tsx 加权长度折叠算法）

private struct CommentTextView: View {
  let text: String
  @State private var expanded = false
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    if let cut = collapseIndex, !expanded {
      VStack(alignment: .leading, spacing: 0) {
        (Text(String(text.prefix(cut))) + Text("……").foregroundColor(themeManager.color("c-font-label")))
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
          .lineSpacing(5)
          .fixedSize(horizontal: false, vertical: true)
        toggle
      }
    } else {
      VStack(alignment: .leading, spacing: 0) {
        Text(text)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
          .lineSpacing(5)
          .fixedSize(horizontal: false, vertical: true)
        if collapseIndex != nil { toggle }
      }
    }
  }

  private var toggle: some View {
    Button {
      expanded.toggle()
    } label: {
      Text(i18n.t(expanded ? "comment_hide_text" : "comment_show_text"))
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-primary-font"))
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 10)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  /// Android CommentText：TEXT_LIMIT 160 / SUB_TEXT_LIMIT 192，
  /// 换行按 bCount*24+20 加权；返回截断下标（0 → 不折叠）。
  private var collapseIndex: Int? {
    let textLimit = 160
    let subLimit = Int(Double(textLimit) * 1.2)
    var count = 0
    var bCount = 0
    var subLength = 0
    for (i, char) in text.enumerated() {
      if char == "\n" {
        count += bCount * 24 + 20
        bCount += 1
      } else {
        count += 1
        if !char.isWhitespace { bCount = 0 }
      }
      if subLength == 0 && count > textLimit { subLength = i }
      if count >= subLimit { return subLength > 0 ? subLength : nil }
    }
    return nil
  }
}

// MARK: - Image（对照 components/CommentImage.tsx：点击“显示图片”后才加载）

private struct CommentImageView: View {
  let url: String
  @State private var show = false
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    if show {
      AsyncImage(url: URL(string: url)) { image in
        image.resizable().scaledToFit()
      } placeholder: {
        ProgressView()
          .frame(width: 120, height: 120)
      }
      .frame(maxWidth: 240, maxHeight: 260)
      .border(themeManager.color("c-border-background"), width: 1)
    } else {
      Button {
        show = true
      } label: {
        Text(i18n.t("comment_show_image"))
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-primary-font-hover"))
          .frame(width: 140, height: 100)
          .background(themeManager.color("c-primary-light-200-alpha-900"))
          .overlay(
            Rectangle()
              .strokeBorder(
                themeManager.color("c-border-background"),
                style: StrokeStyle(lineWidth: 1, dash: [4, 3])
              )
          )
      }
      .buttonStyle(.plain)
    }
  }
}

// MARK: - Dashed separator

private struct DashedLine: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: 0, y: rect.midY))
    path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
    return path
  }
}

// MARK: - Previews

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
                       interval: "04:29", albumName: "叶惠美")
  return CommentView(song: song, service: PreviewFakeCommentService())
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
                       interval: "04:29", albumName: "叶惠美")
  return CommentPager(
    song: song,
    service: PreviewFakeCommentService(),
    activeTab: .constant(0),
    hotTotal: .constant(0),
    newTotal: .constant(0)
  )
  .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
                       interval: "04:29", albumName: "叶惠美")
  let model = CommentPageModel(song: song, hot: true, service: PreviewFakeCommentService())
  return LazyCommentPage(model: model, isActive: true)
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
                       interval: "04:29", albumName: "叶惠美")
  let model = CommentPageModel(song: song, hot: false, service: PreviewFakeCommentService())
  return CommentListPage(model: model)
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  return CommentFloorView(comment: previewOnlineComment(), isLast: true)
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  let reply = previewOnlineComment().replies[0]
  return CommentReplyFloor(reply: reply, isLast: true)
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  let text = String(repeating: previewOnlineComment().text, count: 10)
  return CommentTextView(text: text)
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  return CommentImageView(url: "preview-image")
    .previewEnvironment(container)
}