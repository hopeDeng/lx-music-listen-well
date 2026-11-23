import SwiftUI

/// 不喜欢规则编辑弹窗（对照 Android `settings/Other/DislikeEditModal.tsx`）：
/// TextEditor 草稿 + placeholder + 规则说明；确认 → overwrite + toast；取消关闭。
/// 纯 SwiftUI 头部（关闭/标题/确认），规避 iOS18 sheet NavigationView toolbar 点击失效。
struct DislikeEditSheet: View {
  @EnvironmentObject private var dislike: DislikeStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  var onSaved: () -> Void = {}

  @State private var draft = ""

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        Text(i18n.t("setting__other_dislike_list"))
          .font(.system(size: 17, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
        HStack {
          Button(i18n.t("close")) { dismiss() }
            .buttonStyle(.plain)
            .foregroundColor(themeManager.color("c-primary"))
          Spacer()
          Button(i18n.t("confirm")) { save() }
            .buttonStyle(.plain)
            .foregroundColor(themeManager.color("c-primary"))
        }
      }
      .padding(.horizontal, 16)
      .padding(.top, 14)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          ZStack(alignment: .topLeading) {
            TextEditor(text: $draft)
              .font(.system(size: 14))
              .foregroundColor(themeManager.color("c-font"))
              .lxScrollContentBackgroundHidden()
              .frame(minHeight: 180)
              .padding(8)
              .background(themeManager.color("c-primary-input-background"))
              .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            if draft.isEmpty {
              Text(i18n.t("setting_dislike_list_input_tip"))
                .font(.system(size: 14))
                .foregroundColor(themeManager.color("c-font-label"))
                .padding(.horizontal, 13)
                .padding(.vertical, 16)
                .allowsHitTesting(false)
            }
          }
          Text(i18n.t("setting_dislike_list_tips"))
            .font(.system(size: 12))
            .foregroundColor(themeManager.color("c-font-label"))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .lxPresentationDetents([.large] as Set<LxDetent>)
    .onAppear { draft = dislike.rules.canonical }
  }

  private func save() {
    dislike.overwrite(draft)
    onSaved()
    dismiss()
  }
}

#Preview {
  let container = PreviewContainer.make()
  return DislikeEditSheet()
    .previewEnvironment(container)
}