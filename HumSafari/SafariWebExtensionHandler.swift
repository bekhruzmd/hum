import Foundation
import SafariServices

/// Receives the playing video's state from the extension, hands it to Hum through a small file
/// in Hum's Application Support folder, and replies with any command Hum left there.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey]
        var reply: [String: Any] = [:]
        if let state = message as? [String: Any] {
            reply = BrowserVideoBridge.receive(state)
        }
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}
