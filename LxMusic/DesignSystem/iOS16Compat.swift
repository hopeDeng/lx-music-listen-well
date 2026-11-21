import SwiftUI

enum LxDetent: Hashable {
  case large
  case medium
  case height(CGFloat)
}

extension View {
  /// iOS 16 起可指定 sheet 高度档位；iOS 15 保持系统默认（large）。
  @ViewBuilder
  func lxPresentationDetents(_ detents: Set<LxDetent>) -> some View {
    if #available(iOS 16.0, *) {
      self.presentationDetents(Set(detents.map { detent in
        switch detent {
        case .large: return PresentationDetent.large
        case .medium: return PresentationDetent.medium
        case .height(let h): return PresentationDetent.height(h)
        }
      }))
    } else {
      self
    }
  }

  /// iOS 16 起可显示 sheet 顶部拖拽指示条；iOS 15 无对应 API。
  @ViewBuilder
  func lxPresentationDragIndicator(_ visible: Bool) -> some View {
    if #available(iOS 16.0, *) {
      self.presentationDragIndicator(visible ? .visible : .hidden)
    } else {
      self
    }
  }

  /// iOS 16 起可隐藏 TextEditor/List 的系统背景；iOS 15 保持默认。
  @ViewBuilder
  func lxScrollContentBackgroundHidden() -> some View {
    if #available(iOS 16.0, *) {
      self.scrollContentBackground(.hidden)
    } else {
      self
    }
  }

  /// iOS 16 起可在滚动时自动收起键盘；iOS 15 保持默认。
  @ViewBuilder
  func lxScrollDismissesKeyboard() -> some View {
    if #available(iOS 16.0, *) {
      self.scrollDismissesKeyboard(.immediately)
    } else {
      self
    }
  }
}
