import SwiftUI

/// 调整位置弹窗，复刻 Android `Mylist/MusicList/MusicPositionModal.tsx`：
/// 输入 1 基序号（numberPad），显示当前列表歌曲总数，
/// 确认 → store.updatePosition(toIndex: 输入-1，越界钳制到列表范围)。
struct MusicPositionSheet: View {
  let song: OnlineSong
  let listID: String

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  @State private var text = ""
  @FocusState private var focused: Bool

  private var totalCount: Int {
    library.playlist(id: listID)?.songs.count ?? 0
  }

  private var inputNumber: Int? {
    Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  var body: some View {
    NavigationView {
      VStack(alignment: .leading, spacing: 12) {
        Text(i18n.t("change_position_music_title", ["name": song.name]))
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
        Text("当前列表共 \(totalCount) 首歌曲") // i18n 缺总数提示键，暂用中文
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
        TextField(i18n.t("change_position_tip"), text: $text)
          .keyboardType(.numberPad)
          .focused($focused)
          .font(.system(size: 15))
          .padding(10)
          .background(themeManager.color("c-primary-input-background"))
          .clipShape(RoundedRectangle(cornerRadius: 4))
        Spacer(minLength: 0)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .navigationTitle(i18n.t("change_position"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(i18n.t("dialog_confirm")) { confirm() }
            .disabled((inputNumber ?? 0) < 1)
        }
      }
    }
    .lxPresentationDetents([LxDetent.height(260)] as Set<LxDetent>)
    .onAppear { focused = true }
  }

  private func confirm() {
    guard let num = inputNumber, num >= 1 else { return }
    // 1 基 → 0 基，钳制到 [0, count-1]（updatePosition 内部亦钳制）
    let target = min(num, max(totalCount, 1)) - 1
    library.updatePosition(id: listID, song: MusicInfo(onlineSong: song), toIndex: target)
    dismiss()
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MusicPositionSheet(
    song: previewSong("p1", "晴天", "周杰伦"),
    listID: UserLibraryStore.defaultID
  )
  .previewEnvironment(container)
}