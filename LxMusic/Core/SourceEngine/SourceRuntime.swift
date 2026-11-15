import Foundation
import JavaScriptCore

final class SourceRuntime {
  private let queue = DispatchQueue(label: "com.hopedeng.lxmusic.source-runtime")
  private let http: HTTPRequesting
  private let requestTimeout: TimeInterval
  private let initTimeout: TimeInterval
  private var context: JSContext?
  private var key = UUID().uuidString
  private var initContinuation: CheckedContinuation<InitInfo, Error>?
  private var pending: [String: CheckedContinuation<URL, Error>] = [:]
  private var timeoutWorkItems: [String: DispatchWorkItem] = [:]
  private var isReady = false

  init(
    http: HTTPRequesting = HTTPClient(),
    requestTimeout: TimeInterval = 20,
    initTimeout: TimeInterval = 10
  ) {
    self.http = http
    self.requestTimeout = requestTimeout
    self.initTimeout = initTimeout
  }

  func load(script: String, meta: ScriptMeta, preload: String) async throws -> InitInfo {
    try await withCheckedThrowingContinuation { continuation in
      queue.async {
        do {
          try self.prepare(preload: preload)
        } catch {
          continuation.resume(throwing: error)
          return
        }
        self.initContinuation = continuation
        self.context?.objectForKeyedSubscript("lx_setup")?.call(withArguments: [
          self.key,
          meta.id,
          meta.name,
          meta.description,
          meta.version,
          meta.author,
          meta.homepage,
          script,
        ])
        self.context?.evaluateScript(script)
        if let exception = self.context?.exception {
          self.context?.exception = nil
          self.finishInit(.failure(SourceRuntimeError.scriptLoadFailed(exception.toString() ?? "unknown")))
          return
        }
        self.queue.asyncAfter(deadline: .now() + self.initTimeout) {
          self.finishInit(.failure(SourceRuntimeError.initFailed("timeout")))
        }
      }
    }
  }

  func musicURL(source: String, musicInfo: MusicInfo, quality: String) async throws -> URL {
    let requestKey = "request__\(UUID().uuidString)"
    let payload: [String: Any] = [
      "requestKey": requestKey,
      "data": [
        "source": source,
        "action": "musicUrl",
        "info": [
          "type": quality,
          "musicInfo": musicInfo.legacyObject,
        ],
      ],
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: payload),
          let json = String(data: data, encoding: .utf8) else {
      throw SourceRuntimeError.invalidResponse
    }

    return try await withCheckedThrowingContinuation { continuation in
      queue.async {
        guard self.isReady else {
          continuation.resume(throwing: SourceRuntimeError.initFailed("script not ready"))
          return
        }
        self.pending[requestKey] = continuation
        let work = DispatchWorkItem { [weak self] in
          self?.finishRequest(requestKey, .failure(SourceRuntimeError.requestTimeout))
        }
        self.timeoutWorkItems[requestKey] = work
        self.queue.asyncAfter(deadline: .now() + self.requestTimeout, execute: work)
        self.callJS(action: "request", data: json)
      }
    }
  }

  private func prepare(preload: String) throws {
    guard !preload.isEmpty, let context = JSContext() else {
      throw SourceRuntimeError.preloadMissing
    }
    self.context = context
    self.key = UUID().uuidString
    self.isReady = false
    installNativeFunctions(in: context)
    context.evaluateScript(
      "globalThis.console = { log: function(){}, warn: function(){}, error: function(){}, info: function(){}, debug: function(){} };"
    )
    context.evaluateScript(preload)
    if let exception = context.exception {
      context.exception = nil
      throw SourceRuntimeError.preloadMissing
    }
  }

  private func installNativeFunctions(in context: JSContext) {
    let nativeCall: @convention(block) (String, String, String) -> Void = { [weak self] key, action, data in
      guard let self = self, key == self.key else { return }
      self.handleNative(action: action, data: data)
    }
    context.setObject(nativeCall, forKeyedSubscript: "__lx_native_call__" as NSString)

    let setTimeout: @convention(block) (Double, Double) -> Void = { [weak self] id, timeout in
      guard let self = self else { return }
      self.queue.asyncAfter(deadline: .now() + timeout / 1000) {
        self.callJS(action: "__set_timeout__", data: nil, argument: id)
      }
    }
    context.setObject(setTimeout, forKeyedSubscript: "__lx_native_call__set_timeout" as NSString)

    let str2b64: @convention(block) (String) -> String = { CryptoPrimitives.base64Encode($0) }
    context.setObject(str2b64, forKeyedSubscript: "__lx_native_call__utils_str2b64" as NSString)

    let b642buf: @convention(block) (String) -> String = { CryptoPrimitives.signedByteArrayJSON(base64: $0) }
    context.setObject(b642buf, forKeyedSubscript: "__lx_native_call__utils_b642buf" as NSString)

    let str2md5: @convention(block) (String) -> String = { CryptoPrimitives.md5Hex(urlEncoded: $0) }
    context.setObject(str2md5, forKeyedSubscript: "__lx_native_call__utils_str2md5" as NSString)

    let aes: @convention(block) (String, String, String, String) -> String = { data, key, iv, mode in
      AESCipher.encrypt(dataB64: data, keyB64: key, ivB64: iv, modeString: mode)
    }
    context.setObject(aes, forKeyedSubscript: "__lx_native_call__utils_aes_encrypt" as NSString)

    let rsa: @convention(block) (String, String, String) -> String = { data, key, padding in
      RSACipher.encrypt(dataB64: data, publicKeyBase64DER: key, padding: padding)
    }
    context.setObject(rsa, forKeyedSubscript: "__lx_native_call__utils_rsa_encrypt" as NSString)
  }

  private func callJS(action: String, data: String?, argument: Double? = nil) {
    guard let context = context,
          let function = context.objectForKeyedSubscript("__lx_native__") else { return }
    var arguments: [Any] = [key, action]
    if let data = data {
      arguments.append(data)
    } else if let argument = argument {
      arguments.append(argument)
    }
    function.call(withArguments: arguments)
  }

  private func handleNative(action: String, data: String) {
    switch action {
    case "init":
      handleInit(data: data)
    case "request":
      handleRequest(data: data)
    case "response":
      handleResponse(data: data)
    default:
      break
    }
  }

  private func handleInit(data: String) {
    guard let continuation = initContinuation else { return }
    initContinuation = nil
    do {
      let object = try JSONSerialization.jsonObject(with: Data(data.utf8))
      guard let dictionary = object as? [String: Any] else {
        continuation.resume(throwing: SourceRuntimeError.initFailed("invalid init payload"))
        return
      }
      let status = dictionary["status"] as? Bool ?? false
      guard status, let info = dictionary["info"] else {
        continuation.resume(throwing: SourceRuntimeError.initFailed(dictionary["errorMessage"] as? String ?? "unknown"))
        return
      }
      let infoData = try JSONSerialization.data(withJSONObject: info)
      let initInfo = try JSONDecoder().decode(InitInfo.self, from: infoData)
      isReady = true
      continuation.resume(returning: initInfo)
    } catch {
      continuation.resume(throwing: SourceRuntimeError.initFailed(error.localizedDescription))
    }
  }

  private func finishInit(_ result: Result<InitInfo, Error>) {
    guard let continuation = initContinuation else { return }
    initContinuation = nil
    continuation.resume(with: result)
  }

  private func handleRequest(data: String) {
    guard let object = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any],
          let requestKey = object["requestKey"] as? String,
          let url = object["url"] as? String else { return }
    let options = object["options"] as? [String: Any] ?? [:]
    http.request(url: url, options: options) { [weak self] result in
      guard let self = self else { return }
      self.queue.async {
        self.sendHTTPResult(result, requestKey: requestKey)
      }
    }
  }

  private func sendHTTPResult(_ result: Result<HTTPResponse, Error>, requestKey: String) {
    let payload: [String: Any]
    switch result {
    case .success(let response):
      var body: Any = response.body
      if !response.isBinary,
         let data = response.body.data(using: .utf8),
         let parsed = try? JSONSerialization.jsonObject(with: data) {
        body = parsed
      }
      payload = [
        "requestKey": requestKey,
        "error": NSNull(),
        "response": [
          "statusCode": response.statusCode,
          "statusMessage": response.statusMessage,
          "headers": response.headers,
          "body": body,
        ],
      ]
    case .failure(let error):
      payload = [
        "requestKey": requestKey,
        "error": error.localizedDescription,
        "response": NSNull(),
      ]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: payload),
          let json = String(data: data, encoding: .utf8) else { return }
    callJS(action: "response", data: json)
  }

  private func handleResponse(data: String) {
    guard let object = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any],
          let requestKey = object["requestKey"] as? String else { return }
    let status = object["status"] as? Bool ?? false
    guard status else {
      finishRequest(requestKey, .failure(SourceRuntimeError.requestFailed(object["errorMessage"] as? String ?? "unknown")))
      return
    }
    guard let result = object["result"] as? [String: Any],
          let payload = result["data"] as? [String: Any],
          let urlString = payload["url"] as? String,
          let url = URL(string: urlString) else {
      finishRequest(requestKey, .failure(SourceRuntimeError.invalidResponse))
      return
    }
    finishRequest(requestKey, .success(url))
  }

  private func finishRequest(_ requestKey: String, _ result: Result<URL, Error>) {
    guard let continuation = pending.removeValue(forKey: requestKey) else { return }
    timeoutWorkItems.removeValue(forKey: requestKey)?.cancel()
    continuation.resume(with: result)
  }
}
