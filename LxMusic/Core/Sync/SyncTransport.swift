import Foundation

enum SyncTransportError: Error, Equatable {
  case closed(code: Int)
  case invalidURL
}

protocol WSConnection: AnyObject {
  func send(_ text: String) async throws
  func receive() async throws -> String
  func close(code: Int)
}

protocol SyncTransport {
  func httpGet(url: String, headers: [String: String]) async throws -> (text: String, code: Int)
  func wsConnect(url: String) async throws -> WSConnection
}

final class URLSessionSyncTransport: SyncTransport {
  private let session = URLSession(configuration: .default)

  func httpGet(url: String, headers: [String: String]) async throws -> (text: String, code: Int) {
    guard let requestURL = URL(string: url) else { throw SyncTransportError.invalidURL }
    var request = URLRequest(url: requestURL, timeoutInterval: 10)
    for (name, value) in headers {
      request.setValue(value, forHTTPHeaderField: name)
    }
    let (data, response) = try await session.data(for: request)
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    return (String(data: data, encoding: .utf8) ?? "", code)
  }

  func wsConnect(url: String) async throws -> WSConnection {
    guard let requestURL = URL(string: url) else { throw SyncTransportError.invalidURL }
    let task = session.webSocketTask(with: requestURL)
    task.maximumMessageSize = 32 * 1024 * 1024
    task.resume()
    return URLSessionWSConnection(task: task)
  }
}

final class URLSessionWSConnection: WSConnection {
  private let task: URLSessionWebSocketTask

  init(task: URLSessionWebSocketTask) {
    self.task = task
  }

  func send(_ text: String) async throws {
    try await task.send(.string(text))
  }

  func receive() async throws -> String {
    do {
      switch try await task.receive() {
      case .string(let text):
        return text
      case .data(let data):
        return String(data: data, encoding: .utf8) ?? ""
      @unknown default:
        return ""
      }
    } catch {
      throw SyncTransportError.closed(code: task.closeCode.rawValue)
    }
  }

  func close(code: Int) {
    task.cancel(with: URLSessionWebSocketTask.CloseCode(rawValue: code) ?? .normalClosure, reason: nil)
  }
}