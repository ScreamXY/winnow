import Foundation

/// Where the Home tab goes. Instagram's Home tab links to the "For you" feed; a fresh load of the
/// Following feed would start at the top again. When the feed is already in the web view's history,
/// going back to it keeps the page and the place in it, like the Home tab in Instagram's app.
///
/// A feed from before a login or logout belongs to the other login: going back to it showed the
/// logged-out start page again right after the login. So the search stops at login pages.
enum FeedHistory {
    /// - Parameters:
    ///   - backList: The addresses before the current page, oldest first (`WKBackForwardList.backList`).
    ///   - current: The address of the current page.
    ///   - newestLogin: The index in `backList` of the newest entry that was a login page, also when
    ///     Instagram changed its address later (`history.replaceState`). `backList.count` means the
    ///     current entry. Nil when there is none.
    ///   - settings: The feed the app shows depends on `forceFollowing`.
    /// - Returns: The index in `backList` of the newest entry that shows the feed, or nil when the feed
    ///   must load again.
    static func feedEntry(
        in backList: [URL], current: URL?, newestLogin: Int? = nil, settings: FilterSettings
    ) -> Int? {
        if StoriesPolicy.isSessionPage(current) || newestLogin.map({ $0 >= backList.count }) == true {
            return nil
        }
        for index in backList.indices.reversed() {
            let url = backList[index]
            if StoriesPolicy.isSessionPage(url) || index == newestLogin {
                return nil
            }
            // A plain "/" entry is the "For you" feed, which the app redirects and never shows.
            if StoriesPolicy.isFeed(url) && RoutePolicy.decideInstagramPage(url, settings: settings) == .allow {
                return index
            }
        }
        return nil
    }
}
