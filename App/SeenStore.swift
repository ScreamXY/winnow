import Foundation
import OSLog

/// Keeps the posts the person scrolled past (`SeenPosts`) and shares them with their other iPhones
/// and iPads through iCloud key-value storage, so the "Seen before" card on one device also counts
/// what was seen on the others. Only post codes and day numbers leave the device, in the person's
/// own iCloud.
///
/// The page script reports new codes (`record`); the app gives the page all codes at the next page
/// load (`window.__winnowBoot.seen`). A change from another device posts `didChange`, and the next
/// page load uses it; the card on a page that is already open never moves.
///
/// iCloud keeps one value per key and the last write wins, so each write first merges what iCloud
/// has (`SeenPosts.merge` gives the same result in any order). Without iCloud (signed out, or UI
/// tests) the codes stay on the device.
@MainActor
final class SeenStore {
    /// One store for all windows. UI tests get an empty store that lives only as long as the app and
    /// never touches iCloud.
    static let shared = SeenStore(persists: Fixture.name == nil)

    /// Posted on the main queue when codes came from the page or from another device.
    static let didChange = Notification.Name("WinnowSeenPostsChanged")

    private(set) var seen = SeenPosts()

    private static let localKey = "seen_posts"
    private static let cloudKey = "seenPosts"
    /// iCloud limits how often an app may write; one write after a burst of scrolling is enough.
    private static let pushDelay = Duration.seconds(10)

    private let defaults: UserDefaults?
    private let cloud: NSUbiquitousKeyValueStore?
    private var cloudObserver: NSObjectProtocol?
    private var pushTask: Task<Void, Never>?
    private let log = Logger(subsystem: "com.screamxy.winnow", category: "seen")

    private init(persists: Bool) {
        defaults = persists ? .standard : nil
        cloud = persists ? .default : nil
        if let data = defaults?.data(forKey: Self.localKey) {
            seen = SeenPosts(json: data).pruned(today: Self.today)
        }
        guard let cloud else {
            #if DEBUG
                seen = Fixture.seenPosts
            #endif
            return
        }
        cloudObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pull()
            }
        }
        cloud.synchronize()
        pull()
    }

    private static var today: Int {
        SeenPosts.day(of: .now)
    }

    /// Codes the page script reported.
    func record(_ posts: SeenPosts) {
        if add(posts) {
            schedulePush()
        }
    }

    /// The app came to the front: ask iCloud for news from the other devices.
    func refresh() {
        cloud?.synchronize()
        pull()
    }

    /// The app goes to the background: write now, not after the delay.
    func flush() {
        guard pushTask != nil else {
            return
        }
        pushTask?.cancel()
        pushTask = nil
        push()
    }

    /// Takes what iCloud has. Writes back when this device has codes that iCloud lacks.
    private func pull() {
        guard let cloud else {
            return
        }
        let remote = cloud.data(forKey: Self.cloudKey).map(SeenPosts.init(json:)) ?? SeenPosts()
        add(remote)
        if seen != remote.pruned(today: Self.today) {
            schedulePush()
        }
    }

    @discardableResult
    private func add(_ posts: SeenPosts) -> Bool {
        guard seen.add(posts, today: Self.today) else {
            return false
        }
        defaults?.set(seen.json(), forKey: Self.localKey)
        NotificationCenter.default.post(name: Self.didChange, object: self)
        return true
    }

    private func schedulePush() {
        guard cloud != nil, pushTask == nil else {
            return
        }
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: Self.pushDelay)
            guard !Task.isCancelled, let self else {
                return
            }
            pushTask = nil
            push()
        }
    }

    private func push() {
        guard let cloud else {
            return
        }
        // Another device may have written since the last pull.
        add(cloud.data(forKey: Self.cloudKey).map(SeenPosts.init(json:)) ?? SeenPosts())
        cloud.set(seen.json(), forKey: Self.cloudKey)
        log.debug("Shared \(self.seen.days.count, privacy: .public) seen posts with iCloud")
    }
}
