import Foundation
import JavaScriptCore

final class SourceRuntime {
  private let queue = DispatchQueue(label: "com.hopedeng.lxmusic.source-runtime")
  private let http: HTTPRequesting
  private let requestTimeout: TimeInterval
  private let initTimeout: TimeInterval
  private var context: JSContext?
  private var key = UUID().uuidString
  private enum PendingRequest {
    case musicURL(CheckedContinuation<URL, Error>)
    case lyric(CheckedContinuation<LyricPayload, Error>)
    case pic(CheckedContinuation<URL, Error>)
  }

  private var initContinuation: CheckedContinuation<InitInfo, Error>?
  private var pending: [String: PendingRequest] = [:]
  private var timeoutWorkItems: [String: DispatchWorkItem] = [:]
  private var httpCancels: [String: [String: () -> Void]] = [:]
  private let httpCancelLock = NSLock()
  private var isReady = false

  deinit {
    httpCancelLock.lock()
    let cancels = httpCancels.values.flatMap { Array($0.values) }
    httpCancels.removeAll()
    httpCancelLock.unlock()
    cancels.forEach { $0() }
  }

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
    let request = makeRequest(
      source: source,
      action: "musicUrl",
      info: ["type": quality, "musicInfo": musicInfo.legacyObject]
    )
    return try await withCheckedThrowingContinuation { continuation in
      dispatch(requestKey: request.key, json: request.json, pending: .musicURL(continuation))
    }
  }

  func lyric(source: String, musicInfo: MusicInfo) async throws -> LyricPayload {
    let request = makeRequest(
      source: source,
      action: "lyric",
      info: ["type": "music", "musicInfo": musicInfo.legacyObject]
    )
    return try await withCheckedThrowingContinuation { continuation in
      dispatch(requestKey: request.key, json: request.json, pending: .lyric(continuation))
    }
  }

  /// pic action（对照 Android userApi/index.ts:143-170）：超时同 musicUrl（requestTimeout 20s）。
  func picURL(source: String, musicInfo: MusicInfo) async throws -> URL {
    let request = makeRequest(
      source: source,
      action: "pic",
      info: ["musicInfo": musicInfo.legacyObject]
    )
    return try await withCheckedThrowingContinuation { continuation in
      dispatch(requestKey: request.key, json: request.json, pending: .pic(continuation))
    }
  }

  /// pic 双保险校验（preload:260-267 已校验一遍）：string ≤2048 且 /^https?:/。
  static func validatedPicURL(_ string: String) -> URL? {
    guard string.count <= 2048,
          string.hasPrefix("http:") || string.hasPrefix("https:"),
          let url = URL(string: string) else {
      return nil
    }
    return url
  }

  private func makeRequest(
    source: String,
    action: String,
    info: [String: Any]
  ) -> (key: String, json: String) {
    let requestKey = "request__\(UUID().uuidString)"
    let payload: [String: Any] = [
      "requestKey": requestKey,
      "data": [
        "source": source,
        "action": action,
        "info": info,
      ],
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: payload),
          let json = String(data: data, encoding: .utf8) else {
      return (requestKey, "")
    }
    return (requestKey, json)
  }

  private func dispatch(requestKey: String, json: String, pending: PendingRequest) {
    guard !json.isEmpty else {
      resume(pending, with: .failure(SourceRuntimeError.invalidResponse))
      return
    }
    queue.async {
      guard self.isReady else {
        self.resume(pending, with: .failure(SourceRuntimeError.initFailed("script not ready")))
        return
      }
      self.pending[requestKey] = pending
      let work = DispatchWorkItem { [weak self] in
        self?.failRequest(requestKey, SourceRuntimeError.requestTimeout)
      }
      self.timeoutWorkItems[requestKey] = work
      self.queue.asyncAfter(deadline: .now() + self.requestTimeout, execute: work)
      self.callJS(action: "request", data: json)
    }
  }

  private func resume(_ pending: PendingRequest, with result: Result<Any, Error>) {
    switch (pending, result) {
    case (.musicURL(let continuation), .success(let value as URL)):
      continuation.resume(returning: value)
    case (.lyric(let continuation), .success(let value as LyricPayload)):
      continuation.resume(returning: value)
    case (.pic(let continuation), .success(let value as URL)):
      continuation.resume(returning: value)
    case (.musicURL(let continuation), .failure(let error)):
      continuation.resume(throwing: error)
    case (.lyric(let continuation), .failure(let error)):
      continuation.resume(throwing: error)
    case (.pic(let continuation), .failure(let error)):
      continuation.resume(throwing: error)
    default:
      switch pending {
      case .musicURL(let continuation):
        continuation.resume(throwing: SourceRuntimeError.invalidResponse)
      case .lyric(let continuation):
        continuation.resume(throwing: SourceRuntimeError.invalidResponse)
      case .pic(let continuation):
        continuation.resume(throwing: SourceRuntimeError.invalidResponse)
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

    Self.installUtilsBridges(in: context)
  }

  /// 纯 utils 原生桥（无实例依赖），生产与测试共用。
  static func installUtilsBridges(in context: JSContext) {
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

    let zlibInflate: @convention(block) (String) -> String = { base64 in
      guard let data = CryptoPrimitives.base64Decode(base64),
            let output = try? ZlibBridge.inflate(data) else { return "" }
      return output.base64EncodedString()
    }
    context.setObject(zlibInflate, forKeyedSubscript: "__lx_native_call__utils_zlib_inflate" as NSString)

    let zlibDeflate: @convention(block) (String) -> String = { base64 in
      guard let data = CryptoPrimitives.base64Decode(base64),
            let output = try? ZlibBridge.deflate(data) else { return "" }
      return output.base64EncodedString()
    }
    context.setObject(zlibDeflate, forKeyedSubscript: "__lx_native_call__utils_zlib_deflate" as NSString)
  }

  /// 测试入口：加载 preload + 注入全部原生桥，暴露 globalThis.utils = lx.utils。
  static func makeUtilsTestContext() -> JSContext {
    let context = JSContext()!
    installUtilsBridges(in: context)
    let noopCall: @convention(block) (String, String, String) -> Void = { _, _, _ in }
    context.setObject(noopCall, forKeyedSubscript: "__lx_native_call__" as NSString)
    let noopTimeout: @convention(block) (Double, Double) -> Void = { _, _ in }
    context.setObject(noopTimeout, forKeyedSubscript: "__lx_native_call__set_timeout" as NSString)
    context.evaluateScript(
      "globalThis.console = { log: function(){}, warn: function(){}, error: function(){}, info: function(){}, debug: function(){} };"
    )
    if let url = Bundle.main.url(forResource: "user-api-preload", withExtension: "js"),
       let preload = try? String(contentsOf: url, encoding: .utf8) {
      context.evaluateScript(preload)
      context.objectForKeyedSubscript("lx_setup")?.call(withArguments: [
        "utils-test-key", "utils-test", "Utils Test", "", "0.0.0", "", "", "",
      ])
      context.evaluateScript("var utils = lx.utils")
    }
    return context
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
    let parentRequestKey = object["parentRequestKey"] as? String ?? requestKey
    let cancel = http.request(url: url, options: options) { [weak self] result in
      guard let self = self else { return }
      self.httpCancelLock.lock()
      self.httpCancels[parentRequestKey]?.removeValue(forKey: requestKey)
      self.httpCancelLock.unlock()
      self.queue.async {
        self.sendHTTPResult(result, requestKey: requestKey)
      }
    }
    httpCancelLock.lock()
    httpCancels[parentRequestKey, default: [:]][requestKey] = cancel
    httpCancelLock.unlock()
  }

  private func cancelHTTP(_ requestKey: String) {
    httpCancelLock.lock()
    let cancels = httpCancels.removeValue(forKey: requestKey)?.map { $0.value } ?? []
    httpCancelLock.unlock()
    cancels.forEach { $0() }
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
      failRequest(
        requestKey,
        SourceRuntimeError.requestFailed(object["errorMessage"] as? String ?? "unknown")
      )
      return
    }
    guard let result = object["result"] as? [String: Any],
          let pendingRequest = pending[requestKey] else {
      failRequest(requestKey, SourceRuntimeError.invalidResponse)
      return
    }

    switch pendingRequest {
    case .musicURL:
      guard let payload = result["data"] as? [String: Any],
            let urlString = payload["url"] as? String,
            let url = URL(string: urlString) else {
        failRequest(requestKey, SourceRuntimeError.invalidResponse)
        return
      }
      finishRequest(requestKey, pendingRequest, .success(url))
    case .lyric:
      guard let payload = result["data"] as? [String: Any],
            let lyric = payload["lyric"] as? String else {
        failRequest(requestKey, SourceRuntimeError.invalidResponse)
        return
      }
      let roma = payload["rlyric"] as? String ?? payload["romalrc"] as? String
      let payloadValue = LyricPayload(
        lyric: lyric,
        translation: payload["tlyric"] as? String,
        roma: roma?.isEmpty == false ? roma : nil
      )
      finishRequest(requestKey, pendingRequest, .success(payloadValue))
    case .pic:
      // preload pic 响应 result.data 为字符串（preload:260-267），Swift 侧再校验一遍。
      guard let urlString = result["data"] as? String,
            let url = Self.validatedPicURL(urlString) else {
        failRequest(requestKey, SourceRuntimeError.invalidResponse)
        return
      }
      finishRequest(requestKey, pendingRequest, .success(url))
    }
  }

  private func finishRequest(
    _ requestKey: String,
    _ pendingRequest: PendingRequest,
    _ result: Result<Any, Error>
  ) {
    pending.removeValue(forKey: requestKey)
    timeoutWorkItems.removeValue(forKey: requestKey)?.cancel()
    cancelHTTP(requestKey)
    resume(pendingRequest, with: result)
  }

  private func failRequest(_ requestKey: String, _ error: Error) {
    guard let pendingRequest = pending.removeValue(forKey: requestKey) else { return }
    timeoutWorkItems.removeValue(forKey: requestKey)?.cancel()
    cancelHTTP(requestKey)
    resume(pendingRequest, with: .failure(error))
  }
}
