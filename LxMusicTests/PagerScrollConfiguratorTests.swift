import XCTest
import SwiftUI
@testable import LxMusic

@MainActor
final class PagerScrollConfiguratorTests: XCTestCase {
  private var window: UIWindow?

  func testDisabledModeStopsUserPagingAndBounce() {
    let scroll = makeScroll()

    HomePagerMode(isScrollEnabled: false).apply(to: scroll)

    XCTAssertFalse(scroll.isScrollEnabled)
    XCTAssertFalse(scroll.bounces)
  }

  func testEnabledModeRestoresUserPagingAndKeepsBounceOff() {
    let scroll = makeScroll()
    scroll.isScrollEnabled = false

    HomePagerMode(isScrollEnabled: true).apply(to: scroll)

    XCTAssertTrue(scroll.isScrollEnabled)
    XCTAssertFalse(scroll.bounces)
  }

  func testRepresentableDisablesUnderlyingPager() async throws {
    let scroll = try await makePager(enabled: false)

    XCTAssertFalse(scroll.isScrollEnabled)
    XCTAssertFalse(scroll.bounces)
  }

  func testRepresentableEnablesUnderlyingPager() async throws {
    let scroll = try await makePager(enabled: true)
    scroll.isScrollEnabled = false

    let refreshed = try await makePager(enabled: true, existing: scroll)

    XCTAssertTrue(refreshed.isScrollEnabled)
    XCTAssertFalse(refreshed.bounces)
  }

  func testOnlineListRowsDoNotBlockVerticalOrPagerScrolling() async throws {
    let container = PreviewContainer.make()
    let songs = (0..<60).map { previewSong("scroll-\($0)", "歌曲\($0)", "歌手") }
    let host = UIHostingController(rootView:
      TabView {
        OnlineListView(songs: songs, playback: container.playback)
          .tag(0)
        Text("第二页")
          .tag(1)
      }
      .tabViewStyle(.page(indexDisplayMode: .never))
      .background(
        PagerScrollConfigurator(enabled: true)
          .frame(width: 0, height: 0)
      )
      .previewEnvironment(container)
    )
    let probeWindow = UIWindow(frame: UIScreen.main.bounds)
    probeWindow.rootViewController = host
    probeWindow.makeKeyAndVisible()
    window = probeWindow
    host.loadViewIfNeeded()
    host.view.layoutIfNeeded()
    for _ in 0..<20 {
      await Task.yield()
      try? await Task.sleep(nanoseconds: 10_000_000)
    }

    let views = Self.descendants(in: host.view)
    let scrolls = views.compactMap { $0 as? UIScrollView }
    guard let pager = scrolls.first(where: { $0.isPagingEnabled }),
          let vertical = scrolls.first(where: {
            !$0.isPagingEnabled && $0.contentSize.height > $0.bounds.height
          }) else {
      XCTFail("hosting 层级中应同时有分页滚动视图和纵向歌曲列表")
      return
    }

    XCTAssertTrue(pager.isScrollEnabled, "首页横滑分页不能被歌曲行禁用")
    XCTAssertTrue(vertical.isScrollEnabled, "歌曲列表纵向滚动不能被长按手势禁用")
    XCTAssertTrue(pager.contentSize.width > pager.bounds.width,
                  "首页分页滚动视图需保留多页内容宽度")
    XCTAssertTrue(vertical.contentSize.height > vertical.bounds.height,
                  "歌曲列表需保留超出一屏的内容高度")
    XCTAssertTrue(vertical.panGestureRecognizer.isEnabled,
                  "歌曲列表纵向 pan 手势需保持启用")
    XCTAssertTrue(pager.panGestureRecognizer.isEnabled,
                  "首页分页 pan 手势需保持启用")
  }

  private static func descendants(in view: UIView) -> [UIView] {
    var result = [view]
    for subview in view.subviews {
      result.append(contentsOf: descendants(in: subview))
    }
    return result
  }

  private func makeScroll() -> UIScrollView {
    let scroll = UIScrollView()
    scroll.isPagingEnabled = true
    scroll.isScrollEnabled = true
    scroll.bounces = true
    return scroll
  }

  private func makePager(enabled: Bool, existing: UIScrollView? = nil) async throws -> UIScrollView {
    let host = UIHostingController(
      rootView: TestPager(enabled: enabled, scroll: existing ?? makeScroll())
    )
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = host
    window.makeKeyAndVisible()
    self.window = window
    host.loadViewIfNeeded()
    host.view.layoutIfNeeded()
    for _ in 0..<10 {
      await Task.yield()
      try? await Task.sleep(nanoseconds: 5_000_000)
    }
    guard let scroll = Self.findPager(in: host.view) else {
      XCTFail("应在 hosting 层级中找到测试用分页 UIScrollView")
      return existing ?? makeScroll()
    }
    return scroll
  }

  private static func findPager(in view: UIView) -> UIScrollView? {
    if let scroll = view as? UIScrollView,
       scroll.accessibilityIdentifier == "pager-under-test" {
      return scroll
    }
    for subview in view.subviews {
      if let found = findPager(in: subview) { return found }
    }
    return nil
  }
}

private struct TestPager: View {
  let enabled: Bool
  let scroll: UIScrollView

  var body: some View {
    TestPagerScrollView(scroll: scroll)
      .background(
        PagerScrollConfigurator(enabled: enabled)
          .frame(width: 0, height: 0)
      )
  }
}

private struct TestPagerScrollView: UIViewRepresentable {
  let scroll: UIScrollView

  func makeUIView(context: Context) -> UIScrollView {
    scroll.accessibilityIdentifier = "pager-under-test"
    scroll.isPagingEnabled = true
    scroll.bounces = true
    return scroll
  }

  func updateUIView(_ uiView: UIScrollView, context: Context) {}
}
