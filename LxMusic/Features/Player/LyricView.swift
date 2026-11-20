import SwiftUI

struct LyricView: View {
  let lyric: Lyric?
  let currentTime: Double
  var offset: TimeInterval = 0
  var fontScale: CGFloat = 1
  let onSeek: (TimeInterval) -> Void

  var body: some View {
    GeometryReader { geometry in
      ScrollViewReader { proxy in
        ScrollView(showsIndicators: false) {
          LazyVStack(spacing: 20) {
            if let lyric, !lyric.lines.isEmpty {
              ForEach(Array(lyric.lines.enumerated()), id: \.offset) { index, line in
                lineView(line, isActive: index == activeIndex)
                  .id(index)
                  .onTapGesture { onSeek(max(0, line.time - offset)) }
              }
            } else if let plainText = lyric?.plainText, !plainText.isEmpty {
              Text(plainText)
                .font(.system(size: 17 * fontScale))
                .foregroundColor(.white.opacity(0.85))
                .multilineTextAlignment(.center)
            } else {
              Text("暂无歌词")
                .font(.system(size: 17 * fontScale))
                .foregroundColor(.white.opacity(0.5))
            }
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, max(24, geometry.size.height * 0.28))
        }
        .onChange(of: activeIndex) { index in
          guard let index else { return }
          withAnimation(.easeInOut(duration: 0.35)) {
            proxy.scrollTo(index, anchor: .center)
          }
        }
        .onAppear {
          if let index = activeIndex {
            proxy.scrollTo(index, anchor: .center)
          }
        }
      }
    }
  }

  private func lineView(_ line: LyricLine, isActive: Bool) -> some View {
    VStack(spacing: 6) {
      Text(line.text)
        .font(.system(
          size: (isActive ? 20 : 17) * fontScale,
          weight: isActive ? .semibold : .regular
        ))
        .foregroundColor(isActive ? .white : .white.opacity(0.45))
        .multilineTextAlignment(.center)
        .scaleEffect(isActive ? 1 : 0.96)
      if let translation = line.translation, !translation.isEmpty {
        Text(translation)
          .font(.system(size: (isActive ? 15 : 13) * fontScale))
          .foregroundColor(isActive ? .white.opacity(0.8) : .white.opacity(0.3))
          .multilineTextAlignment(.center)
      }
    }
    .frame(maxWidth: .infinity)
    .contentShape(Rectangle())
    .animation(.easeInOut(duration: 0.25), value: isActive)
  }

  private var activeIndex: Int? {
    guard let lyric, !lyric.lines.isEmpty else { return nil }
    return lyric.lines.lastIndex { $0.time <= currentTime + offset + 0.15 }
  }
}
