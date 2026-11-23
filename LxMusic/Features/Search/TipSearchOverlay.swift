import SwiftUI

/// 搜索联想浮层，对照 Android `Search/TipList.tsx` + `components/SearchTipList`：
/// 覆盖结果区全高，列表最高 80%，行高 36、左右 padding 15、单行文本；
/// 点击词条提交搜索，点击空白背景隐藏。
struct TipSearchOverlay: View {
  let tips: [String]
  var onSelect: (String) -> Void
  var onDismiss: () -> Void

  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        ScrollView(showsIndicators: false) {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(tips.enumerated()), id: \.offset) { _, tip in
              Button {
                onSelect(tip)
              } label: {
                Text(tip)
                  .font(.system(size: 15))
                  .foregroundColor(themeManager.color("c-font"))
                  .lineLimit(1)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .frame(height: 36)
                  .padding(.horizontal, 15)
                  .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
            }
          }
        }
        .frame(maxHeight: geometry.size.height * 0.8)
        .background(themeManager.color("c-content-background"))

        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .onTapGesture { onDismiss() }
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return TipSearchOverlay(
    tips: ["晴天", "稻香", "海阔天空"],
    onSelect: { _ in },
    onDismiss: {}
  )
  .previewEnvironment(container)
}