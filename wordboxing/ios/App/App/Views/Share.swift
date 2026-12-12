import SwiftUI
import UIKit

/// iOS's own share sheet, with the result's text.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    /// The game's page. Facebook throws away any text an app hands it, so the "Try it:" line never reaches the post
    /// and nothing in it can be tapped. So Facebook, and only Facebook, gets this link alone: it makes a card from the
    /// page's preview picture that opens the game. Every other app gets the text and the picture as before, and the
    /// text already ends with the same link, so it is never given twice.
    var link: URL? = nil
    func makeUIViewController(context: Context) -> UIActivityViewController {
        guard let link else { return UIActivityViewController(activityItems: items, applicationActivities: nil) }
        let vc = UIActivityViewController(activityItems: items.map(NotForFacebook.init) + [OnlyForFacebook(link)], applicationActivities: nil)
        vc.excludedActivityTypes = [.addToReadingList]  // it would be offered for the link, and get nothing
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Facebook's own share extension and the system's older Facebook entry both have "facebook" in their name.
private func isFacebook(_ type: UIActivity.ActivityType?) -> Bool {
    type?.rawValue.localizedCaseInsensitiveContains("facebook") ?? false
}

/// The text or the picture, for every app but Facebook.
private final class NotForFacebook: NSObject, UIActivityItemSource {
    let item: Any
    init(_ item: Any) { self.item = item }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { item }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        isFacebook(type) ? nil : item
    }
}

/// The game's link, for Facebook only.
private final class OnlyForFacebook: NSObject, UIActivityItemSource {
    let url: URL
    init(_ url: URL) { self.url = url }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { url }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        isFacebook(type) ? url : nil
    }
}
