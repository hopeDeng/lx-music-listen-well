import XCTest
@testable import LxMusic

final class PlayerLyricStyleTests: XCTestCase {
  private func source(_ file: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return try! String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

  private func discBody(from s: String) -> String {
    let start = "private func disc(side: CGFloat) -> some View"
    let end = "// MARK: - 底部 Player"
    let parts = s.components(separatedBy: start)
    XCTAssertTrue(parts.count > 1, "Missing disc body boundary")
    let body = parts.last ?? ""
    XCTAssertTrue(body.contains(end), "Missing bottom player boundary")
    return body.components(separatedBy: end).first ?? ""
  }

  private func vinylGroovesBody(from s: String) -> String {
    let start = "struct VinylGrooves: View"
    let end = "#Preview"
    let parts = s.components(separatedBy: start)
    XCTAssertTrue(parts.count > 1, "Missing VinylGrooves boundary")
    let body = parts.last ?? ""
    XCTAssertTrue(body.contains(end), "Missing preview boundary")
    return body.components(separatedBy: end).first ?? ""
  }

  private func vinylLayersBody(from s: String) -> String {
    let start = "private func vinylLayers(side: CGFloat, showCenterLabel: Bool) -> some View"
    let end = "// MARK: - 底部 Player"
    let parts = s.components(separatedBy: start)
    XCTAssertTrue(parts.count > 1, "Missing vinylLayers boundary")
    let body = parts.last ?? ""
    XCTAssertTrue(body.contains(end), "Missing bottom player boundary")
    return body.components(separatedBy: end).first ?? ""
  }

  func testLyricDetailViewUsesThemeTokens() {
    let s = source("LxMusic/Features/Player/LyricDetailView.swift")
    XCTAssertTrue(s.contains("@EnvironmentObject private var themeManager: LxThemeManager"))
    XCTAssertFalse(s.contains("Color(hex: 0x241640)"))
    XCTAssertFalse(s.contains("Color(hex: 0x101020)"))
    XCTAssertFalse(s.contains("foregroundColor(.white)"))
    XCTAssertFalse(s.contains("Color.white.opacity"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-primary\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-app-background\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-font\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-font-label\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-content-background\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-border-background\")"))
  }

  func testNowPlayingStageSpacingAndDiscOffset() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(s.contains(".padding(.top, 12)"))
    XCTAssertTrue(s.contains("Spacer(minLength: 10)"))
    XCTAssertFalse(s.contains("Spacer(minLength: 20)"))
    XCTAssertFalse(s.contains("Spacer(minLength: 8)"))
    XCTAssertTrue(s.contains("let discOccupiedHeight = side + 32 + 12"))
    XCTAssertTrue(s.contains("let lyricHeight = max(60, geometry.size.height - discOccupiedHeight - 20)"))
  }

  func testNowPlayingCoverVinylLayerOrderAndPlaceholders() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    let disc = discBody(from: s)
    let coverRange = disc.range(of: "AsyncImage(url: parsed)")
    let groovesRange = disc.range(of: "VinylGrooves()")
    let highlightRange = disc.range(of: "LinearGradient(")
    let vignetteRange = disc.range(of: "RadialGradient(")
    let labelRange = disc.range(of: "Image(systemName: \"music.note\")")
    XCTAssertNotNil(coverRange)
    XCTAssertNotNil(groovesRange)
    XCTAssertNotNil(highlightRange)
    XCTAssertNotNil(vignetteRange)
    XCTAssertNotNil(labelRange)
    if let cover = coverRange, let grooves = groovesRange {
      XCTAssertLessThan(cover.lowerBound, grooves.lowerBound)
    }
    if let grooves = groovesRange, let highlight = highlightRange {
      XCTAssertLessThan(grooves.lowerBound, highlight.lowerBound)
    }
    if let highlight = highlightRange, let vignette = vignetteRange {
      XCTAssertLessThan(highlight.lowerBound, vignette.lowerBound)
    }
    if let vignette = vignetteRange, let label = labelRange {
      XCTAssertLessThan(vignette.lowerBound, label.lowerBound)
    }
    XCTAssertTrue(disc.contains("image.resizable().scaledToFill()"))
    XCTAssertTrue(disc.contains("LxTheme.placeholderGradient(for: song.id)"))
    XCTAssertTrue(disc.contains("LxTheme.placeholderGradient(for: currentSong?.id ?? \"\")"))
  }

  func testNowPlayingCoverInsetAndConditionalCenterLabel() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    let disc = discBody(from: s)
    let layers = vinylLayersBody(from: s)

    XCTAssertTrue(disc.contains("@ViewBuilder"))
    XCTAssertTrue(disc.contains("private func vinylLayers(side: CGFloat, showCenterLabel: Bool) -> some View"))
    XCTAssertTrue(disc.contains("LxTheme.placeholderGradient(for: song.id)"))
    XCTAssertTrue(disc.contains("LxTheme.placeholderGradient(for: currentSong?.id ?? \"\")"))
    XCTAssertFalse(disc.contains("@State"))

    guard let successRange = disc.range(of: "if case .success(let image) = phase"),
          let elseRange = disc.range(of: "} else {", range: successRange.lowerBound..<disc.endIndex)
    else {
      XCTFail("Missing AsyncImage success/else branches")
      return
    }
    let successBranch = String(disc[successRange.lowerBound..<elseRange.lowerBound])
    XCTAssertTrue(successBranch.contains("image.resizable().scaledToFill().frame(width: side - 10, height: side - 10).clipShape(Circle())"))
    XCTAssertFalse(successBranch.contains(".padding(5)"))
    XCTAssertTrue(successBranch.contains("vinylLayers(side: side, showCenterLabel: false)"))

    guard let conditionRange = layers.range(of: "if showCenterLabel {"),
          let centerFillRange = layers.range(of: "Color(hex: 0x14141F)"),
          let labelRange = layers.range(of: "Image(systemName: \"music.note\")")
    else {
      XCTFail("Missing conditional center label block")
      return
    }
    XCTAssertLessThan(conditionRange.lowerBound, centerFillRange.lowerBound)
    XCTAssertLessThan(centerFillRange.lowerBound, labelRange.lowerBound)
    XCTAssertTrue(disc.contains("vinylLayers(side: side, showCenterLabel: true)"))
  }

  func testNowPlayingVinylTextureAndPreservedUserEdits() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    let disc = discBody(from: s)
    let grooves = vinylGroovesBody(from: s)

    let highlightStart = disc.range(of: "LinearGradient(")
    let highlightEnd = disc.range(of: ".blendMode(.screen)")
    XCTAssertNotNil(highlightStart)
    XCTAssertNotNil(highlightEnd)
    if let start = highlightStart, let end = highlightEnd {
      XCTAssertLessThan(start.lowerBound, end.lowerBound)
      if start.lowerBound < end.lowerBound {
        let highlightBody = String(disc[start.lowerBound..<end.upperBound])
        XCTAssertTrue(highlightBody.contains("Color.white.opacity(0.09)"))
        XCTAssertTrue(highlightBody.contains(".blendMode(.screen)"))
      }
    }

    let reflectionStart = grooves.range(of: "let highlightRadius = radius + 2")
    let reflectionEnd = grooves.range(of: "radius += 4")
    XCTAssertNotNil(reflectionStart)
    XCTAssertNotNil(reflectionEnd)
    if let start = reflectionStart, let end = reflectionEnd {
      XCTAssertLessThan(start.lowerBound, end.lowerBound)
      if start.lowerBound < end.lowerBound {
        let reflectionBody = String(grooves[start.lowerBound..<end.upperBound])
        XCTAssertTrue(reflectionBody.contains("Path(ellipseIn: highlightRect)"))
        XCTAssertTrue(reflectionBody.contains("Color.white.opacity(0.035)"))
        XCTAssertTrue(reflectionBody.contains("lineWidth: 0.5"))
      }
    }

    XCTAssertTrue(
      disc.contains(".shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)")
    )
    XCTAssertFalse(s.contains("onlineCoverResolver"))
    XCTAssertFalse(s.contains("getPic"))
  }

  func testLyricViewUsesFadeMaskAndLargerActiveFont() {
    let s = source("LxMusic/Features/Player/LyricView.swift")
    XCTAssertTrue(s.contains("LinearGradient("))
    XCTAssertTrue(s.contains("location: 0.3"))
    XCTAssertTrue(s.contains("location: 0.7"))
    XCTAssertTrue(s.contains(".mask(fadeMask)"))
    XCTAssertTrue(s.contains("fontSize + 2"))
  }

  func testLyricViewUsesDirectDragSeekWithoutInlineSlider() {
    let s = source("LxMusic/Features/Player/LyricView.swift")
    XCTAssertTrue(s.contains("var allowsDragSeek: Bool = false"))
    XCTAssertTrue(s.contains("private var dragSeekEnabled: Bool"))
    XCTAssertTrue(s.contains(".onEnded { value in"))
    XCTAssertTrue(s.contains("guard isVerticalDragSeek, dragSeekEnabled"))
    XCTAssertTrue(s.contains("lines[target].time - offset"))
    XCTAssertFalse(s.contains("lineProgressSlider"))
    XCTAssertFalse(s.contains("Slider("))
  }

  func testLyricViewRoutesTapToDedicatedCallback() {
    let s = source("LxMusic/Features/Player/LyricView.swift")
    XCTAssertTrue(s.contains("var onLineTap: ((TimeInterval) -> Void)? = nil"))
    XCTAssertTrue(s.contains("if let onLineTap { onLineTap(max(0, line.time - offset)) }"))
    XCTAssertTrue(s.contains("else { onSeek(max(0, line.time - offset)) }"))
  }

  func testNowPlayingLyricTapOpensFullscreenInsteadOfSeeking() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(s.contains("allowsDragSeek: false"))
    XCTAssertTrue(s.contains("onSeek: { _ in }"))
    XCTAssertTrue(s.contains("onLineTap: { _ in showLyricDetail = true }"))
    XCTAssertFalse(s.contains("player.seek(to: time)"))
  }

  func testLyricDetailDragSeekFollowsSetting() {
    let s = source("LxMusic/Features/Player/LyricDetailView.swift")
    XCTAssertTrue(s.contains("@EnvironmentObject private var i18n: LxI18n"))
    XCTAssertTrue(s.contains("allowsDragSeek: true"))
    XCTAssertTrue(s.contains("onSeek: { time in"))
    XCTAssertTrue(s.contains("player.seek(to: time)"))
    XCTAssertTrue(s.contains("settings.bool(\"playDetail.isShowLyricProgressSetting\")"))
    XCTAssertTrue(s.contains("i18n.t(\"lyric__drag_hint\")"))
    XCTAssertTrue(s.contains("i18n.t(\"lyric__tap_hint\")"))
  }

  func testLyricHintLocalizationsExist() {
    for file in [
      "LxMusic/Resources/lang/zh-cn.json",
      "LxMusic/Resources/lang/zh-tw.json",
      "LxMusic/Resources/lang/en-us.json"
    ] {
      let s = source(file)
      XCTAssertTrue(s.contains("\"lyric__tap_hint\""))
      XCTAssertTrue(s.contains("\"lyric__drag_hint\""))
    }
  }

  func testLyricDragResolverUsesMeasuredLineFrames() {
    let frames: [Int: CGRect] = [
      0: CGRect(x: 0, y: 0, width: 100, height: 40),
      1: CGRect(x: 0, y: 40, width: 100, height: 48),
      2: CGRect(x: 0, y: 88, width: 100, height: 40)
    ]
    XCTAssertEqual(
      LyricDragResolver.targetIndex(
        at: 66,
        frames: frames,
        fallbackStartIndex: 0,
        lineCount: 3,
        fallbackRowHeight: 40
      ),
      1
    )
    XCTAssertEqual(
      LyricDragResolver.targetIndex(
        at: 120,
        frames: frames,
        fallbackStartIndex: 0,
        lineCount: 3,
        fallbackRowHeight: 40
      ),
      2
    )
  }

  func testLyricDragResolverFallsBackToVerticalTranslation() {
    XCTAssertEqual(
      LyricDragResolver.targetIndex(
        at: 0,
        frames: [:],
        fallbackStartIndex: 1,
        lineCount: 5,
        fallbackRowHeight: 40,
        translationY: 75
      ),
      3
    )
    XCTAssertEqual(
      LyricDragResolver.targetIndex(
        at: 0,
        frames: [:],
        fallbackStartIndex: 1,
        lineCount: 5,
        fallbackRowHeight: 40,
        translationY: -75
      ),
      0
    )
  }

  func testLyricDragResolverClampsOutOfRangeTargets() {
    let frames: [Int: CGRect] = [9: CGRect(x: 0, y: 0, width: 100, height: 40)]
    XCTAssertEqual(
      LyricDragResolver.targetIndex(
        at: 10,
        frames: frames,
        fallbackStartIndex: 2,
        lineCount: 3,
        fallbackRowHeight: 40
      ),
      2
    )
  }
}
