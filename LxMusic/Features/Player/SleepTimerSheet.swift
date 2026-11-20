import SwiftUI

struct SleepTimerSheet: View {
  @ObservedObject var timer: SleepTimer
  @Environment(\.dismiss) private var dismiss

  private let columns = [
    GridItem(.flexible(), spacing: 12),
    GridItem(.flexible(), spacing: 12),
    GridItem(.flexible(), spacing: 12)
  ]

  var body: some View {
    NavigationView {
      VStack(alignment: .leading, spacing: 0) {
        Image(systemName: "timer")
          .font(.system(size: 28, weight: .semibold))
          .foregroundColor(LxTheme.cyan)
          .padding(.bottom, 10)

        Text(timer.isActive ? "将在 \(timer.remainingText) 后暂停播放" : "选择定时关闭时间")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(LxTheme.text)

        Text("到达设定时间后自动暂停当前播放。")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
          .padding(.top, 5)

        LazyVGrid(columns: columns, spacing: 12) {
          ForEach(SleepTimer.options, id: \.self) { minutes in
            Button {
              timer.start(minutes: minutes)
              dismiss()
            } label: {
              Text("\(minutes) 分钟")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(LxTheme.gradient.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.top, 24)

        if timer.isActive {
          Button {
            timer.cancel()
          } label: {
            Text("关闭定时")
              .font(.system(size: 14, weight: .medium))
              .foregroundColor(LxTheme.dim)
              .frame(maxWidth: .infinity)
              .frame(height: 44)
              .background(LxTheme.fill)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
          .buttonStyle(.plain)
          .padding(.top, 14)
        }

        Spacer()
      }
      .padding(LxTheme.pagePadding)
      .background(LxTheme.glow.ignoresSafeArea())
      .navigationTitle("定时关闭")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
            .foregroundColor(LxTheme.dim)
        }
      }
    }
    .navigationViewStyle(.stack)
  }
}
