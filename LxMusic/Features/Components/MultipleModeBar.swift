import SwiftUI

/// 多选底部悬浮栏，复刻 Android `OnlineList/MultipleModeBar.tsx`：
/// 高 40；单选/区间互斥（激活背景 c-button-background）、全选·反选（文案随 isSelectAll）、取消（reset 退出）。
/// 出现/消失动画由父视图以 transition + withAnimation 驱动。
struct MultipleModeBar: View {
  @Binding var model: MultiSelectModel
  /// 当前列表总数，用于全选/反选判定
  let count: Int
  var onExit: () -> Void = {}
  var onMore: (() -> Void)? = nil

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  private var isSelectAll: Bool { count > 0 && model.selected.count == count }

  var body: some View {
    HStack(spacing: 0) {
      // 单选 / 区间（互斥，占据剩余宽度）
      HStack(spacing: 0) {
        modeButton(title: i18n.t("list_select_single"), active: !model.rangeMode) {
          model.rangeMode = false
        }
        modeButton(title: i18n.t("list_select_range"), active: model.rangeMode) {
          model.rangeMode = true
        }
      }
      .frame(maxWidth: .infinity)

      barButton(title: i18n.t(isSelectAll ? "list_select_unall" : "list_select_all")) {
        model.toggleSelectAll(count: count)
      }
      barButton(title: i18n.t("list_select_cancel")) {
        model.reset()
        onExit()
      }
      if let onMore {
        Button(action: onMore) {
          Image(systemName: "ellipsis.circle")
            .font(.system(size: 17))
            .foregroundColor(themeManager.color("c-button-font"))
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .frame(height: 40)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 0.5)
    }
  }

  private func modeButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-button-font"))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(active ? themeManager.color("c-button-background") : Color.clear)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func barButton(title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-button-font"))
        .padding(.horizontal, 18)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewContainer.make()
  return MultipleModeBar(model: .constant(MultiSelectModel()), count: 3)
    .previewEnvironment(container)
}