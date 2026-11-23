import SwiftUI

/// 歌单广场，复刻 Android `screens/Home/Views/SongList`（index/Content/HeaderBar/TagList）：
/// - 顶栏高 38 横排：SortTab 横向文本 tab（左右 padding 14，选中高亮 + 底部下划线）
///   + 当前分类按钮（无分类显示「默认」，点击开分类抽屉）+ 打开歌单（输入 ID/链接 sheet）
///   + 音源下拉 SourceSelector
/// - 分类抽屉：侧滑（宽 80% 上限 560，左/右跟随 common.drawerLayoutPosition），
///   点选关抽屉并重载
/// - 卡片网格：SongListCardGrid（自适应列数 + 分页 30/页 + 下拉刷新 + footer 三态）
/// - 卡片/打开歌单均 push SongListDetailView（id/source/name/img）
struct SongListCategoryView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: SongListCategoryViewModel

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  @State private var isTagDrawerOpen = false
  @State private var isOpenSheetPresented = false
  @State private var openTarget: OpenSongListTarget?
  @State private var isOpenLinkActive = false

  init(service: OnlineSongListProviding, source: String, playback: PlaybackController) {
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListCategoryViewModel(service: service, source: source)
    )
  }

  private var drawerEdge: Edge {
    settings.string("common.drawerLayoutPosition") == "right" ? .trailing : .leading
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: drawerEdge == .leading ? .leading : .trailing) {
        VStack(spacing: 0) {
          headerBar
          SongListCardGrid(
            lists: viewModel.lists,
            status: viewModel.listStatus,
            service: viewModel.service,
            playback: playback,
            onLoadMore: { Task { await viewModel.loadMore() } },
            onRefresh: { await viewModel.refresh() }
          )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        if isTagDrawerOpen {
          Color.black.opacity(0.35)
            .ignoresSafeArea()
            .onTapGesture { setTagDrawer(open: false) }
            .transition(.opacity)

          SongListTagDrawer(
            groups: viewModel.tagGroups,
            activeId: viewModel.selectedTagId ?? "",
            onSelect: { name, id in
              setTagDrawer(open: false)
              Task { await viewModel.selectTag(name: name, id: id) }
            }
          )
          .frame(width: min(geometry.size.width * 0.8, 560))
          .frame(maxHeight: .infinity)
          .background(themeManager.color("c-content-background"))
          .transition(.move(edge: drawerEdge))
        }
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .task {
      await viewModel.activate()
    }
    .sheet(isPresented: $isOpenSheetPresented) {
      OpenSongListSheet(source: viewModel.source) { id in
        openTarget = OpenSongListTarget(source: viewModel.source, id: id)
        isOpenLinkActive = true
      }
      .environmentObject(themeManager)
      .environmentObject(i18n)
    }
    // 打开歌单 sheet 确认后 push 详情（NavigationView 下用 isActive 链接）
    .background(
      NavigationLink(isActive: $isOpenLinkActive) {
        if let target = openTarget {
          SongListDetailView(
            service: viewModel.service,
            source: target.source,
            id: target.id,
            title: "",
            cover: nil,
            playback: playback
          )
        }
      } label: {
        EmptyView()
      }
      .hidden()
    )
  }

  // MARK: - 顶栏（对照 HeaderBar：高 38 横排 SortTab + Tag + OpenList + SourceSelector）

  private var headerBar: some View {
    HStack(spacing: 0) {
      sortTabs
      tagButton
      openButton
      sourceSelector
    }
    .frame(height: 38)
  }

  /// SortTab（对照 SortTab.tsx：横向 ScrollView，按钮左右 padding 14，
  /// 文字 padding 2/3 + 底部下划线，选中 c-primary-font-active/c-primary-background-active）
  private var sortTabs: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 0) {
        ForEach(viewModel.sorts) { sort in
          Button {
            Task { await viewModel.selectSort(sort.id) }
          } label: {
            VStack(spacing: 0) {
              Text(i18n.t("songlist_\(sort.tid)"))
                .font(.system(size: 15))
                .foregroundColor(
                  viewModel.sortId == sort.id
                    ? themeManager.color("c-primary-font-active")
                    : themeManager.color("c-font")
                )
                .padding(.horizontal, 2)
                .padding(.vertical, 3)
              Rectangle()
                .fill(
                  viewModel.sortId == sort.id
                    ? themeManager.color("c-primary-background-active")
                    : Color.clear
                )
                .frame(height: 1.5)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
    .frame(maxWidth: .infinity)
  }

  /// 当前分类按钮（对照 CurrentTagBtn：左右 padding 15，无分类名显示「默认」）
  private var tagButton: some View {
    Button {
      setTagDrawer(open: true)
    } label: {
      Text(
        viewModel.selectedTagName.isEmpty
          ? i18n.t("songlist_tag_default")
          : viewModel.selectedTagName
      )
      .font(.system(size: 15))
      .foregroundColor(themeManager.color("c-font"))
      .lineLimit(1)
      .padding(.horizontal, 15)
      .frame(height: 38)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .fixedSize(horizontal: true, vertical: false)
  }

  /// 打开歌单按钮（对照 OpenList：左右 padding 12，文案 songlist_open）
  private var openButton: some View {
    Button {
      isOpenSheetPresented = true
    } label: {
      Text(i18n.t("songlist_open"))
        .font(.system(size: 15))
        .foregroundColor(themeManager.color("c-font"))
        .padding(.horizontal, 12)
        .frame(height: 38)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .fixedSize(horizontal: true, vertical: false)
  }

  /// 音源下拉（对照 SourceSelector：文字按钮 + Menu，源名受 common.sourceNameType）
  private var sourceSelector: some View {
    Menu {
      ForEach(SongListCategoryViewModel.sourceIds, id: \.self) { id in
        Button {
          Task { await viewModel.selectSource(id) }
        } label: {
          if id == viewModel.source {
            Label(sourceName(id), systemImage: "checkmark")
          } else {
            Text(sourceName(id))
          }
        }
      }
    } label: {
      Text(sourceName(viewModel.source))
        .font(.system(size: 15))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 38)
        .contentShape(Rectangle())
    }
    .fixedSize(horizontal: true, vertical: false)
  }

  // MARK: - Helpers

  private func setTagDrawer(open: Bool) {
    withAnimation(.easeInOut(duration: 0.25)) {
      isTagDrawerOpen = open
    }
  }

  /// 源名受 common.sourceNameType（alias 别名 / real 原名），对照 useSourceListI18n
  private func sourceName(_ id: String) -> String {
    let type = settings.string("common.sourceNameType")
    return i18n.t("source_\(type)_\(id)")
  }
}

#Preview {
  let container = PreviewContainer.make()
  return SongListCategoryView(
    service: PreviewFakeSongListService(),
    source: "wy",
    playback: container.playback
  )
  .previewEnvironment(container)
}