import SwiftUI

struct AccountBindingView: View {
  @EnvironmentObject private var account: AccountStore
  @Environment(\.presentationMode) private var presentationMode
  @AppStorage(AccountStore.baseURLKey) private var baseURL = AccountStore.defaultBaseURL

  @State private var baseURLDraft = ""
  @State private var showUnbindConfirm = false

  var body: some View {
    NavigationView {
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 0) {
          if let bound = account.bound {
            boundCard(bound)
              .padding(.horizontal, LxTheme.pagePadding)
              .padding(.top, 12)
          }

          Text("选择平台")
            .font(.system(size: 16.5, weight: .semibold))
            .foregroundColor(LxTheme.text)
            .padding(.horizontal, LxTheme.pagePadding)
            .padding(.top, 22)
            .padding(.bottom, 12)

          VStack(spacing: 0) {
            ForEach(Array(AccountPlatform.all.enumerated()), id: \.element.id) { index, platform in
              NavigationLink {
                AccountLoginView(
                  platform: platform,
                  onBound: { presentationMode.wrappedValue.dismiss() }
                )
              } label: {
                platformRow(platform)
              }
              .buttonStyle(.plain)

              if index < AccountPlatform.all.count - 1 {
                Rectangle()
                  .fill(LxTheme.line)
                  .frame(height: 1)
                  .padding(.leading, 64)
              }
            }
          }
          .background(LxTheme.surface)
          .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
              .stroke(LxTheme.line, lineWidth: 1)
          )
          .padding(.horizontal, LxTheme.pagePadding)

          Text("登录服务")
            .font(.system(size: 16.5, weight: .semibold))
            .foregroundColor(LxTheme.text)
            .padding(.horizontal, LxTheme.pagePadding)
            .padding(.top, 22)
            .padding(.bottom, 12)

          VStack(alignment: .leading, spacing: 10) {
            TextField(AccountStore.defaultBaseURL, text: $baseURLDraft)
              .font(.system(size: 13.5))
              .foregroundColor(LxTheme.text)
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
              .keyboardType(.URL)
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
              .background(LxTheme.surface2)
              .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 10) {
              Text("基于 wp_MusicApi 部署的登录服务地址")
                .font(.system(size: 11))
                .foregroundColor(LxTheme.faint)
              Spacer(minLength: 0)
              Button {
                let value = baseURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                baseURL = value.isEmpty ? AccountStore.defaultBaseURL : value
              } label: {
                Text("保存")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundColor(LxTheme.cyan)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(12)
          .background(LxTheme.surface)
          .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .stroke(LxTheme.line, lineWidth: 1)
          )
          .padding(.horizontal, LxTheme.pagePadding)

          Text("绑定后首页会优先展示该平台的内容；账号信息仅保存在本机，登录 Cookie 由服务端保存。该登录服务暂未提供用户收藏/歌单读取接口，收藏与歌单目前保存在本机。")
            .font(.system(size: 11.5))
            .foregroundColor(LxTheme.faint)
            .padding(.horizontal, LxTheme.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
      }
      .background(LxTheme.glow.ignoresSafeArea())
      .navigationTitle("账号绑定")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("关闭") { presentationMode.wrappedValue.dismiss() }
            .foregroundColor(LxTheme.dim)
        }
      }
    }
    .navigationViewStyle(.stack)
    .onAppear { baseURLDraft = baseURL }
    .alert("解除绑定", isPresented: $showUnbindConfirm) {
      Button("取消", role: .cancel) {}
      Button("解除", role: .destructive) { account.unbind() }
    } message: {
      Text("解除后首页将恢复使用默认推荐来源。")
    }
  }

  private func boundCard(_ bound: BoundPlatformAccount) -> some View {
    HStack(spacing: 12) {
      Image(systemName: "person.crop.circle.badge.checkmark")
        .font(.system(size: 20, weight: .semibold))
        .foregroundColor(LxTheme.cyan)
        .frame(width: 42, height: 42)
        .background(LxTheme.cyan.opacity(0.12))
        .clipShape(Circle())

      VStack(alignment: .leading, spacing: 3) {
        Text(bound.accountName)
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(LxTheme.text)
          .lineLimit(1)
        Text("\(bound.platformName) · 已绑定")
          .font(.system(size: 11.5))
          .foregroundColor(LxTheme.faint)
      }
      Spacer(minLength: 0)
      Button {
        showUnbindConfirm = true
      } label: {
        Text("解除")
          .font(.system(size: 12, weight: .medium))
          .foregroundColor(LxTheme.dim)
          .padding(.horizontal, 10)
          .frame(height: 28)
          .background(LxTheme.fill)
          .clipShape(Capsule())
      }
      .buttonStyle(.plain)
    }
    .padding(14)
    .background(LxTheme.surface)
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(LxTheme.line, lineWidth: 1)
    )
  }

  private func platformRow(_ platform: AccountPlatform) -> some View {
    HStack(spacing: 12) {
      Image(systemName: platform.icon)
        .font(.system(size: 16, weight: .semibold))
        .foregroundColor(.white)
        .frame(width: 36, height: 36)
        .background(
          LinearGradient(
            colors: platform.colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

      VStack(alignment: .leading, spacing: 3) {
        Text(platform.name)
          .font(.system(size: 14.5))
          .foregroundColor(LxTheme.text)
        Text(platform.detail)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
      }
      Spacer(minLength: 0)

      if account.bound?.source == platform.id {
        Text("已绑定")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundColor(LxTheme.cyan)
      }

      Image(systemName: "chevron.right")
        .font(.system(size: 11, weight: .semibold))
        .foregroundColor(LxTheme.faint)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .contentShape(Rectangle())
  }
}

struct AccountLoginView: View {
  let platform: AccountPlatform
  let onBound: () -> Void

  @EnvironmentObject private var account: AccountStore
  @Environment(\.presentationMode) private var presentationMode
  @AppStorage(AccountStore.baseURLKey) private var baseURL = AccountStore.defaultBaseURL

  @State private var method: AccountLoginMethod
  @State private var accountName = ""
  @State private var password = ""
  @State private var cookie = ""
  @State private var isSubmitting = false
  @State private var errorMessage: String?
  @State private var qrToken = UUID().uuidString

  init(platform: AccountPlatform, onBound: @escaping () -> Void) {
    self.platform = platform
    self.onBound = onBound
    _method = State(initialValue: platform.methods.first ?? .cookie)
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 0) {
        platformHeader

        if platform.methods.count > 1 {
          HStack(spacing: 8) {
            ForEach(platform.methods) { item in
              Button {
                method = item
                errorMessage = nil
              } label: {
                HStack(spacing: 4) {
                  Image(systemName: item.icon)
                    .font(.system(size: 11, weight: .semibold))
                  Text(item.title)
                    .font(.system(size: 12, weight: method == item ? .semibold : .regular))
                }
                .foregroundColor(method == item ? .white : LxTheme.dim)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(method == item ? LxTheme.gradient : LinearGradient(colors: [LxTheme.fill, LxTheme.fill], startPoint: .top, endPoint: .bottom))
                .clipShape(Capsule())
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, LxTheme.pagePadding)
          .padding(.top, 16)
        }

        Group {
          switch method {
          case .qrCode:
            qrCodeSection
          case .password:
            passwordSection
          case .cookie:
            cookieSection
          }
        }
        .padding(.horizontal, LxTheme.pagePadding)
        .padding(.top, 16)

        if let errorMessage {
          Text(errorMessage)
            .font(.system(size: 12))
            .foregroundColor(LxTheme.pink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, LxTheme.pagePadding)
            .padding(.top, 10)
        }

        Text("绑定后首页优先展示\(platform.name)的内容。账号信息仅保存在本机。")
          .font(.system(size: 11.5))
          .foregroundColor(LxTheme.faint)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, LxTheme.pagePadding)
          .padding(.top, 18)
          .padding(.bottom, 30)
      }
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .navigationTitle(platform.name)
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarHidden(false)
  }

  private var platformHeader: some View {
    HStack(spacing: 12) {
      Image(systemName: platform.icon)
        .font(.system(size: 20, weight: .semibold))
        .foregroundColor(.white)
        .frame(width: 48, height: 48)
        .background(
          LinearGradient(
            colors: platform.colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

      VStack(alignment: .leading, spacing: 4) {
        Text(platform.name)
          .font(.system(size: 17, weight: .bold))
          .foregroundColor(LxTheme.text)
        Text(platform.loginHint)
          .font(.system(size: 11.5))
          .foregroundColor(LxTheme.faint)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 14)
  }

  private var qrCodeSection: some View {
    VStack(spacing: 14) {
      ZStack {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .fill(LxTheme.surface)

        AsyncImage(url: scanURL) { phase in
          switch phase {
          case .success(let image):
            image
              .resizable()
              .interpolation(.none)
              .scaledToFit()
              .padding(14)
          case .failure:
            VStack(spacing: 8) {
              Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 26))
                .foregroundColor(LxTheme.faint)
              Text("二维码获取失败，请检查登录服务地址")
                .font(.system(size: 12))
                .foregroundColor(LxTheme.faint)
            }
          default:
            ProgressView().tint(LxTheme.dim)
          }
        }
        .frame(height: 210)
      }
      .frame(height: 220)
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(LxTheme.line, lineWidth: 1)
      )

      HStack(spacing: 12) {
        Button {
          qrToken = UUID().uuidString
          errorMessage = nil
        } label: {
          Text("刷新二维码")
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(LxTheme.dim)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(LxTheme.fill)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)

        Button {
          verifyScan()
        } label: {
          Text(isSubmitting ? "检测中…" : "我已完成扫码")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(LxTheme.gradient)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
        .opacity(isSubmitting ? 0.6 : 1)
      }
    }
  }

  private var passwordSection: some View {
    VStack(spacing: 12) {
      TextField("QQ 账号", text: $accountName)
        .font(.system(size: 15))
        .foregroundColor(LxTheme.text)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(.numberPad)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(LxTheme.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

      SecureField("QQ 密码", text: $password)
        .font(.system(size: 15))
        .foregroundColor(LxTheme.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(LxTheme.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

      Button {
        loginWithPassword()
      } label: {
        Text(isSubmitting ? "登录中…" : "登录并绑定")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 12)
          .background(LxTheme.gradient)
          .clipShape(Capsule())
      }
      .buttonStyle(.plain)
      .disabled(isSubmitting)
      .opacity(isSubmitting ? 0.6 : 1)

      Button {
        completeBind(name: accountName, method: .password)
      } label: {
        Text("仅保存到本机")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
      }
      .buttonStyle(.plain)
    }
  }

  private var cookieSection: some View {
    VStack(spacing: 12) {
      ZStack(alignment: .topLeading) {
        if cookie.isEmpty {
          Text("粘贴浏览器中的 Cookie，例如：uin=o123456; qm_keyst=...")
            .font(.system(size: 12.5))
            .foregroundColor(LxTheme.faint)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        TextEditor(text: $cookie)
          .font(.system(size: 12.5))
          .foregroundColor(LxTheme.text)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .frame(height: 130)
          .padding(8)
          .background(Color.clear)
      }
      .background(LxTheme.surface2)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

      Button {
        verifyCookie()
      } label: {
        Text(isSubmitting ? "验证中…" : "验证并绑定")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 12)
          .background(LxTheme.gradient)
          .clipShape(Capsule())
      }
      .buttonStyle(.plain)
      .disabled(isSubmitting)
      .opacity(isSubmitting ? 0.6 : 1)

      Button {
        completeBind(name: accountName, method: .cookie)
      } label: {
        Text("仅保存到本机")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
      }
      .buttonStyle(.plain)
    }
  }

  private var scanURL: URL? {
    guard var components = URLComponents(string: "\(normalizedBase)/v1/qq/login_scan/") else {
      return nil
    }
    components.queryItems = [URLQueryItem(name: "t", value: qrToken)]
    return components.url
  }

  private var normalizedBase: String {
    var value = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasSuffix("/") { value.removeLast() }
    return value
  }

  private var service: PlatformAccountService {
    PlatformAccountService(baseURL: baseURL)
  }

  private func verifyScan() {
    isSubmitting = true
    errorMessage = nil
    Task {
      do {
        if try await service.checkCookie(source: platform.id) {
          completeBind(name: accountName, method: .qrCode)
        } else {
          errorMessage = "尚未检测到登录状态，请在手机上确认后重试"
        }
      } catch {
        errorMessage = error.localizedDescription
      }
      isSubmitting = false
    }
  }

  private func loginWithPassword() {
    let user = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !user.isEmpty, !password.isEmpty else {
      errorMessage = "请输入账号和密码"
      return
    }
    isSubmitting = true
    errorMessage = nil
    Task {
      do {
        if try await service.loginPassword(source: platform.id, account: user, password: password) {
          completeBind(name: user, method: .password)
        } else {
          errorMessage = "登录失败，请检查账号密码或改用扫码登录"
        }
      } catch {
        errorMessage = error.localizedDescription
      }
      isSubmitting = false
    }
  }

  private func verifyCookie() {
    let value = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else {
      errorMessage = "请粘贴 Cookie"
      return
    }
    isSubmitting = true
    errorMessage = nil
    Task {
      do {
        if try await service.setCookie(source: platform.id, cookie: value) {
          completeBind(name: accountName, method: .cookie)
        } else {
          errorMessage = "Cookie 未通过验证，请确认已登录后再复制"
        }
      } catch {
        errorMessage = error.localizedDescription
      }
      isSubmitting = false
    }
  }

  private func completeBind(name: String, method: AccountLoginMethod) {
    account.bind(platform: platform, accountName: name, method: method)
    presentationMode.wrappedValue.dismiss()
    onBound()
  }
}
