import Foundation
import Testing

@testable import WinnowCore

@Suite struct SeenPostsTests {
    @Test func mergeKeepsEveryCodeAndTheLaterDay() {
        var phone = SeenPosts(["a": 10, "b": 12])
        let pad = SeenPosts(["b": 11, "c": 13])
        let changed = phone.merge(pad)
        #expect(changed)
        #expect(phone.days == ["a": 10, "b": 12, "c": 13])
        let changedAgain = phone.merge(pad)
        #expect(!changedAgain, "Nothing new the second time")
    }

    @Test func mergeGivesTheSameResultInAnyOrder() {
        let first = SeenPosts(["a": 1, "b": 5])
        let second = SeenPosts(["b": 3, "c": 4])
        var one = first
        one.merge(second)
        var other = second
        other.merge(first)
        #expect(one == other)
    }

    @Test func prunedForgetsOldCodes() {
        let today = 20_000
        let seen = SeenPosts(["old": today - SeenPosts.keepDays - 1, "edge": today - SeenPosts.keepDays, "new": today])
        #expect(seen.pruned(today: today).days.keys.sorted() == ["edge", "new"])
    }

    @Test func prunedKeepsTheNewestWhenThereAreTooMany() {
        let today = 20_000
        var days = [String: Int]()
        for index in 0..<(SeenPosts.maxCount + 5) {
            days["code\(index)"] = today - (index < 5 ? 1 : 0)
        }
        let kept = SeenPosts(days).pruned(today: today)
        #expect(kept.days.count == SeenPosts.maxCount)
        #expect(kept.days.values.allSatisfy { $0 == today })
    }

    @Test func addIsNoChangeWhenPruningDropsTheNewCodes() {
        let today = 20_000
        var days = [String: Int]()
        for index in 0..<SeenPosts.maxCount {
            days["code\(index)"] = today
        }
        var seen = SeenPosts(days)
        // The page sends older codes it still has; pruning drops them again.
        let olderChanged = seen.add(SeenPosts(["older1": today - 1, "older2": today - 2]), today: today)
        #expect(!olderChanged)
        // A tie at the cutoff day: the larger code loses, as in the page script.
        let tieChanged = seen.add(SeenPosts(["zzz": today]), today: today)
        #expect(!tieChanged)
        #expect(seen.days.count == SeenPosts.maxCount)
        // A newer code is a change.
        let newerChanged = seen.add(SeenPosts(["a": today]), today: today)
        #expect(newerChanged)
        #expect(seen.days["a"] == today)
        #expect(seen.days.count == SeenPosts.maxCount)
    }

    @Test func dropsWhatIsNotAPostCode() {
        let seen = SeenPosts(message: ["Cx1_a-9": 5, "": 5, "a/b": 5, "<script>": 5, "x": "5", "y": 1.5, "z": true])
        #expect(seen.days == ["Cx1_a-9": 5])
    }

    @Test func readsWhatItWrites() {
        let seen = SeenPosts(["a": 1, "b": 2])
        #expect(SeenPosts(json: seen.json()) == seen)
        #expect(String(data: seen.json(), encoding: .utf8) == #"{"a":1,"b":2}"#)
        #expect(SeenPosts(json: Data("[1,2]".utf8)).days.isEmpty)
        #expect(SeenPosts(json: Data("not json".utf8)).days.isEmpty)
    }

    @Test func countsDaysLikeThePageScript() {
        #expect(SeenPosts.day(of: Date(timeIntervalSince1970: 0)) == 0)
        #expect(SeenPosts.day(of: Date(timeIntervalSince1970: 86_399)) == 0)
        #expect(SeenPosts.day(of: Date(timeIntervalSince1970: 86_400)) == 1)
    }
}
