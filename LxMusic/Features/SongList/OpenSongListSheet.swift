import SwiftUI

/// 打开歌单 push 目标（sheet 确认后由广场视图 push 详情）
struct OpenSongListTarget: Hashable {
  let source: String
  let id: String
}

/// 打开歌单输入 sheet，复刻 Android `HeaderBar/OpenList`（Modal + IdInput）：
/// 输入歌单 ID/链接 → 按当前源解析出 ID → 回调 push 详情（name/img 由详情接口回填）。
/// 提示文案 songlist_open_input_tip（不支持跨源等）。链接解析为基础版，
/// 完整解析（重定向/酷狗码等）见 backlog。
struct OpenSongListSheet: View {
  let source: String
  var onOpen: (String) -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss
  @State private var text = ""
  @FocusState private var isFocused: Bool

  var body: some View {
    NavigationView {
      ScrollView {
        VStack(alignment: .leading, spacing: 15) {
          TextField(i18n.t("songlist_open_input_placeholder"), text: $text)
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($isFocused)
            .submitLabel(.go)
            .onSubmit(confirm)
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(themeManager.color("c-primary-input-background"))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

          Text(i18n.t("songlist_open_input_tip"))
            .font(.system(size: 13))
            .foregroundColor(
              themeManager.color("c-600", fallback: themeManager.color("c-font-label"))
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .background(themeManager.color("c-content-background").ignoresSafeArea())
      .navigationTitle(i18n.t("songlist_open"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(i18n.t("confirm"), action: confirm)
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
      .onAppear { isFocused = true }
    }
    .lxPresentationDetents([.medium, .large] as Set<LxDetent>)
  }

  private func confirm() {
    let id = SongListIdParser.parse(text, source: source)
    guard !id.isEmpty else { return }
    onOpen(id)
    dismiss()
  }
}

/// 歌单 ID/链接解析（对照各源 SDK regExps.listDetailLink 的基础版）：
/// 纯 ID 原样返回；链接按源正则提取 ID；无法识别时原样交给详情接口。
enum SongListIdParser {
  static func parse(_ input: String, source: String) -> String {
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    // 对照 Modal.handleConfirm：超长截断 500
    let text = trimmed.count > 500 ? String(trimmed.prefix(500)) : trimmed
    // 纯 ID（无链接特征）直接返回
    if !text.contains("/"), !text.contains("?"), !text.contains("=") {
      return text
    }
    let patterns: [String]
    switch source {
    case "kw":
      patterns = ["/playlist(?:_detail)?/(\\d+)", "/h5app/playlist/(\\d+)"]
    case "kg":
      patterns = ["/(\\d+)\\.html", "/playlist/(\\d+)"]
    case "tx":
      patterns = ["/playlist/(\\d+)", "[?&]id=(\\d+)"]
    case "wy":
      patterns = ["[?&]id=(\\d+)", "/playlist/(\\d+)"]
    case "mg":
      patterns = ["/playlist/(\\d+)"]
    default:
      patterns = ["/playlist/(\\d+)", "[?&]id=(\\d+)"]
    }
    for pattern in patterns {
      guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
      let range = NSRange(text.startIndex..., in: text)
      if let match = regex.firstMatch(in: text, range: range),
         let idRange = Range(match.range(at: 1), in: text) {
        return String(text[idRange])
      }
    }
    return text
  }
}

#Preview {
  let container = PreviewContainer.make()
  return OpenSongListSheet(source: "wy") { _ in }
    .previewEnvironment(container)
}