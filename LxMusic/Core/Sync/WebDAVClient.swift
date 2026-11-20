import Foundation

struct WebDAVConfiguration: Codable, Equatable {
  var serverURL: String
  var username: String
  var password: String
  var remotePath: String

  init(
    serverURL: String = "",
    username: String = "",
    password: String = "",
    remotePath: String = "/lx-music/library.json"
  ) {
    self.serverURL = serverURL
    self.username = username
    self.password = password
    self.remotePath = remotePath
  }

  var isConfigured: Bool {
    !serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  func resolvedURL() -> URL? {
    let base = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !base.isEmpty else { return nil }
    var path = remotePath.trimmingCharacters(in: .whitespacesAndNewlines)
    while path.hasPrefix("/") { path.removeFirst() }
    guard !path.isEmpty else { return URL(string: base) }

    let prefix = base.hasSuffix("/") ? base : base + "/"
    return URL(string: prefix + path)
  }

  var authorizationHeader: String? {
    let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !user.isEmpty else { return nil }
    let raw = "\(user):\(password)"
    guard let data = raw.data(using: .utf8) else { return nil }
    return "Basic \(data.base64EncodedString())"
  }
}

enum WebDAVError: LocalizedError {
  case invalidConfiguration
  case invalidResponse
  case unauthorized(Int)
  case server(Int)

  var errorDescription: String? {
    switch self {
    case .invalidConfiguration:
      return "请先填写有效的 WebDAV 服务器地址与路径"
    case .invalidResponse:
      return "服务器返回了无法识别的响应"
    case .unauthorized:
      return "认证失败，请检查用户名与密码"
    case .server(let code):
      return "服务器返回 HTTP \(code)"
    }
  }
}

protocol WebDAVTransferring {
  func upload(_ data: Data, configuration: WebDAVConfiguration) async throws
  func download(configuration: WebDAVConfiguration) async throws -> Data?
}

final class URLSessionWebDAVTransfer: WebDAVTransferring {
  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  func upload(_ data: Data, configuration: WebDAVConfiguration) async throws {
    guard let url = configuration.resolvedURL() else { throw WebDAVError.invalidConfiguration }
    var request = URLRequest(url: url)
    request.httpMethod = "PUT"
    request.httpBody = data
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let authorization = configuration.authorizationHeader {
      request.setValue(authorization, forHTTPHeaderField: "Authorization")
    }

    let (_, response) = try await session.data(for: request)
    let status = try statusCode(from: response)
    switch status {
    case 200...299:
      return
    case 401, 403:
      throw WebDAVError.unauthorized(status)
    default:
      throw WebDAVError.server(status)
    }
  }

  func download(configuration: WebDAVConfiguration) async throws -> Data? {
    guard let url = configuration.resolvedURL() else { throw WebDAVError.invalidConfiguration }
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    if let authorization = configuration.authorizationHeader {
      request.setValue(authorization, forHTTPHeaderField: "Authorization")
    }

    let (data, response) = try await session.data(for: request)
    let status = try statusCode(from: response)
    switch status {
    case 200...299:
      return data
    case 404:
      return nil
    case 401, 403:
      throw WebDAVError.unauthorized(status)
    default:
      throw WebDAVError.server(status)
    }
  }

  private func statusCode(from response: URLResponse) throws -> Int {
    guard let http = response as? HTTPURLResponse else {
      throw WebDAVError.invalidResponse
    }
    return http.statusCode
  }
}
