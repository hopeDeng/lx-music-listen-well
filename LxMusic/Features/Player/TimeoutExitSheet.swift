import SwiftUI

/// 定时退出弹窗（对照 Android `components/TimeoutExitEditModal.tsx`）：
/// 分钟自由输入（上限 1440）+「播完当前曲再退出」开关（player.timeoutExitPlayed 默认 true）
/// + 开始/更新定时；进行中显示剩余时间与取消定时按钮。
/// 到时语义由 PlaybackController.handleTimeoutExit 裁定（SleepTimer.onFire）。
struct TimeoutExitSheet: View {
  @ObservedObject var timer: SleepTimer
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  @State private var minutesText = ""

  private static let maxMinutes = 1440
  private static let timeoutExitKey = "player.timeoutExit"
  private static let playedKey = "player.timeoutExitPlayed"

  private var parsedMinutes: Int? {
    let trimmed = minutesText.trimmingCharacters(in: .whitespaces)
    guard let value = Int(trimmed), value > 0 else { return nil }
    return min(value, Self.maxMinutes)
  }

  var body: some View {
    NavigationView {
      VStack(alignment: .leading, spacing: 16) {
        statusTip

        HStack(spacing: 8) {
          TextField(i18n.t("timeout_exit_input_tip"), text: $minutesText)
            .keyboardType(.numberPad)
            .font(.system(size: 15))
            .foregroundColor(themeManager.color("c-font"))
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(themeManager.color("c-primary-input-background"))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
          Text(i18n.t("timeout_exit_min"))
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
        }

        Toggle(isOn: Binding(
          get: { settings.bool(Self.playedKey) },
          set: { settings.set(Self.playedKey, $0) }
        )) {
          Text(i18n.t("timeout_exit_label_isPlayed"))
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
        }
        .tint(themeManager.color("c-primary"))

        Button {
          startTimer()
        } label: {
          // i18n 缺「开始定时」键，未激活时暂中文；激活时用「更新定时」
          Text(timer.isActive ? i18n.t("timeout_exit_btn_update") : "开始定时")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
              themeManager.color("c-primary")
                .opacity(parsedMinutes == nil ? 0.4 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(parsedMinutes == nil)

        if timer.isActive {
          Button {
            timer.cancel()
          } label: {
            Text(i18n.t("timeout_exit_btn_cancel"))
              .font(.system(size: 14, weight: .medium))
              .foregroundColor(themeManager.color("c-font-label"))
              .frame(maxWidth: .infinity)
              .frame(height: 44)
              .background(themeManager.color("c-content-background"))
              .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
          }
          .buttonStyle(.plain)
        }

        Spacer(minLength: 0)
      }
      .padding(20)
      .background(themeManager.color("c-app-background").ignoresSafeArea())
      .navigationTitle(i18n.t("timeout_exit_tip_off"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
      }
      .onAppear {
        if minutesText.isEmpty {
          minutesText = settings.string(Self.timeoutExitKey)
        }
      }
    }
    .navigationViewStyle(.stack)
    .lxPresentationDetents([.medium] as Set<LxDetent>)
    .lxPresentationDragIndicator(true)
  }

  private var statusTip: some View {
    Text(
      timer.isActive
        ? i18n.t("timeout_exit_tip_on", ["time": timer.remainingText])
        : i18n.t("timeout_exit_tip_off")
    )
    .font(.system(size: 14))
    .foregroundColor(themeManager.color("c-font"))
  }

  private func startTimer() {
    guard let minutes = parsedMinutes else { return }
    timer.start(minutes: minutes)
    settings.set(Self.timeoutExitKey, String(minutes))
    dismiss()
  }
}

#Preview {
  let container = PreviewContainer.make()
  return TimeoutExitSheet(timer: container.sleepTimer)
    .previewEnvironment(container)
}