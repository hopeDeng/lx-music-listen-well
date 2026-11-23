import SwiftUI

/// 分类抽屉内容，复刻 Android `SongList/TagList`（List + TagGroup）：
/// ScrollView 多组——「默认」单项（无标题）+ 各分类按 parent_name 分组标题，
/// 流式胶囊（圆角 4、字号 13、padding 12/8、间距 10、选中高亮），
/// 点选回调由父视图关闭抽屉并重载列表。
struct SongListTagDrawer: View {
  let groups: [SongListCategoryViewModel.TagGroup]
  let activeId: String
  var onSelect: (String, String) -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 0) {
        // 「默认」单项（对照 list[0]：name 为空不显示分组标题）
        SearchFlowLayout(spacing: 10, lineSpacing: 10) {
          tagButton(name: i18n.t("songlist_tag_default"), id: "")
        }

        ForEach(groups) { group in
          let title = group.name == "__hot__" ? i18n.t("songlist_tag_hot") : group.name
          if !title.isEmpty {
            Text(title)
              .font(.system(size: 15))
              .foregroundColor(themeManager.color("c-font-label"))
              .padding(.top, 15)
              .padding(.bottom, 10)
          }
          SearchFlowLayout(spacing: 10, lineSpacing: 10) {
            ForEach(group.tags) { tag in
              tagButton(name: tag.name, id: tag.id)
            }
          }
        }

        // 标签未加载完成（仅默认组）时显示加载中（对照 blankView list_loading）
        if groups.isEmpty {
          Text(i18n.t("list_loading"))
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-font-label"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        }
      }
      .padding(.top, 15)
      .padding(.leading, 15)
      .padding(.trailing, 5)
      .padding(.bottom, 15)
    }
  }

  // MARK: - 胶囊（对照 TagGroup：选中项渲染为不可点 View，其余为 Button）

  @ViewBuilder
  private func tagButton(name: String, id: String) -> some View {
    if id == activeId {
      capsule(name: name, selected: true)
    } else {
      Button {
        onSelect(name, id)
      } label: {
        capsule(name: name, selected: false)
      }
      .buttonStyle(.plain)
    }
  }

  private func capsule(name: String, selected: Bool) -> some View {
    Text(name)
      .font(.system(size: 13))
      .foregroundColor(
        selected
          ? themeManager.color("c-primary-font-active")
          : themeManager.color("c-font")
      )
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .background(themeManager.color("c-button-background"))
      .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
      .contentShape(Rectangle())
  }
}

#Preview {
  let container = PreviewContainer.make()
  let groups: [SongListCategoryViewModel.TagGroup] = [
    .init(name: "__hot__", tags: [
      OnlineTag(raw: ["name": .string("流行"), "id": .string("t1")], fallbackSource: "wy"),
      OnlineTag(raw: ["name": .string("摇滚"), "id": .string("t2")], fallbackSource: "wy"),
    ]),
    .init(name: "语种", tags: [
      OnlineTag(raw: ["name": .string("华语"), "id": .string("t3")], fallbackSource: "wy"),
      OnlineTag(raw: ["name": .string("英语"), "id": .string("t4")], fallbackSource: "wy"),
    ]),
  ]
  return SongListTagDrawer(
    groups: groups,
    activeId: "t1",
    onSelect: { _, _ in }
  )
  .previewEnvironment(container)
}