import Foundation
import SafariServices

/// Answers browser.runtime.sendNativeMessage from the Safari extension (protocol in SharedEngines.reply).
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {

    func beginRequest(with context: NSExtensionContext) {
        let message = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply(to: message)]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    func reply(to message: [String: Any]?) -> [String: Any] { SharedEngines.reply(to: message) }
}
