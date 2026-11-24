import SwiftUI

/// 逐行歌词页（对照 Android `screens/PlayDetail/Vertical/Lyric.tsx`）：
/// - 字号 `playDetail.vertical.style.lrcFontSize` / 10 pt（:67-70）
/// - 对齐 `playDetail.style.align` left|center|right
/// - 激活行 c-primary 加粗，其余 c-font-label（:72-83）
/// - 翻译行 0.8 倍字号 c-font-label，开关 `player.isShowLyricTranslation`（:100-106）
/// - 罗马音行 0.75 倍字号 c-font-label，开关 `player.isShowLyricRoma`
/// - 简繁转换开关 `player.isS2t`（正文/翻译/罗马音）
/// - 自动滚动激活行到 42% 高度（viewPosition 0.42, :155,168）
/// - 手动拖动暂停自动滚动 3s（:198-208，DispatchWorkItem 重置）
/// - 点击行 seek；`playDetail.isShowLyricProgressSetting` 开启时激活行下
///   显示可拖细进度条（PlayLine, :329），拖动 seek 行内进度
/// - 空歌词「暂无歌词」居中；纯文本歌词（lines 空 plainText 非空）显示 plainText
struct LyricView: View {
  let lyric: Lyric?
  let currentTime: Double
  var offset: TimeInterval = 0
  var fontScale: CGFloat = 1
  let onSeek: (TimeInterval) -> Void

  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  @State private var isUserScrolling = false
  @State private var resumeWorkItem: DispatchWorkItem?
  @State private var isLineSeeking = false
  @State private var lineSeekValue: Double = 0

  private static let fontSizeKey = "playDetail.vertical.style.lrcFontSize"
  private static let alignKey = "playDetail.style.align"
  private static let translationKey = "player.isShowLyricTranslation"
  private static let romaKey = "player.isShowLyricRoma"
  private static let s2tKey = "player.isS2t"
  private static let lineProgressKey = "playDetail.isShowLyricProgressSetting"
  /// 自动滚动锚点（Android viewPosition 0.42）
  private static let scrollAnchor = UnitPoint(x: 0.5, y: 0.42)

  private var fontSize: CGFloat {
    CGFloat(settings.double(Self.fontSizeKey) / 10) * fontScale
  }

  private var textAlignment: TextAlignment {
    switch settings.string(Self.alignKey) {
    case "center": return .center
    case "right": return .trailing
    default: return .leading
    }
  }

  private var frameAlignment: Alignment {
    switch settings.string(Self.alignKey) {
    case "center": return .center
    case "right": return .trailing
    default: return .leading
    }
  }

  private var showTranslation: Bool { settings.bool(Self.translationKey) }
  private var showRoma: Bool { settings.bool(Self.romaKey) }
  private var useS2T: Bool { settings.bool(Self.s2tKey) }
  private var showLineProgress: Bool { settings.bool(Self.lineProgressKey) }

  private func displayText(_ text: String) -> String {
    useS2T ? ChineseTextConverter.toTraditional(text) : text
  }

  private var activeIndex: Int? {
    LyricIndex.activeIndex(lines: lyric?.lines ?? [], time: currentTime, offset: offset)
  }

  private var fadeMask: some View {
    LinearGradient(
      stops: [
        .init(color: .clear, location: 0),
        .init(color: .black, location: 0.3),
        .init(color: .black, location: 0.7),
        .init(color: .clear, location: 1)
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  var body: some View {
    GeometryReader { geometry in
      ScrollViewReader { proxy in
        ScrollView(showsIndicators: false) {
          LazyVStack(spacing: 0) {
            if let lyric, !lyric.lines.isEmpty {
              ForEach(Array(lyric.lines.enumerated()), id: \.offset) { index, line in
                lineView(line, index: index, isActive: index == activeIndex)
                  .id(index)
                  .contentShape(Rectangle())
                  .onTapGesture { onSeek(max(0, line.time - offset)) }
              }
            } else if let plainText = lyric?.plainText, !plainText.isEmpty {
              Text(displayText(plainText))
                .font(.system(size: fontSize))
                .foregroundColor(themeManager.color("c-font"))
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
            } else {
              Text(i18n.t("lyric__no_lyric"))
                .font(.system(size: 17 * fontScale))
                .foregroundColor(themeManager.color("c-font-label"))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height * 0.4)
            }
          }
          .frame(maxWidth: .infinity)
          .padding(.horizontal, 4)
          .padding(.top, geometry.size.height * ((lyric?.lines.isEmpty == false) ? 0.42 : 0.25))
          .padding(.bottom, geometry.size.height * 0.58)
        }
        // 手动拖动 → 暂停自动滚动 3s（对照 onScrollBeginDrag/onScrollEndDrag）。
        // 仅纵向拖动触发暂停；横向滑动留给 TabView 翻页（封面 ↔ 歌词）。
        .simultaneousGesture(
          DragGesture(minimumDistance: 8)
            .onChanged { value in
              let translation = value.translation
              guard abs(translation.height) > abs(translation.width) else { return }
              pauseAutoScroll()
            }
        )
        .onChange(of: activeIndex) { index in
          scrollToActive(index, proxy: proxy)
        }
        .onChange(of: isUserScrolling) { paused in
          // 3s 到期恢复自动滚动并回位激活行（对照 onScrollEndDrag 定时器）
          if !paused { scrollToActive(activeIndex, proxy: proxy) }
        }
        .onChange(of: lyric) { _ in
          resumeWorkItem?.cancel()
          isUserScrolling = false
          if let index = activeIndex {
            proxy.scrollTo(index, anchor: Self.scrollAnchor)
          } else {
            proxy.scrollTo(0, anchor: .top)
          }
        }
        .onAppear {
          if let index = activeIndex {
            proxy.scrollTo(index, anchor: Self.scrollAnchor)
          }
        }
        .mask(fadeMask)
      }
    }
  }

  // MARK: - 单行（对照 LrcLine :65-109）

  private func lineView(_ line: LyricLine, index: Int, isActive: Bool) -> some View {
    VStack(alignment: horizontalAlignment, spacing: 4) {
      Text(displayText(line.text))
        .font(.system(size: isActive ? fontSize + 2 : fontSize, weight: isActive ? .bold : .regular))
        .foregroundColor(themeManager.color(isActive ? "c-primary" : "c-font-label"))
        .multilineTextAlignment(textAlignment)
      if showTranslation, let translation = line.translation, !translation.isEmpty {
        Text(displayText(translation))
          .font(.system(size: fontSize * 0.8))
          .foregroundColor(themeManager.color("c-font-label"))
          .multilineTextAlignment(textAlignment)
      }
      if showRoma, let roma = line.roma, !roma.isEmpty {
        Text(displayText(roma))
          .font(.system(size: fontSize * 0.75))
          .foregroundColor(themeManager.color("c-font-label"))
          .multilineTextAlignment(textAlignment)
      }
      if showLineProgress && isActive {
        lineProgressSlider(line, index: index)
      }
    }
    .frame(maxWidth: .infinity, alignment: frameAlignment)
    .padding(.vertical, 10)
    .animation(.easeInOut(duration: 0.2), value: isActive)
  }

  private var horizontalAlignment: HorizontalAlignment {
    switch settings.string(Self.alignKey) {
    case "center": return .center
    case "right": return .trailing
    default: return .leading
    }
  }

  // MARK: - 行内进度条（对照 PlayLine :329，最简实现：行下 Slider 行时间...下一行时间）

  private func lineProgressSlider(_ line: LyricLine, index: Int) -> some View {
    let lines = lyric?.lines ?? []
    let lower = line.time
    let nextTime = lines.indices.contains(index + 1) ? lines[index + 1].time : lower + 5
    let upper = max(nextTime, lower + 0.5)
    let value = isLineSeeking ? lineSeekValue : min(max(currentTime + offset, lower), upper)

    return Slider(
      value: Binding(
        get: { value },
        set: { lineSeekValue = $0 }
      ),
      in: lower...upper,
      onEditingChanged: { editing in
        pauseAutoScroll()
        if editing {
          isLineSeeking = true
          lineSeekValue = min(max(currentTime + offset, lower), upper)
        } else {
          onSeek(max(0, lineSeekValue - offset))
          isLineSeeking = false
        }
      }
    )
    .tint(themeManager.color("c-primary"))
    .frame(height: 20)
  }

  // MARK: - 自动滚动

  private func scrollToActive(_ index: Int?, proxy: ScrollViewProxy) {
    guard let index, !isUserScrolling else { return }
    withAnimation(.easeInOut(duration: 0.35)) {
      proxy.scrollTo(index, anchor: Self.scrollAnchor)
    }
  }

  /// 手动拖动/行进度拖动 → 暂停自动滚动，3s 后恢复（DispatchWorkItem 可重置）。
  private func pauseAutoScroll() {
    isUserScrolling = true
    resumeWorkItem?.cancel()
    let item = DispatchWorkItem { isUserScrolling = false }
    resumeWorkItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return LyricView(
    lyric: Lyric(lines: [
      previewLyricLine("晴天", time: 0),
      previewLyricLine("故事的小黄花", time: 5),
    ]),
    currentTime: 2,
    onSeek: { _ in }
  )
    .previewEnvironment(container)
}