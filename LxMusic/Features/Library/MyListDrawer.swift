import SwiftUI

struct MyListDrawer: View {
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager

  var onSelect: (String) -> Void
  var onManage: (String) -> Void

  var body: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(spacing: 0) {
        ForEach(library.userPlaylists) { playlist in
          row(id: playlist.id, name: playlist.name)
        }
      }
      .padding(.vertical, 4)
    }
    .background(themeManager.color("c-content-background").ignoresSafeArea())
  }

  private func row(id: String, name: String) -> some View {
    HStack(spacing: 0) {
      Button {
        onSelect(id)
      } label: {
        Text(name)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
          .padding(.leading, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .frame(height: 40)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Button {
        onManage(id)
      } label: {
        Text("⋮")
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-350"))
          .frame(width: 36, height: 40)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.trailing, 5)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MyListDrawer(
    onSelect: { _ in },
    onManage: { _ in }
  )
  .previewEnvironment(container)
}
