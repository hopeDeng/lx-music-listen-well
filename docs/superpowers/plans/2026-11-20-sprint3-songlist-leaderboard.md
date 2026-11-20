# Sprint 3 歌单 + 排行榜 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 复刻 Android 歌单广场（排序 tab/分类抽屉/打开歌单/卡片网格）、歌单详情（头部/ActionBar/收藏整单/播放全部）、排行榜（音源+榜单抽屉+歌曲列表），复用 OnlineListView。

**Architecture:** 重建现有 SongList/Leaderboard 视图为 Android 布局，复用 S2 的 OnlineListView 与现有 ViewModel 请求逻辑。收藏整单建本地列表并记 sourceListId；播放全部播已加载列表。

**Tech Stack:** SwiftUI iOS16、XCTest、OnlineSourceService（songListTags/songListByTag/songListSearch/songListDetail/boards/boardSongs）、UserLibraryStore、OnlineListView。

**权威参考（Android，相对 lx-music-mobile/src/）：**
- 广场：`screens/Home/Views/SongList/`（HeaderBar:48 SortTab+CurrentTagBtn+OpenList+SourceSelector；TagList/List:35 分组胶囊抽屉；components/Songlist/List:114 网格 MIN_WIDTH110 GAP20 最少2列；ListItem:24 正方形封面圆角4+2行名字12号，无播放量/作者）
- 详情：`screens/SonglistDetail/`（Header:86 70×70封面+播放量底部黑半透明白字12+歌单名14+简介13灰4行，无作者；ActionBar:35 三等宽按钮 收藏歌单/播放全部/返回；listAction:12 播放全部 setTempList+后台拉全量；:34 收藏 createList id={source}_{md5(listId)} 记 sourceListId；syncSourceList 更新跟踪）
- 排行榜：`screens/Home/Views/Leaderboard/Vertical/`（HeaderBar:40 音源下拉+当前榜单名按钮；BoardsList 在侧抽屉宽82%上限200；ListItem:38 纯文字14号选中 chevron+高亮，长按 Menu 播放/收藏；默认 constant:131 source=kw boardId=kw__16 热歌榜；切源自动选首榜）
- 数据：SortInfo kw=[new,hot]；kw tags hotTag+tags 分组；play_count 已格式化万/亿。

**iOS 现有：** SongListCategoryView/ViewModel、SongListDetailView/ViewModel、LeaderboardView/ViewModel、BoardDetailView/ViewModel（NetEase 风格，需重建布局，复用请求逻辑）。OnlineListView（songs/status/showSource/isMultiSelect/playback/onLoadMore/onRefresh）。UserLibraryStore.createPlaylist/add。

**构建/测试：** destination 'platform=iOS Simulator,name=iPhone 16 Pro'，timeout 600000。每 Task 提交。

---

### Task 1: 歌单广场重建

**Files:**
- Modify: `LxMusic/Features/SongList/SongListCategoryView.swift` + ViewModel
- Create: `LxMusic/Features/SongList/SongListTagDrawer.swift`、`SongListCardGrid.swift`、`OpenSongListSheet.swift`

- [ ] **Step 1: 顶栏** SortTab 横向文本 tab（选中高亮+下划线，kw new/hot，切源重置 sortId=首项）+ Tag 按钮（当前分类名/默认，开抽屉）+ 打开歌单按钮（弹输入 ID/链接 sheet 解析 push 详情）+ 音源下拉。
- [ ] **Step 2: 分类抽屉** SongListTagDrawer：分组（默认+热门 hotTag+各分类按 parent_name 标题）流式胶囊（圆角4 字号13 padding12/8 间距10 选中高亮），点选关抽屉重载。
- [ ] **Step 3: 卡片网格** SongListCardGrid：自适应列数（width/(110+20) 最少2 上限10），正方形封面圆角4+阴影+2行名字12号，末尾补空白对齐；分页 onEndReached+footer 三态+下拉刷新。
- [ ] **Step 4: 构建验证** build SUCCEEDED。
- [ ] **Step 5: Commit** `feat: replicate songlist plaza with sort tabs, tag drawer, card grid`

---

### Task 2: 歌单详情重建

**Files:**
- Modify: `LxMusic/Features/SongList/SongListDetailView.swift` + ViewModel

- [ ] **Step 1: 头部**（随列表滚动 ListHeader）：70×70 封面圆角4+播放量底部黑半透明白字12 覆盖；右侧歌单名14 1行+简介13灰最多4行（无作者）。数据优先传入 info，详情接口回填 desc/playCount/img。
- [ ] **Step 2: ActionBar** 头部下方三等宽文字按钮 收藏歌单/播放全部/返回（padding12 字号13；未加载完成前两个无效）。
- [ ] **Step 3: 行为** 播放全部→playback.play(queue: 已加载列表, startingAt:0)（temp-list+后台全量优化记 Backlog S5）；收藏→若已有同 sourceListId 确认更新，否则拉全量 createPlaylist+add 记 sourceListId，toast 成功（自动更新跟踪 listUpdateInfo 记 Backlog）。
- [ ] **Step 4: 歌曲列表** 复用 OnlineListView（分页/多选/菜单）。
- [ ] **Step 5: 构建+测试** build+test 无回归。
- [ ] **Step 6: Commit** `feat: replicate songlist detail header, action bar, favorite and play-all`

---

### Task 3: 排行榜重建

**Files:**
- Modify: `LxMusic/Features/Leaderboard/LeaderboardView.swift` + ViewModel、BoardDetailView.swift

- [ ] **Step 1: 顶栏** 音源下拉+当前榜单名按钮（开榜单抽屉）。默认 source=kw boardId=kw__16（热歌榜）；切源自动选该源首榜。
- [ ] **Step 2: 榜单抽屉** BoardsList 侧抽屉（宽82%上限200）：纯文字行14号 padding10，选中 chevron-right+高亮；单击切榜重载歌曲+保存+关抽屉；长按 Menu 播放/收藏。
- [ ] **Step 3: 歌曲列表** 复用 OnlineListView（boardSongs 分页）。
- [ ] **Step 4: 构建+测试+截图** build+test；模拟器截图 /tmp/s3-board.png 确认顶栏+抽屉+列表。
- [ ] **Step 5: Commit** `feat: replicate leaderboard with board drawer and default kw hot board`

---

### Task 4: 接入壳 + 收尾

**Files:**
- Modify: `LxMusic/Navigation/DrawerTabShell.swift`（歌单/排行榜 Tab 用重建视图）

- [ ] **Step 1: 装配** 歌单 Tab→SongListCategoryView、排行榜 Tab→LeaderboardView；歌单卡片/详情 push 链路接通。
- [ ] **Step 2: 端到端截图** 广场网格/分类抽屉/详情头部+ActionBar/排行榜抽屉。/tmp/s3-plaza.png、s3-detail.png、s3-board.png。
- [ ] **Step 3: 全量测试 + IPA**。
- [ ] **Step 4: Commit + backlog 回顾**（Sprint 3 段；Backlog：temp-list 播放优化 S5、listUpdateInfo 自动更新跟踪、打开歌单链接解析完善）。

## Sprint 3 验收
- 歌单广场/详情/排行榜布局交互对齐 Android，复用 OnlineListView；收藏整单/播放全部可用。
- 全量测试通过，截图验证，IPA。