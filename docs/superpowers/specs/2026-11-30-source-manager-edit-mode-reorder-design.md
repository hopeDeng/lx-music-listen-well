# 自定义源管理：系统编辑模式排序设计

日期：2026-11-30

## 背景

自定义源管理页曾使用 List 行的 `onDrag` / `onDrop` 实现排序。已修正投放目标下标到 SwiftUI `move(fromOffsets:toOffset:)` 的换算，但用户真机复测仍出现松手后回到原位，说明自定义拖放路径在该页面不可靠。用户要求若不好解决就改为最稳妥的排序方式，并已选择系统编辑模式排序。

## 目标

- 用户在自定义源管理页能稳定改变用户脚本顺序，且顺序持久化。
- 内置源保持第 0 位，不能被移动。
- 排序逻辑可被单元测试覆盖，不依赖 UI 手势模拟。
- 不引入新的本地化文案。

## 非目标

- 不继续调试或增强自定义 `onDrag` / `onDrop` 方案。
- 不新增每行上下按钮、序号输入框或其他自定义排序控件。
- 不改变激活音源规则；激活仍由 `common.apiSource` 单选决定。
- 不改变音源导入、删除、更新提示开关等行为。

## 方案

### UI 与交互

- 在 `SourceManagerView` 顶部头部区域增加系统 `EditButton`，由 SwiftUI 显示「编辑 / 完成」。
- 仅当 `store.userScriptCount > 1` 时显示编辑入口；用户脚本少于 2 个时没有可排序对象。
- 进入编辑模式后，List 显示系统自带排序把手。用户移动把手触发 `.onMove`。
- 移除行和 footer 上的 `.onDrag`、`.onDrop`、投放高亮状态及相关 handler。
- 退出编辑模式不改变当前排序结果。

### 排序规则与数据流

- `.onMove` 挂在动态 `ForEach(store.scripts)` 上，接收 `IndexSet` 与 `destination`。
- 抽取纯函数 `SourceReorder.canMove(from:to:in:)` 做校验：
  - 只允许移动 1 行。
  - `source` 与 `destination` 都必须大于 0，确保内置源固定第 0 位。
  - `destination` 不得越界。
  - 用户脚本数量必须大于 1。
  - 通过 `reorderedIDs` 判断确实发生移动，无实际变化则拒绝。
- 校验通过后复用现有 `ScriptStore.move(fromOffsets:toOffset:)` 持久化 catalog，并调用 `reload()` 更新管理器状态。
- SwiftUI `onMove` 的闭包没有返回值；校验失败时直接返回，不写盘、不刷新，List 会保持原数据源顺序。

### 清理

- 删除 `dropTargetID`、`isDroppingAtEnd`、`dropTargetBinding(for:)`、`handleDrop(_:targetID:)`、`applyReorder(draggedID:targetID:)`。
- 删除已不再使用的 `SourceReorder.moveDestination`。
- 删除与自定义拖放绑定的单元测试断言和测试，替换为编辑模式排序断言。

### 测试

- `ScriptStoreTests`：
  - 用户脚本从后向前移动成功。
  - 用户脚本从前向后移动成功。
  - 试图移到内置源之前或移动内置源均被拒绝。
  - 无实际移动被拒绝。
  - 少于 2 个用户脚本时拒绝排序。
- `GlobalLayoutTests`：
  - `SourceManagerView.swift` 包含 `EditButton`、`.onMove`、`store.move(fromOffsets:`。
  - 不再包含 `.onDrag`、`.onDrop`、`NSItemProvider(object:`、自定义手势和投放状态。
- 验证：定向测试 RED/GREEN、全量测试、`git diff --check`，最后按用户要求打包 IPA。

## 权衡

- 系统编辑模式仍处于拖拽交互，但使用 SwiftUI 标准 List reorder 路径，不再依赖本页自定义 drop target 与 item provider 传输。
- 用户需要点击「编辑」进入排序，再点击「完成」退出，操作步骤比直接拖动略多。
- 内置源固定不动，避免把默认源移到用户源之后造成语义混乱。

## 验收标准

- 真机进入编辑模式后，用户脚本可通过系统把手稳定移动到目标位置。
- 重启应用后顺序保持不变。
- 内置源始终排在首位且不可移动。
- 全量单测通过，IPA 打包成功。
