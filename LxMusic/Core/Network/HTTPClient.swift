import Foundation

struct HTTPTransportError: LocalizedError {
  let url: URL
  let underlying: URLError

  var errorDescription: String? {
    "\(underlying.localizedDescription) (\(underlying.code.rawValue)) \(url.absoluteString)"
  }
}

struct HTTPResponse {
  let statusCode: Int
  let statusMessage: String
  let headers: [String: String]
  let body: String
  let isBinary: Bool
}

final class HTTPClient {
  static let defaultUserAgent = "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/69.0.3497.100 Safari/537.36"

  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  @discardableResult
  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void {
    guard let url = URL(string: url) else {
      completion(.failure(URLError(.badURL)))
      return {}
    }

    var request = URLRequest(url: url)
    request.httpMethod = (options["method"] as? String ?? "get").uppercased()
    if let timeout = options["timeout"] as? Double, timeout > 0 {
      request.timeoutInterval = timeout / 1000
    }

    var headers = options["headers"] as? [String: String] ?? [:]
    if headers["User-Agent"] == nil {
      headers["User-Agent"] = Self.defaultUserAgent
    }

    if let form = options["form"] as? [String: Any] {
      headers["Content-Type"] = headers["Content-Type"] ?? "application/x-www-form-urlencoded"
      let encoded = form
        .map { "\(Self.percentEncode($0.key))=\(Self.percentEncode(String(describing: $0.value)))" }
        .joined(separator: "&")
      request.httpBody = encoded.data(using: .utf8)
    } else if let formData = options["formData"] as? String {
      request.httpBody = formData.data(using: .utf8)
    } else if let body = options["body"] {
      if let string = body as? String {
        request.httpBody = string.data(using: .utf8)
      } else if JSONSerialization.isValidJSONObject(body),
                let data = try? JSONSerialization.data(withJSONObject: body) {
        request.httpBody = data
        headers["Content-Type"] = headers["Content-Type"] ?? "application/json"
      }
    }

    request.allHTTPHeaderFields = headers
    let binary = options["binary"] as? Bool ?? false

    let task = session.dataTask(with: request) { data, response, error in
      if let error = error as? URLError {
        completion(.failure(HTTPTransportError(url: url, underlying: error)))
        return
      }
      if let error = error {
        completion(.failure(error))
        return
      }
      guard let http = response as? HTTPURLResponse else {
        completion(.failure(URLError(.badServerResponse)))
        return
      }
      let body: String
      if binary {
        body = (data ?? Data()).base64EncodedString()
      } else {
        body = String(decoding: data ?? Data(), as: UTF8.self)
      }
      let headerFields = http.allHeaderFields.reduce(into: [String: String]()) { result, pair in
        guard let key = pair.key as? String else { return }
        result[key] = String(describing: pair.value)
      }
      completion(.success(HTTPResponse(
        statusCode: http.statusCode,
        statusMessage: HTTPURLResponse.localizedString(forStatusCode: http.statusCode),
        headers: headerFields,
        body: body,
        isBinary: binary
      )))
    }
    task.resume()
    return { task.cancel() }
  }

  private static func percentEncode(_ value: String) -> String {
    value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
  }
}

protocol HTTPRequesting {
  @discardableResult
  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void
}

extension HTTPClient: HTTPRequesting {}
