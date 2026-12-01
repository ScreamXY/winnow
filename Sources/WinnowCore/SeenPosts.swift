import Foundation

/// The posts the person scrolled past in the home feed, as post codes (the `<code>` in `/p/<code>/`)
/// with the day they were last seen. The page script puts the "Seen before" card above the first of
/// them. Only codes and day numbers are kept: no names, captions or pictures.
///
/// Every device keeps its own copy and shares it through iCloud (`SeenStore` in the app). Two copies
/// are merged by taking every code and, for a code in both, the later day. That merge gives the same
/// result in any order, so the devices agree once each has seen the other's copy.
struct SeenPosts: Equatable, Sendable {
    /// Codes older than this many days are forgotten.
    static let keepDays = 30
    /// At most this many codes are kept (the newest). About 60 KB as JSON, well inside iCloud's
    /// 1 MB for key-value storage.
    static let maxCount = 3000

    /// Day number (days since 1 January 1970, UTC) by post code.
    private(set) var days: [String: Int]

    init(_ days: [String: Int] = [:]) {
        self.days = days.filter { Self.isCode($0.key) }
    }

    /// The day number of a date, as the page script counts it (`Math.floor(Date.now() / 86400000)`).
    static func day(of date: Date) -> Int {
        Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// A post code as it appears in a post's address. Anything else from the page is dropped.
    static func isCode(_ text: String) -> Bool {
        (1...64).contains(text.count)
            && text.unicodeScalars.allSatisfy {
                ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || "_-".unicodeScalars.contains($0)
            }
    }

    /// Adds the codes of `other`, keeping the later day for a code in both. Returns true when this
    /// copy changed.
    @discardableResult
    mutating func merge(_ other: SeenPosts) -> Bool {
        var changed = false
        for (code, day) in other.days where day > days[code] ?? Int.min {
            days[code] = day
            changed = true
        }
        return changed
    }

    /// Merges `other` and prunes the result. Returns true only when the pruned copy changed: codes
    /// that pruning drops again (for example the page's older codes beyond `maxCount`) are no change.
    @discardableResult
    mutating func add(_ other: SeenPosts, today: Int) -> Bool {
        var next = self
        next.merge(other)
        next = next.pruned(today: today)
        guard next != self else {
            return false
        }
        self = next
        return true
    }

    /// Forgets codes older than `keepDays` and, above `maxCount`, the oldest ones. Ties keep the
    /// smaller code, so every device keeps the same codes.
    func pruned(today: Int) -> SeenPosts {
        let oldest = today - Self.keepDays
        var kept = days.filter { $0.value >= oldest }
        if kept.count > Self.maxCount {
            let newest = kept.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            kept = Dictionary(uniqueKeysWithValues: newest.prefix(Self.maxCount).map { ($0.key, $0.value) })
        }
        return SeenPosts(kept)
    }

    // MARK: - Storage

    /// The JSON object the page script uses: `{"<code>": <day>, …}`.
    func json() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(days)) ?? Data("{}".utf8)
    }

    /// Reads `json()`. Entries that are not a code and a whole day number are dropped; anything that
    /// is not such an object gives an empty set.
    init(json data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            self.init()
            return
        }
        self.init(Self.days(from: object))
    }

    /// The entries of a message from the page script (`{"<code>": <day>, …}`).
    init(message object: Any?) {
        self.init(Self.days(from: object as? [String: Any] ?? [:]))
    }

    private static func days(from object: [String: Any]) -> [String: Int] {
        object.compactMapValues { value in
            guard let number = value as? NSNumber, CFGetTypeID(number) == CFNumberGetTypeID() else {
                return nil
            }
            let day = number.doubleValue
            return day.rounded() == day && abs(day) < 1_000_000 ? Int(day) : nil
        }
    }
}
