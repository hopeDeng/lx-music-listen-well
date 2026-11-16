import Foundation

struct InitInfo: Decodable, Equatable {
  struct Source: Decodable, Equatable {
    let type: String
    let actions: [String]
    let qualitys: [String]
  }

  let sources: [String: Source]
}

enum SourceRuntimeError: LocalizedError, Equatable {
  case preloadMissing
  case scriptLoadFailed(String)
  case initFailed(String)
  case requestTimeout
  case requestFailed(String)
  case invalidResponse
  case sourceUnsupported(String)
  case actionUnsupported(String)
  case qualityUnavailable

  var errorDescription: String? {
    switch self {
    case .preloadMissing:
      return "缺少音源预加载脚本"
    case .scriptLoadFailed(let message):
      return "音源脚本加载失败：\(message)"
    case .initFailed(let message):
      return "音源脚本初始化失败：\(message)"
    case .requestTimeout:
      return "音源请求超时"
    case .requestFailed(let message):
      return "音源请求失败：\(message)"
    case .invalidResponse:
      return "音源返回数据无效"
    case .sourceUnsupported(let source):
      return "当前音源不支持 \(source)"
    case .actionUnsupported(let action):
      return "当前音源不支持 \(action)"
    case .qualityUnavailable:
      return "当前音源无法提供该歌曲的可用音质"
    }
  }
}
