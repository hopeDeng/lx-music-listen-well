import Foundation

struct ScriptMeta: Codable, Equatable {
  let id: String
  let name: String
  let description: String
  let version: String
  let author: String
  let homepage: String
  let fileName: String
}
