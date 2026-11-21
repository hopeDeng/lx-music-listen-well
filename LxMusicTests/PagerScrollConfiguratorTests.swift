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
