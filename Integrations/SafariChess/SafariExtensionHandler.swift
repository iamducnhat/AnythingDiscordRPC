import Foundation
import SafariServices

final class SafariExtensionHandler: SFSafariExtensionHandler {
    override func messageReceived(
        withName messageName: String,
        from page: SFSafariPage,
        userInfo: [String: Any]? = nil
    ) {
        guard messageName == "board",
              userInfo?["visible"] as? Bool == true else {
            return
        }

        let position = Self.position(from: userInfo)
        page.getPropertiesWithCompletionHandler { properties in
            guard let properties,
                  properties.isActive,
                  !properties.usesPrivateBrowsing,
                  let url = properties.url,
                  SafariBoardSnapshot.pageIdentity(for: url) != nil else {
                return
            }

            try? SafariBoardSnapshot.write(position: position, for: url)
        }
    }

    private static func position(from userInfo: [String: Any]?) -> String? {
        guard let rawPosition = userInfo?["position"] as? String else {
            return nil
        }

        let placement = rawPosition.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        guard SafariBoardSnapshot.isPiecePlacement(placement) else {
            return nil
        }
        return placement
    }
}
