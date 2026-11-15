import SwiftUI

struct PlayerQueueSheet: View {
  @ObservedObject var playback: PlaybackController
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationView {
      List {
        ForEach(Array(playback.queue.enumerated()), id: \.offset) { index, song in
          Button {
            playback.play(queue: playback.queue, startingAt: index)
            dismiss()
          } label: {
            HStack(spacing: 10) {
              Text("\(index + 1)")
                .font(.caption)
                .foregroundColor(isCurrent(index) ? LxTheme.red : .secondary)
                .frame(width: 22, alignment: .trailing)
              VStack(alignment: .leading, spacing: 2) {
                Text(song.name)
                  .font(.subheadline)
                  .foregroundColor(isCurrent(index) ? LxTheme.red : .primary)
                  .lineLimit(1)
                Text(song.singer)
                  .font(.caption)
                  .foregroundColor(.secondary)
                  .lineLimit(1)
              }
            }
          }
        }
      }
      .navigationTitle("播放队列")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .navigationBarTrailing) {
          Button("关闭") { dismiss() }
        }
      }
    }
  }

  private func isCurrent(_ index: Int) -> Bool {
    playback.currentIndex == index
  }
}
