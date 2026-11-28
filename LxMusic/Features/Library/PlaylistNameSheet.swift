import SwiftUI

struct PlaylistNameSheet: View {
  let title: String
  var initialName = ""
  let commitTitle: String
  let onCommit: (String) -> Void

  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.presentationMode) private var presentationMode
  @State private var name = ""

  var body: some View {
    NavigationView {
      VStack(alignment: .leading, spacing: 14) {
        TextField("歌单名称", text: $name)
          .font(.system(size: 15))
          .foregroundColor(LxTheme.text)
          .padding(.horizontal, 14)
          .padding(.vertical, 12)
          .background(LxTheme.surface2)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

        Button {
          let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !trimmed.isEmpty else { return }
          onCommit(trimmed)
          presentationMode.wrappedValue.dismiss()
        } label: {
          Text(commitTitle)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(LinearGradient(colors: [LxTheme.violet, LxTheme.blue], startPoint: .leading, endPoint: .trailing))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .opacity(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)

        Spacer()
      }
      .padding(LxTheme.pagePadding)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(LxTheme.bg.ignoresSafeArea())
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("done")) { presentationMode.wrappedValue.dismiss() }
            .foregroundColor(LxTheme.dim)
        }
      }
    }
    .navigationViewStyle(.stack)
    .onAppear { name = initialName }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return PlaylistNameSheet(
    title: "新建歌单",
    initialName: "我的歌单",
    commitTitle: "确定",
    onCommit: { _ in }
  )
  .previewEnvironment(container)
}
