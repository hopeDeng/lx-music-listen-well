import SwiftUI

/// 复刻 M/Main.tsx:253-275 的 scrollEnabled 语义：只禁用户横滑，
/// TabView 的 selection 程序化切换不受影响。SwiftUI TabView(.page) 底层为 UIScrollView。
enum HomePagerMode {
  case enabled
  case disabled

  init(isScrollEnabled: Bool) {
    self = isScrollEnabled ? .enabled : .disabled
  }

  var isScrollEnabled: Bool {
    switch self {
    case .enabled: return true
    case .disabled: return false
    }
  }

  func apply(to scrollView: UIScrollView) {
    scrollView.isScrollEnabled = isScrollEnabled
    scrollView.bounces = false
  }
}

/// 隐藏的 UIView 挂在 TabView 上，向上找到容器后向下定位分页 UIScrollView。
final class PagerConfiguratorView: UIView {}

struct PagerScrollConfigurator: UIViewRepresentable {
  let enabled: Bool

  func makeUIView(context: Context) -> PagerConfiguratorView {
    let view = PagerConfiguratorView(frame: .zero)
    view.isHidden = true
    return view
  }

  func updateUIView(_ uiView: PagerConfiguratorView, context: Context) {
    DispatchQueue.main.async {
      guard let pager = Self.findPager(from: uiView) else { return }
      HomePagerMode(isScrollEnabled: enabled).apply(to: pager)
    }
  }

  /// 从自身 superview 向上找到承载 TabView 的容器，再向下递归找可横向分页的 UIScrollView。
  private static func findPager(from view: UIView) -> UIScrollView? {
    var candidate: UIView? = view.superview
    while let current = candidate {
      if let pager = descend(from: current) { return pager }
      candidate = current.superview
    }
    return nil
  }

  private static func descend(from view: UIView) -> UIScrollView? {
    for subview in view.subviews {
      if let scroll = subview as? UIScrollView,
         scroll.isPagingEnabled || scroll.contentSize.width > scroll.bounds.width {
        return scroll
      }
      if let found = descend(from: subview) { return found }
    }
    return nil
  }
}
