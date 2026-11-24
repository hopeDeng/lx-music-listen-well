import SwiftUI

/// 搜索空态，对照 Android `Search/BlankView`：
/// - 热搜/历史开关都关 → 居中大字 22「搜我所想~~😉」（c-font-label）
/// - 否则 ScrollView 依次：热门搜索（标题 16 + 胶囊流式换行）+ 历史搜索
///   （标题 16 + 橡皮擦清全部 + 胶囊长按单删）
/// 胶囊：字号 13、padding 10/5、圆角 4、背景 c-button-background、文字 c-button-font。
struct SearchBlankView: View {
  let hotKeywords: [String]
  let history: [String]
  var onSearch: (String) -> Void
  var onClearHistory: () -> Void
  var onRemoveHistory: (String) -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  var body: some View {
    let showHot = settings.bool("search.isShowHotSearch")
    let showHistory = settings.bool("search.isShowHistorySearch")

    if !showHot && !showHistory {
      Text(i18n.t("search__welcome"))
        .font(.system(size: 22))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 0) {
          if showHot && !hotKeywords.isEmpty {
            hotSection
          }
          if showHistory && !history.isEmpty {
            historySection
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 15)
        .padding(.bottom, 15)
      }
    }
  }

  // MARK: - 热门搜索（对照 BlankView/HotSearch.tsx）

  private var hotSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(i18n.t("search_hot_search"))
        .font(.system(size: 16))
        .foregroundColor(themeManager.color("c-font"))
        .padding(.top, 15)
      SearchFlowLayout(spacing: 10, lineSpacing: 8) {
        ForEach(hotKeywords, id: \.self) { keyword in
          capsule(keyword)
            .onTapGesture { onSearch(keyword) }
        }
      }
    }
  }

  // MARK: - 历史搜索（对照 BlankView/HistorySearch.tsx）

  private var historySection: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 0) {
        Text(i18n.t("search_history_search"))
          .font(.system(size: 16))
          .foregroundColor(themeManager.color("c-font"))
        Button(action: onClearHistory) {
          Image(systemName: "eraser")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-300"))
            .padding(5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 10)
        Spacer()
      }
      .padding(.top, 15)
      SearchFlowLayout(spacing: 10, lineSpacing: 8) {
        ForEach(history, id: \.self) { keyword in
          capsule(keyword)
            .onTapGesture { onSearch(keyword) }
            .onLongPressGesture { onRemoveHistory(keyword) }
        }
      }
    }
  }

  private func capsule(_ keyword: String) -> some View {
    Text(keyword)
      .font(.system(size: 13))
      .foregroundColor(themeManager.color("c-button-font"))
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(themeManager.color("c-button-background"))
      .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
      .contentShape(Rectangle())
  }
}

/// 流式换行布局（对照 RN flexDirection row + flexWrap wrap）。
/// iOS 15 兼容：用 VariadicView 遍历子视图 + GeometryReader 测量 + FlowLayoutMath 计算排布。
struct SearchFlowLayout<Content: View>: View {
  var spacing: CGFloat = 10
  var lineSpacing: CGFloat = 8
  let content: Content

  init(spacing: CGFloat = 10, lineSpacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
    self.spacing = spacing
    self.lineSpacing = lineSpacing
    self.content = content()
  }

  var body: some View {
    _VariadicView.Tree(
      FlowLayoutRoot(spacing: spacing, lineSpacing: lineSpacing)
    ) {
      content
    }
  }
}

private struct FlowLayoutWidthKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
    value = max(value, nextValue())
  }
}

private struct FlowLayoutSizeKey: PreferenceKey {
  static var defaultValue: [Int: CGSize] { [:] }
  static func reduce(value: inout [Int: CGSize], nextValue: () -> [Int: CGSize]) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}

private struct FlowLayoutRoot: _VariadicView_ViewRoot {
  var spacing: CGFloat
  var lineSpacing: CGFloat

  func body(children: _VariadicView.Children) -> some View {
    FlowLayoutContent(children: children, spacing: spacing, lineSpacing: lineSpacing)
  }
}

private struct FlowLayoutContent: View {
  let children: _VariadicView.Children
  let spacing: CGFloat
  let lineSpacing: CGFloat

  @State private var width: CGFloat = 0
  @State private var sizes: [Int: CGSize] = [:]

  private var result: FlowLayoutMath.Result {
    FlowLayoutMath.layout(
      sizes: children.indices.map { sizes[$0] ?? .zero },
      containerWidth: width,
      spacing: spacing,
      lineSpacing: lineSpacing
    )
  }

  var body: some View {
    GeometryReader { proxy in
      ZStack(alignment: .topLeading) {
        ForEach(Array(children.indices.enumerated()), id: \.offset) { offset, index in
          children[index]
            .fixedSize()
            .background(
              GeometryReader { geo in
                Color.clear.preference(key: FlowLayoutSizeKey.self, value: [index: geo.size])
              }
            )
            .offset(x: result.placements[offset].x, y: result.placements[offset].y)
        }
      }
      .frame(width: proxy.size.width, alignment: .topLeading)
    }
    .frame(height: result.height)
    .background(
      GeometryReader { geo in
        Color.clear.preference(key: FlowLayoutWidthKey.self, value: geo.size.width)
      }
    )
    .onPreferenceChange(FlowLayoutWidthKey.self) { width = $0 }
    .onPreferenceChange(FlowLayoutSizeKey.self) { sizes = $0 }
  }
}

#Preview {
  let settings = LxSettings(
    defaults: UserDefaults(suiteName: "preview.blank.\(UUID().uuidString)") ?? .standard
  )
  return SearchBlankView(
    hotKeywords: ["晴天", "稻香", "海阔天空"],
    history: ["周杰伦", "Beyond"],
    onSearch: { _ in },
    onClearHistory: {},
    onRemoveHistory: { _ in }
  )
  .environmentObject(settings)
  .environmentObject(LxThemeManager(settings: settings))
  .environmentObject(LxI18n(langId: "zh-cn"))
}

private struct FlowLayoutContentPreviewRoot: _VariadicView_ViewRoot {
  func body(children: _VariadicView.Children) -> some View {
    FlowLayoutContent(children: children, spacing: 10, lineSpacing: 8)
  }
}

#Preview("SearchFlowLayout") {
  let container = PreviewContainer.make()
  return SearchFlowLayout(spacing: 10, lineSpacing: 8) {
    Text("晴天")
    Text("稻香")
    Text("海阔天空")
  }
  .previewEnvironment(container)
}

#Preview("FlowLayoutContent") {
  let container = PreviewContainer.make()
  return _VariadicView.Tree(FlowLayoutContentPreviewRoot()) {
    Text("晴天")
    Text("稻香")
    Text("海阔天空")
  }
  .frame(width: 320)
  .previewEnvironment(container)
}