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

/// 流式换行布局（对照 RN flexDirection row + flexWrap wrap），iOS16 Layout。
struct SearchFlowLayout: Layout {
  var spacing: CGFloat = 10
  var lineSpacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let maxWidth = proposal.width ?? .infinity
    var x: CGFloat = 0
    var y: CGFloat = 0
    var lineHeight: CGFloat = 0
    var contentWidth: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0, x + size.width > maxWidth {
        x = 0
        y += lineHeight + lineSpacing
        lineHeight = 0
      }
      x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
      contentWidth = max(contentWidth, x - spacing)
    }
    return CGSize(width: proposal.width ?? contentWidth, height: y + lineHeight)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    var y = bounds.minY
    var lineHeight: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > bounds.minX, x + size.width > bounds.maxX {
        x = bounds.minX
        y += lineHeight + lineSpacing
        lineHeight = 0
      }
      subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
      x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
    }
  }
}