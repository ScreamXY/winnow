import Foundation
import WebKit

/// The hand-written test pages that UI tests load with `-WinnowFixture <name>`. Debug builds only.
enum Fixture {
    /// The page named by the launch argument, or nil outside UI tests.
    static var name: String? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "WinnowFixture")
        #else
            nil
        #endif
    }

    /// The website data (login, cookies, page storage) of all web views. UI tests get an empty store
    /// that lives only as long as the app, so every test starts fresh and never touches the real login.
    @MainActor static let websiteDataStore: WKWebsiteDataStore = name == nil ? .default() : .nonPersistent()

    #if DEBUG
        /// The contents of `fixture-<file>.html` while UI tests run, or nil.
        static func html(_ file: String) -> String? {
            guard name != nil, let url = Bundle.main.url(forResource: "fixture-\(file)", withExtension: "html") else {
                return nil
            }
            return try? String(contentsOf: url, encoding: .utf8)
        }

        /// Post codes seen today, as if another device had shared them: the app gives them to the page
        /// script like any other seen posts (`SeenStore`). UI tests pass them with `-WinnowSeenPosts a,b`.
        static var seenPosts: SeenPosts {
            guard name != nil, let list = UserDefaults.standard.string(forKey: "WinnowSeenPosts") else {
                return SeenPosts()
            }
            let today = SeenPosts.day(of: .now)
            return SeenPosts(Dictionary(list.split(separator: ",").map { (String($0), today) }) { first, _ in first })
        }
    #endif
}
