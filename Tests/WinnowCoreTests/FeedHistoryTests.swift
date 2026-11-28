import Foundation
import Testing

@testable import WinnowCore

@Suite struct FeedHistoryTests {
    private func urls(_ paths: [String]) -> [URL] {
        paths.map { URL(string: "https://www.instagram.com\($0)")! }
    }

    private let page = URL(string: "https://www.instagram.com/friend/")

    private func entry(
        _ back: [URL], current: URL? = nil, newestLogin: Int? = nil, settings: FilterSettings = .init()
    ) -> Int? {
        FeedHistory.feedEntry(in: back, current: current ?? page, newestLogin: newestLogin, settings: settings)
    }

    @Test func goesBackToTheNewestFollowingFeed() {
        let back = urls(["/?variant=following", "/friend/", "/?variant=following", "/friend/p/abc/", "/other/"])
        #expect(entry(back) == 2)
    }

    @Test func favoritesCountsAsTheFeed() {
        #expect(entry(urls(["/?variant=favorites", "/friend/"])) == 0)
    }

    @Test func skipsTheForYouFeed() {
        // "/" is the "For you" feed. The app redirects it, so going back there would load the feed again.
        #expect(entry(urls(["/", "/friend/"])) == nil)
        #expect(entry(urls(["/?variant=home"])) == nil)
    }

    @Test func withoutForceFollowingAnyFeedCounts() {
        var settings = FilterSettings()
        settings.forceFollowing = false
        #expect(entry(urls(["/", "/friend/"]), settings: settings) == 0)
    }

    @Test func loadsTheFeedWhenItIsNotInTheHistory() {
        #expect(entry([]) == nil)
        #expect(entry(urls(["/friend/", "/stories/friend/1/", "/explore/"])) == nil)
        #expect(entry([URL(string: "https://www.facebook.com/?variant=following")!]) == nil)
    }

    @Test func neverGoesBackToAFeedFromBeforeALogin() {
        // The logged-out start page is "/?variant=following" too. After the login, Instagram opens "/".
        let loginPage = URL(string: "https://www.instagram.com/accounts/login/")
        #expect(entry(urls(["/?variant=following"]), current: loginPage) == nil)
        #expect(entry(urls(["/?variant=following", "/accounts/onetap/"])) == nil)
        #expect(entry(urls(["/?variant=following", "/challenge/abc/", "/friend/"])) == nil)
        #expect(entry(urls(["/?variant=following", "/accounts/logout/", "/?variant=following"])) == 2)
    }

    @Test func neverGoesBackPastALoginEntryThatGotAnotherAddress() {
        // Instagram replaced the login page's address with "/" (history.replaceState).
        let back = urls(["/?variant=following", "/", "/friend/"])
        #expect(entry(back, newestLogin: 1) == nil)
        #expect(entry(urls(["/?variant=following"]), newestLogin: 1) == nil, "The current entry was the login")
        #expect(entry(urls(["/?variant=following", "/", "/?variant=following"]), newestLogin: 1) == 2)
    }

    @Test func settingsAndActivityPagesKeepTheFeed() {
        // Under /accounts/, but no login: the Home tab still goes back to the feed and its place.
        let back = urls(["/?variant=following", "/accounts/edit/"])
        #expect(entry(back, current: URL(string: "https://www.instagram.com/accounts/activity/")) == 0)
        let change = URL(string: "https://www.instagram.com/accounts/password/change/")
        #expect(entry(urls(["/?variant=following"]), current: change) == 0)
        #expect(entry(urls(["/?variant=following", "/accounts/password/reset/"])) == nil)
    }

    @Test func theFeedFollowsTheSetting() {
        var settings = FilterSettings()
        #expect(RoutePolicy.feed(for: settings) == RoutePolicy.followingFeed)
        settings.forceFollowing = false
        #expect(RoutePolicy.feed(for: settings) == RoutePolicy.home)
    }
}
