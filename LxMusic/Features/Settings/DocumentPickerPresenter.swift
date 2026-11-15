import OSLog
import UIKit
import UniformTypeIdentifiers

private let logger = Logger(subsystem: "com.hopedeng.lxmusic", category: "import")

@MainActor
final class DocumentPickerPresenter: NSObject, UIDocumentPickerDelegate {
  static let shared = DocumentPickerPresenter()

  private var onPick: ((URL) -> Void)?
  private var picker: UIDocumentPickerViewController?

  func present(onPick: @escaping (URL) -> Void) {
    guard let top = Self.topViewController() else {
      logger.error("no top view controller to present picker")
      return
    }
    let types = [
      UTType(filenameExtension: "js"),
      .plainText,
      .sourceCode,
    ].compactMap { $0 }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
    picker.allowsMultipleSelection = false
    picker.delegate = self
    picker.directoryURL = FileManager.default.urls(
      for: .documentDirectory,
      in: .userDomainMask
    ).first
    self.onPick = onPick
    self.picker = picker
    logger.info("presenting document picker")
    top.present(picker, animated: true)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    logger.info("picked \(urls.count, privacy: .public) document(s)")
    let handler = onPick
    onPick = nil
    picker = nil
    if let url = urls.first { handler?(url) }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    logger.info("document picker cancelled")
    onPick = nil
    picker = nil
  }

  private static func topViewController(from base: UIViewController? = nil) -> UIViewController? {
    let root = base ?? UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow }?
      .rootViewController
    guard let root else { return nil }
    if let presented = root.presentedViewController, !presented.isBeingDismissed {
      return topViewController(from: presented)
    }
    if let navigation = root as? UINavigationController,
       let visible = navigation.visibleViewController {
      return topViewController(from: visible)
    }
    if let tab = root as? UITabBarController, let selected = tab.selectedViewController {
      return topViewController(from: selected)
    }
    return root
  }
}
