import Foundation
import SafariServices

/// Answers browser.runtime.sendNativeMessage from the extension:
/// {type: "get"} → {engineList: list | null}; {type: "set", engineList} → {ok: true} | {error}.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {

    func beginRequest(with context: NSExtensionContext) {
        let message = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply(to: message)]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    func reply(to message: [String: Any]?) -> [String: Any] {
        switch message?["type"] as? String {
        case "get":
            guard let list = SharedEngines.load(),
                  let json = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(list))
            else { return ["engineList": NSNull()] }
            return ["engineList": json]
        case "set":
            // isValidJSONObject first: data(withJSONObject:) raises an uncatchable exception on anything else.
            guard let raw = message?["engineList"], JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let list = try? EngineList.decode(data)
            else { return ["error": "That isn't a valid wesearch engine list."] }
            do {
                try SharedEngines.save(list)
                return ["ok": true]
            } catch {
                return ["error": "The WeSearch app couldn't save the engine list."]
            }
        default:
            return ["error": "Unknown message."]
        }
    }
}
