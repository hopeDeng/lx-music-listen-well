import SwiftUI

private struct LyricLineFrameKey: PreferenceKey {
  static var defaultValue: [Int: CGRect] = [:]

  static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}

enum LyricDragResolver {
  static func targetIndex(
    at locationY: CGFloat,
    frames: [Int: CGRect],
    fallbackStartIndex: Int,
    lineCount: Int,
    fallbackRowHeight: CGFloat,
    translationY: CGFloat = 0
  ) -> Int {
    guard lineCount > 0 else { return 0 }
    let clamp: (Int) -> Int = { min(max($0, 0), lineCount - 1) }

    if !frames.isEmpty {
      if let exact = frames.first(where: { $0.value.minY <= locationY && locationY <= $0.value.maxY })?.key {
        return clamp(exact)
      }
      let nearest = frames.min {
        abs($0.value.midY - locationY) < abs($1.value.midY - locationY)
      }?.key ?? fallbackStartIndex
      return clamp(nearest)
    }

    let rows = Int((translationY / fallbackRowHeight).rounded())
    return clamp(fallbackStartIndex + rows)
  }
}

/// 逐行歌词页（对照 Android `screens/PlayDetail/Vertical/Lyric.tsx`）：
/// - 字号 `playDetail.vertical.style.lrcFontSize` / 10 pt（:67-70）
/// - 对齐 `playDetail.style.align` left|center|right
/// - 激活行 c-primary 加粗，其余 c-font-label（:72-83）
/// - 翻译行 0.8 倍字号 c-font-label，开关 `player.isShowLyricTranslation`（:100-106）
/// - 罗马音行 0.75 倍字号 c-font-label，开关 `player.isShowLyricRoma`
/// - 简繁转换开关 `player.isS2t`（正文/翻译/罗马音）
/// - 自动滚动激活行到 42% 高度（viewPosition 0.42, :155,168）
/// - 手动拖动暂停自动滚动 3s（DispatchWorkItem 重置）
/// - 点击行优先走 `onLineTap`，未提供时走 `onSeek`；`allowsDragSeek` 且
///   `playDetail.isShowLyricProgressSetting` 开启时，上下拖动歌词松手跳到目标行
/// - 空歌词「暂无歌词」居中；纯文本歌词（lines 空 plainText 非空）显示 plainText
struct LyricView: View {
  let lyric: Lyric?
  let currentTime: Double
  var offset: TimeInterval = 0
  var fontScale: CGFloat = 1
  var allowsDragSeek: Bool = false
  let onSeek: (TimeInterval) -> Void
  var onLineTap: ((TimeInterval) -> Void)? = nil

  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  @State private var isUserScrolling = false
  @State private var resumeWorkItem: DispatchWorkItem?
  @State private var dragStartIndex: Int?
  @State private var dragTargetIndex: Int?
  @State private var isVerticalDragSeek = false
  @State private var lineFrames: [Int: CGRect] = [:]

  private static let fontSizeKey = "playDetail.vertical.style.lrcFontSize"
  private static let alignKey = "playDetail.style.align"
  private static let translationKey = "player.isShowLyricTranslation"
  private static let romaKey = "player.isShowLyricRoma"
  private static let s2tKey = "player.isS2t"
  private static let dragSeekKey = "playDetail.isShowLyricProgressSetting"
  /// 自动滚动锚点（Android viewPosition 0.42）
  private static let scrollAnchor = UnitPoint(x: 0.5, y: 0.42)
  private static let lineFrameSpace = "LyricLineFrames"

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
  private var dragSeekEnabled: Bool { allowsDragSeek && settings.bool(Self.dragSeekKey) }

  private var effectiveActiveIndex: Int? { dragTargetIndex ?? activeIndex }

  private var estimatedRowHeight: CGFloat {
    let translationRows: CGFloat = showTranslation ? 0.8 : 0
    let romaRows: CGFloat = showRoma ? 0.75 : 0
    return max(44, fontSize * (1 + translationRows + romaRows) + 30)
  }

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
                lineView(line, index: index, isActive: index == effectiveActiveIndex)
                  .id(index)
                  .background(
                    GeometryReader { rowGeometry in
                      Color.clear
                        .preference(
                          key: LyricLineFrameKey.self,
                          value: [index: rowGeometry.frame(in: .named(Self.lineFrameSpace))]
                        )
                    }
                  )
                  .contentShape(Rectangle())
                  .onTapGesture {
                    if let onLineTap { onLineTap(max(0, line.time - offset)) } else { onSeek(max(0, line.time - offset)) }
                  }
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
        .onPreferenceChange(LyricLineFrameKey.self) { lineFrames = $0 }
        .coordinateSpace(name: Self.lineFrameSpace)
        .simultaneousGesture(
          DragGesture(minimumDistance: 8, coordinateSpace: .named(Self.lineFrameSpace))
            .onChanged { value in
              let translation = value.translation
              guard abs(translation.height) > abs(translation.width) else {
                dragTargetIndex = nil
                isVerticalDragSeek = false
                return
              }
              pauseAutoScroll()
              guard dragSeekEnabled, let lines = lyric?.lines, !lines.isEmpty else { return }
              if dragStartIndex == nil { dragStartIndex = activeIndex ?? 0 }
              isVerticalDragSeek = true
              dragTargetIndex = targetIndex(for: value, lines: lines)
            }
            .onEnded { value in
              defer {
                dragStartIndex = nil
                dragTargetIndex = nil
                isVerticalDragSeek = false
              }
              guard isVerticalDragSeek, dragSeekEnabled, let lines = lyric?.lines, !lines.isEmpty else { return }
              let target = targetIndex(for: value, lines: lines)
              onSeek(max(0, lines[target].time - offset))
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
          lineFrames = [:]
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

  private func targetIndex(for value: DragGesture.Value, lines: [LyricLine]) -> Int {
    LyricDragResolver.targetIndex(
      at: value.location.y,
      frames: lineFrames,
      fallbackStartIndex: dragStartIndex ?? activeIndex ?? 0,
      lineCount: lines.count,
      fallbackRowHeight: estimatedRowHeight,
      translationY: value.startLocation.y - value.location.y
    )
  }

  // MARK: - 自动滚动

  private func scrollToActive(_ index: Int?, proxy: ScrollViewProxy) {
    guard let index, !isUserScrolling else { return }
    withAnimation(.easeInOut(duration: 0.35)) {
      proxy.scrollTo(index, anchor: Self.scrollAnchor)
    }
  }

  /// 手动拖动/歌词拖拽 → 暂停自动滚动，3s 后恢复（DispatchWorkItem 可重置）。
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