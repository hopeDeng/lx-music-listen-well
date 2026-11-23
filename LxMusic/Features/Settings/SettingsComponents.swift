import SwiftUI

/// 设置页通用件，对照 Android `screens/Home/Views/Setting/components/`：
/// Section（左 5px 主题色竖线标题）/ SubTitle（paddingLeft 25 子标题）/
/// CheckBoxItem（paddingLeft 25 开关行）/ InputItem（onBlur 回写规范化值）/
/// common/CheckBox（need=true 内联单选：已选中项 disabled 不可取消）。

// MARK: - Section（components/Section.tsx）

/// 分组大标题：左侧 5px c-primary 竖线 + 15 号 c-font 标题。
struct LxSection<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 12) {
        Rectangle()
          .fill(themeManager.color("c-primary"))
          .frame(width: 5, height: 18)
        Text(title)
          .font(.system(size: 15))
          .foregroundColor(themeManager.color("c-font"))
      }
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - SubTitle（components/SubTitle.tsx）

/// 组内子标题：容器 paddingLeft 25，标题 marginLeft -10（净 15）。
struct LxSubTitle<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
        .padding(.leading, 15)
      content()
    }
    .padding(.leading, 25)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - 开关行（components/CheckBoxItem.tsx）

/// 开关行：标题 14 c-font + Toggle tint c-primary，即时写 LxSettings。
struct LxCheckRow: View {
  let title: String
  let key: String
  var tip: String? = nil
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    Toggle(isOn: Binding(
      get: { settings.bool(key) },
      set: { settings.set(key, $0) }
    )) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
        if let tip {
          Text(tip)
            .font(.system(size: 11))
            .foregroundColor(themeManager.color("c-font-label"))
            .multilineTextAlignment(.leading)
        }
      }
    }
    .tint(themeManager.color("c-primary"))
    .padding(.leading, 25)
    .padding(.vertical, 4)
  }
}

// MARK: - 内联单选组（common/CheckBox/index.tsx:38-48 need 语义）

struct LxRadioOption: Identifiable {
  let id: String
  let label: String
}

/// 内联 CheckBox 组单选（need=true）：圆圈勾选图标 + 文字，横排 wrap
/// （vertical=true 时竖排，对照 Basic/Source.tsx 列表）。已选中项
/// disabled，点击不取消；选中项 c-primary。
struct LxRadioGroup: View {
  let options: [LxRadioOption]
  let selected: String
  var vertical: Bool = false
  let onSelect: (String) -> Void
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    if vertical {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(options) { item($0) }
      }
    } else {
      SearchFlowLayout(spacing: 15, lineSpacing: 8) {
        ForEach(options) { item($0) }
      }
    }
  }

  private func item(_ option: LxRadioOption) -> some View {
    let isActive = option.id == selected
    return Button {
      guard !isActive else { return }
      onSelect(option.id)
    } label: {
      HStack(spacing: 6) {
        Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 16))
          .foregroundColor(
            isActive
              ? themeManager.color("c-primary")
              : themeManager.color("c-font-label")
          )
        Text(option.label)
          .font(.system(size: 14))
          .foregroundColor(
            isActive
              ? themeManager.color("c-primary")
              : themeManager.color("c-font")
          )
          .multilineTextAlignment(.leading)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(isActive)
  }
}

// MARK: - 输入行（components/InputItem.tsx）

/// 标题 + TextField：失焦（onBlur）时回调 onChanged(text, callback)，
/// 由调用方规范化后经 callback 回写显示值。背景 c-primary-input-background，
/// 圆角 4，maxWidth 300，paddingLeft 25。
struct LxInputRow: View {
  let label: String
  let value: String
  var placeholder: String = ""
  var keyboard: UIKeyboardType = .default
  let onChanged: (String, @escaping (String) -> Void) -> Void

  @State private var text: String
  @FocusState private var focused: Bool
  @EnvironmentObject private var themeManager: LxThemeManager

  init(
    label: String,
    value: String,
    placeholder: String = "",
    keyboard: UIKeyboardType = .default,
    onChanged: @escaping (String, @escaping (String) -> Void) -> Void
  ) {
    self.label = label
    self.value = value
    self.placeholder = placeholder
    self.keyboard = keyboard
    self.onChanged = onChanged
    _text = State(initialValue: value)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
      TextField(placeholder, text: $text)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
        .keyboardType(keyboard)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .focused($focused)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(themeManager.color("c-primary-input-background"))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .frame(maxWidth: 300, alignment: .leading)
        .onChange(of: focused) { isFocused in
          if !isFocused { commit() }
        }
        .onSubmit { commit() }
    }
    .padding(.leading, 25)
    .onChange(of: value) { newValue in
      if newValue != text { text = newValue }
    }
  }

  private func commit() {
    onChanged(text) { normalized in
      text = normalized
    }
  }
}

// MARK: - 滑块行（LyricDesktop TextSize/ViewWidth 等，T4 使用）

/// 标题 + 当前值 + Slider（tint c-primary，maxWidth 300）。
struct LxSliderRow: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  var step: Double = 1
  var valueText: ((Double) -> String)? = nil
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Text(title)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
        Text(valueText?(value) ?? "\(Int(value))")
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      Slider(value: $value, in: range, step: step)
        .tint(themeManager.color("c-primary"))
        .frame(maxWidth: 300)
    }
    .padding(.leading, 25)
  }
}

#Preview("LxSection") {
  let container = PreviewContainer.make()
  return LxSection(title: "预览分组") {
    Text("预览内容")
      .font(.system(size: 14))
  }
  .previewEnvironment(container)
}

#Preview("LxSubTitle") {
  let container = PreviewContainer.make()
  return LxSubTitle(title: "预览子标题") {
    Text("预览内容")
      .font(.system(size: 13))
  }
  .previewEnvironment(container)
}

#Preview("LxCheckRow") {
  let container = PreviewContainer.make()
  return LxCheckRow(title: "预览开关", key: "preview.checkRow", tip: "预览说明文字")
    .previewEnvironment(container)
}

#Preview("LxRadioGroup") {
  let container = PreviewContainer.make()
  return LxRadioGroup(
    options: [
      LxRadioOption(id: "a", label: "选项 A"),
      LxRadioOption(id: "b", label: "选项 B"),
      LxRadioOption(id: "c", label: "选项 C"),
    ],
    selected: "b"
  ) { _ in }
    .previewEnvironment(container)
}

#Preview("LxInputRow") {
  let container = PreviewContainer.make()
  return LxInputRow(label: "预览输入", value: "预览内容", placeholder: "请输入内容") { text, callback in
    callback(text)
  }
  .previewEnvironment(container)
}

#Preview("LxSliderRow") {
  let container = PreviewContainer.make()
  @State var value = 50.0
  return LxSliderRow(title: "预览滑块", value: $value, range: 0...100, step: 1)
    .previewEnvironment(container)
}