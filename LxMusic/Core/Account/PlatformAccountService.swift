import Foundation

enum AccountServiceError: LocalizedError {
  case invalidBaseURL
  case badResponse
  case loginFailed(String)

  var errorDescription: String? {
    switch self {
    case .invalidBaseURL:
      return "登录服务地址无效"
    case .badResponse:
      return "登录服务返回异常"
    case .loginFailed(let message):
      return message
    }
  }
}

struct PlatformAccountService {
  let baseURL: String

  func loginScanURL(source: String) -> URL? {
    URL(string: "\(normalizedBase)/\(pathPrefix(source))/login_scan/")
  }

  func checkCookie(source: String) async throws -> Bool {
    let body = try await get(source: source, action: "getcookie/")
    let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed != "{}", trimmed != "null" else { return false }
    let lower = trimmed.lowercased()
    if lower.contains("error") || lower.contains("失败") || lower.contains("未登录") {
      return false
    }
    return true
  }

  func loginPassword(source: String, account: String, password: String) async throws -> Bool {
    let encodedAccount = account.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? account
    let encodedPassword = password.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? password
    let body = try await get(
      source: source,
      action: "login/?u=\(encodedAccount)&p=\(encodedPassword)"
    )
    let lower = body.lowercased()
    if lower.contains("异地登陆") || lower.contains("验证码") || lower.contains("失败") {
      throw AccountServiceError.loginFailed(
        body.trimmingCharacters(in: .whitespacesAndNewlines)
      )
    }
    return try await checkCookie(source: source)
  }

  func setCookie(source: String, cookie: String) async throws -> Bool {
    let encoded = cookie.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? cookie
    _ = try await post(source: source, action: "setcookie/", form: "data=\(encoded)")
    return try await checkCookie(source: source)
  }

  private var normalizedBase: String {
    var value = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasSuffix("/") { value.removeLast() }
    return value
  }

  private func pathPrefix(_ source: String) -> String {
    switch source {
    case "tx": return "v1/qq"
    case "kg": return "v1/kugou"
    case "kw": return "v1/kuwo"
    case "mg": return "v1/migu"
    default: return "v1/\(source)"
    }
  }

  private func get(source: String, action: String) async throws -> String {
    guard let url = URL(string: "\(normalizedBase)/\(pathPrefix(source))/\(action)") else {
      throw AccountServiceError.invalidBaseURL
    }
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 20
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    return try await send(request)
  }

  private func post(source: String, action: String, form: String) async throws -> String {
    guard let url = URL(string: "\(normalizedBase)/\(pathPrefix(source))/\(action)") else {
      throw AccountServiceError.invalidBaseURL
    }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 20
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.httpBody = form.data(using: .utf8)
    return try await send(request)
  }

  private func send(_ request: URLRequest) async throws -> String {
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw AccountServiceError.badResponse
    }
    let body = String(decoding: data, as: UTF8.self)
    guard (200..<300).contains(http.statusCode) else {
      throw AccountServiceError.loginFailed(body.isEmpty ? "HTTP \(http.statusCode)" : body)
    }
    return body
  }
}
