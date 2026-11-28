import UIKit
import WebKit

// Debug builds only: the native state that `DebugProbe` adds to each answer.

#if DEBUG
    // MARK: - Debug probe state

    extension BrowserController {
        func recordFlick(_ scrollView: UIScrollView, velocity: CGPoint, proposed: CGFloat) {
            flickLog.append([
                "offsetY": scrollView.contentOffset.y,
                "proposedY": proposed,
                "velocityY": velocity.y,
                "route": layout?.route ?? "none",
                "posts": layout?.posts.count ?? -1,
            ])
            flickLog = Array(flickLog.suffix(10))
        }

        func debugState() -> [String: Any] {
            let scrollView = webView.scrollView
            let insets = scrollView.adjustedContentInset
            return [
                // Kinds of pages only, no addresses: profile addresses hold people's names.
                "page": webView.url.map(pageKind) ?? "none",
                "contentOffsetY": scrollView.contentOffset.y,
                "contentHeight": scrollView.contentSize.height,
                "boundsHeight": scrollView.bounds.height,
                "insetTop": insets.top,
                "insetBottom": insets.bottom,
                "zoom": scrollView.zoomScale,
                "flickMode": settings.flickMode,
                "layoutRoute": layout?.route ?? "none",
                "layoutPosts": layout?.posts.prefix(6).map { [$0.top, $0.height] } ?? [],
                "layoutTopInset": layout?.topInset ?? -1,
                "layoutBottomInset": layout?.bottomInset ?? -1,
                "flickLog": flickLog,
                "processTerminations": processTerminations,
                "stripProcessTerminations": stories.processTerminations,
                "storyOpen": stories.isShowingStory,
                "backList": webView.backForwardList.backList.map { pageKind($0.url) },
            ]
        }

        private func pageKind(_ url: URL) -> String {
            if StoriesPolicy.isFeed(url) {
                // "feed" is the "For you" feed, which the app redirects.
                return RoutePolicy.decideInstagramPage(url, settings: settings) == .allow ? "following" : "feed"
            }
            if StoriesPolicy.isStory(url) {
                return "story"
            }
            return StoriesPolicy.mayKeep(on: url) ? "page" : "account"
        }
    }
#endif
