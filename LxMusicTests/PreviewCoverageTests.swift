import XCTest

final class PreviewCoverageTests: XCTestCase {
  func testPreviewSupportProvidesSampleFactories() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
    let source = try String(
      contentsOf: root.appendingPathComponent("LxMusic/App/PreviewSupport.swift"),
      encoding: .utf8
    )
    XCTAssertTrue(source.contains("func previewOnlineList"))
    XCTAssertTrue(source.contains("PreviewFakeCommentService"))
    XCTAssertTrue(source.contains("PreviewFakeBoardService"))
    XCTAssertTrue(source.contains("PreviewFakeArtistService"))
  }

  func testEveryViewFileHasMatchingPreviewCount() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("LxMusic")
    let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
      .compactMap { $0 as? URL }
      .filter { $0.pathExtension == "swift" } ?? []
    var failures: [String] = []
    for file in files {
      let source = try String(contentsOf: file, encoding: .utf8)
      let viewCount = source.components(separatedBy: "\n").filter { line in
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let isStruct = trimmed.hasPrefix("struct ")
          || trimmed.hasPrefix("private struct ")
          || trimmed.hasPrefix("fileprivate struct ")
        return isStruct
          && (trimmed.contains(": View {") || trimmed.contains(": ViewModifier {"))
      }.count
      guard viewCount > 0 else { continue }
      let previewCount = source.components(separatedBy: "#Preview").count - 1
      if previewCount < viewCount {
        failures.append("\(file.lastPathComponent): \(previewCount)/\(viewCount)")
      }
    }
    XCTAssertTrue(failures.isEmpty, "预览覆盖不足:\n\(failures.joined(separator: "\n"))")
  }
}
