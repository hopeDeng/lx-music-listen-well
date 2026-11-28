import Foundation

/// 多选状态模型，复刻 Android `OnlineList/List.tsx:122-175` 的区间选择语义：
/// 普通模式点击 toggle 并设置锚点；区间模式下从锚点到点击行做闭区间并集，点同一行清空。
struct MultiSelectModel {
  var selected: Set<Int> = []
  var anchor: Int?
  var rangeMode = false

  var isActive: Bool { !selected.isEmpty || rangeMode }

  mutating func tap(_ index: Int) {
    if rangeMode, let a = anchor {
      if a == index {
        selected.removeAll()
      } else {
        selected.formUnion(min(a, index)...max(a, index))
      }
    } else {
      if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
      anchor = index
    }
  }

  mutating func toggleSelectAll(count: Int) {
    if selected.count == count { selected.removeAll() }
    else { selected = Set(0..<count) }
  }

  mutating func reset() {
    selected.removeAll()
    anchor = nil
    rangeMode = false
  }
}

func multiSelectIndices<Value: Hashable>(of selected: Set<Value>, in ordered: [Value]) -> Set<Int> {
  Set(selected.compactMap { value in ordered.firstIndex(of: value) })
}

func multiSelectValues<Value: Hashable>(at indices: Set<Int>, in ordered: [Value]) -> Set<Value> {
  Set(indices.compactMap { index in
    guard ordered.indices.contains(index) else { return nil }
    return ordered[index]
  })
}
