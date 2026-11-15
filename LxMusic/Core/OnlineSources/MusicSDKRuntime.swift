import Foundation
import JavaScriptCore

enum MusicSDKRuntimeError: LocalizedError {
  case bundleMissing
  case contextUnavailable
  case scriptMissing
  case javascript(String)
  case callTimeout

  var errorDescription: String? {
    switch self {
    case .bundleMissing:
      return "缺少 music-sdk.js 资源"
    case .contextUnavailable:
      return "无法创建 JavaScript 上下文"
    case .scriptMissing:
      return "music-sdk.js 未导出调用入口"
    case .javascript(let message):
      return "musicSdk 执行失败：\(message)"
    case .callTimeout:
      return "musicSdk 调用超时"
    }
  }
}

protocol MusicSDKCalling {
  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String
}

struct UnavailableMusicSDK: MusicSDKCalling {
  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String {
    throw MusicSDKRuntimeError.bundleMissing
  }
}

final class MusicSDKRuntime {
  private let context: JSContext
  private let http: HTTPRequesting
  private let timeout: TimeInterval
  private let lock = NSLock()
  private var continuations: [Int: CheckedContinuation<String, Error>] = [:]
  private var timeoutTasks: [Int: Task<Void, Never>] = [:]
  private var httpCancels: [Int: () -> Void] = [:]
  private var nextCallID = 1

  convenience init(http: HTTPRequesting = HTTPClient(), timeout: TimeInterval = 25) throws {
    guard let url = Bundle.main.url(forResource: "music-sdk", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      throw MusicSDKRuntimeError.bundleMissing
    }
    try self.init(script: script, http: http, timeout: timeout)
  }

  init(script: String, http: HTTPRequesting = HTTPClient(), timeout: TimeInterval = 25) throws {
    self.http = http
    self.timeout = timeout
    guard let context = JSContext() else {
      throw MusicSDKRuntimeError.contextUnavailable
    }
    self.context = context

    let crypto: @convention(block) (String, String) -> String = { [weak self] op, payload in
      self?.handleCrypto(op: op, payloadJSON: payload)
        ?? Self.response(ok: false, value: nil, error: "runtime released")
    }
    let startHTTP: @convention(block) (Int, String) -> Void = { [weak self] id, json in
      self?.startHTTP(id: id, requestJSON: json)
    }
    let cancelHTTP: @convention(block) (Int) -> Void = { [weak self] id in
      self?.cancelHTTP(id: id)
    }
    let done: @convention(block) (Int, String) -> Void = { [weak self] id, json in
      self?.finishCall(id: id, json: json)
    }

    context.setObject(crypto, forKeyedSubscript: "__lx_msdk_crypto__" as NSString)
    context.setObject(startHTTP, forKeyedSubscript: "__lx_msdk_http__" as NSString)
    context.setObject(cancelHTTP, forKeyedSubscript: "__lx_msdk_http_cancel__" as NSString)
    context.setObject(done, forKeyedSubscript: "__lx_msdk_call_done__" as NSString)

    context.exception = nil
    context.evaluateScript(script)
    if let exception = context.exception {
      throw MusicSDKRuntimeError.javascript(exception.toString() ?? "unknown")
    }
    guard context.objectForKeyedSubscript("__lx_msdk_call__")?.isUndefined == false else {
      throw MusicSDKRuntimeError.scriptMissing
    }
  }

  @discardableResult
  func call(
    source: String,
    module: String,
    method: String,
    arguments: [Any] = []
  ) async throws -> String {
    let argsData = try JSONSerialization.data(withJSONObject: arguments)
    let argsJSON = String(data: argsData, encoding: .utf8) ?? "[]"
    let id = locked {
      defer { nextCallID += 1 }
      return nextCallID
    }

    return try await withCheckedThrowingContinuation { continuation in
      locked { continuations[id] = continuation }

      let task = Task { [weak self] in
        guard let timeout = self?.timeout else { return }
        try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
        guard !Task.isCancelled else { return }
        self?.finishCall(id: id, error: MusicSDKRuntimeError.callTimeout)
      }
      locked { timeoutTasks[id] = task }

      guard let function = context.objectForKeyedSubscript("__lx_msdk_call__"),
            !function.isUndefined else {
        finishCall(id: id, error: MusicSDKRuntimeError.scriptMissing)
        return
      }

      context.exception = nil
      function.call(withArguments: [String(id), source, module, method, argsJSON])
      if let exception = context.exception {
        finishCall(
          id: id,
          error: MusicSDKRuntimeError.javascript(exception.toString() ?? "unknown")
        )
      }
    }
  }

  private func handleCrypto(op: String, payloadJSON: String) -> String {
    guard let payload = decodeObject(payloadJSON) else {
      return Self.response(ok: false, value: nil, error: "invalid payload")
    }
    let text = payload["text"] as? String ?? ""

    switch op {
    case "md5Hex":
      return Self.response(ok: true, value: CryptoPrimitives.md5Hex(text), error: nil)
    case "sha1Hex":
      return Self.response(ok: true, value: CryptoPrimitives.sha1Hex(text), error: nil)
    case "aesEncrypt":
      let output = AESCipher.encrypt(
        dataB64: CryptoPrimitives.base64Encode(text),
        keyB64: payload["key"] as? String ?? "",
        ivB64: payload["vi"] as? String ?? "",
        modeString: payload["mode"] as? String ?? ""
      )
      guard !output.isEmpty else {
        return Self.response(ok: false, value: nil, error: "aes encrypt failed")
      }
      return Self.response(ok: true, value: output, error: nil)
    case "aesDecrypt":
      guard let output = AESCipher.decrypt(
        dataB64: text,
        keyB64: payload["key"] as? String ?? "",
        ivB64: payload["vi"] as? String ?? "",
        modeString: payload["mode"] as? String ?? ""
      ) else {
        return Self.response(ok: false, value: nil, error: "aes decrypt failed")
      }
      return Self.response(ok: true, value: output, error: nil)
    case "rsaEncrypt":
      let output = RSACipher.encrypt(
        dataB64: CryptoPrimitives.base64Encode(text),
        publicKeyBase64DER: payload["key"] as? String ?? "",
        padding: payload["padding"] as? String ?? ""
      )
      guard !output.isEmpty else {
        return Self.response(ok: false, value: nil, error: "rsa encrypt failed")
      }
      return Self.response(ok: true, value: output, error: nil)
    default:
      return Self.response(ok: false, value: nil, error: "unsupported crypto op: \(op)")
    }
  }

  private func startHTTP(id: Int, requestJSON: String) {
    guard let payload = decodeObject(requestJSON),
          let url = payload["url"] as? String else {
      deliverHTTP(id: id, payload: ["error": "invalid request"])
      return
    }

    var options: [String: Any] = [
      "method": payload["method"] as? String ?? "get",
    ]
    if let headers = payload["headers"] as? [String: Any] {
      options["headers"] = headers.reduce(into: [String: String]()) {
        $0[$1.key] = String(describing: $1.value)
      }
    }
    if let body = payload["body"] { options["body"] = body }
    if let timeout = payload["timeout"] { options["timeout"] = timeout }

    let cancel = http.request(url: url, options: options) { [weak self] result in
      DispatchQueue.main.async {
        guard let self else { return }
        switch result {
        case .success(let response):
          self.deliverHTTP(id: id, payload: [
            "status": response.statusCode,
            "headers": response.headers,
            "body": response.body,
          ])
        case .failure(let error):
          self.deliverHTTP(id: id, payload: ["error": error.localizedDescription])
        }
      }
    }
    locked { httpCancels[id] = cancel }
  }

  private func cancelHTTP(id: Int) {
    let cancel = locked { httpCancels.removeValue(forKey: id) }
    cancel?()
  }

  private func deliverHTTP(id: Int, payload: [String: Any]) {
    locked { _ = httpCancels.removeValue(forKey: id) }
    let json = (try? JSONSerialization.data(withJSONObject: payload))
      .flatMap { String(data: $0, encoding: .utf8) }
      ?? "{\"error\":\"encode failed\"}"
    context.objectForKeyedSubscript("__lx_msdk_http_done__")?
      .call(withArguments: [id, json])
  }

  private func finishCall(id: Int, json: String) {
    let pair = locked {
      (continuations.removeValue(forKey: id), timeoutTasks.removeValue(forKey: id))
    }
    pair.1?.cancel()
    pair.0?.resume(returning: json)
  }

  private func finishCall(id: Int, error: Error) {
    let pair = locked {
      (continuations.removeValue(forKey: id), timeoutTasks.removeValue(forKey: id))
    }
    pair.1?.cancel()
    pair.0?.resume(throwing: error)
  }

  private func decodeObject(_ json: String) -> [String: Any]? {
    guard let data = json.data(using: .utf8) else { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
  }

  private func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  private static func response(ok: Bool, value: Any?, error: String?) -> String {
    var object: [String: Any] = ["ok": ok]
    if let value { object["value"] = value }
    if let error { object["error"] = error }
    guard let data = try? JSONSerialization.data(withJSONObject: object),
          let json = String(data: data, encoding: .utf8) else {
      return ok ? "{\"ok\":true,\"value\":\"\"}" : "{\"ok\":false,\"error\":\"encode failed\"}"
    }
    return json
  }
}

extension MusicSDKRuntime: MusicSDKCalling {}
