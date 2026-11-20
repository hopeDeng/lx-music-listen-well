import SwiftUI

struct SyncSettingsSection: View {
  @ObservedObject var sync: SyncService

  @State private var serverURL = ""
  @State private var username = ""
  @State private var password = ""
  @State private var remotePath = ""
  @State private var didLoad = false

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("数据同步（WebDAV）")
        .font(.system(size: 12, weight: .medium))
        .foregroundColor(LxTheme.faint)
        .padding(.leading, 4)

      VStack(alignment: .leading, spacing: 0) {
        field("服务器地址（如 https://dav.example.com/remote.php/dav/files/name/）", text: $serverURL)
        field("用户名（可选）", text: $username)
        secureField("密码（可选）", text: $password)
        field("远端文件路径", text: $remotePath)
          .padding(.bottom, 12)

        Rectangle().fill(LxTheme.line).frame(height: 1)

        HStack(spacing: 10) {
          Button(action: upload) {
            HStack(spacing: 6) {
              Image(systemName: "arrow.up.circle")
              Text("上传备份")
            }
            .font(.system(size: 13.5, weight: .medium))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(LxTheme.gradient)
            .clipShape(Capsule())
          }
          .buttonStyle(.plain)
          .disabled(sync.isBusy)

          Button(action: download) {
            HStack(spacing: 6) {
              Image(systemName: "arrow.down.circle")
              Text("下载并合并")
            }
            .font(.system(size: 13.5, weight: .medium))
            .foregroundColor(LxTheme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(LxTheme.fill)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .disabled(sync.isBusy)
        }
        .padding(12)

        statusView

        if let date = sync.lastSyncedAt {
          Text("上次同步：\(Self.dateFormatter.string(from: date))")
            .font(.system(size: 11))
            .foregroundColor(LxTheme.faint)
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }

        Text("仅同步「我的收藏」、自建歌单与最近播放。上传会覆盖远端备份，下载会与本地合并去重；密码仅保存在本机。")
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
          .padding(.horizontal, 14)
          .padding(.bottom, 12)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .lxCard(padding: 0)
    }
    .onAppear(perform: loadConfiguration)
  }

  @ViewBuilder
  private var statusView: some View {
    switch sync.status {
    case .idle:
      EmptyView()
    case .working(let text):
      HStack(spacing: 8) {
        ProgressView().tint(LxTheme.cyan)
        Text(text)
          .font(.system(size: 12))
          .foregroundColor(LxTheme.dim)
      }
      .padding(.horizontal, 14)
      .padding(.bottom, 10)
    case .success(let text):
      Text(text)
        .font(.system(size: 12))
        .foregroundColor(LxTheme.cyan)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    case .failure(let text):
      Text(text)
        .font(.system(size: 12))
        .foregroundColor(LxTheme.pink)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func field(_ placeholder: String, text: Binding<String>) -> some View {
    TextField(placeholder, text: text)
      .font(.system(size: 14))
      .foregroundColor(LxTheme.text)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .padding(.horizontal, 12)
      .padding(.vertical, 11)
      .background(LxTheme.fill)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(LxTheme.line, lineWidth: 1)
      )
      .padding(.horizontal, 12)
      .padding(.top, 12)
  }

  private func secureField(_ placeholder: String, text: Binding<String>) -> some View {
    SecureField(placeholder, text: text)
      .font(.system(size: 14))
      .foregroundColor(LxTheme.text)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .padding(.horizontal, 12)
      .padding(.vertical, 11)
      .background(LxTheme.fill)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(LxTheme.line, lineWidth: 1)
      )
      .padding(.horizontal, 12)
      .padding(.top, 10)
  }

  private func loadConfiguration() {
    guard !didLoad else { return }
    didLoad = true
    serverURL = sync.configuration.serverURL
    username = sync.configuration.username
    password = sync.configuration.password
    remotePath = sync.configuration.remotePath
  }

  private func applyConfiguration() {
    sync.configuration = WebDAVConfiguration(
      serverURL: serverURL,
      username: username,
      password: password,
      remotePath: remotePath
    )
  }

  private func upload() {
    applyConfiguration()
    Task { await sync.upload() }
  }

  private func download() {
    applyConfiguration()
    Task { await sync.download() }
  }

  private static let dateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "MM-dd HH:mm"
    return formatter
  }()
}
