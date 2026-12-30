import Foundation

/// What the app leaves for the keyboard. The keyboard can read it without full access, but not write to it.
enum Shared {
    struct Spoken: Codable, Equatable, Sendable {
        var id = UUID().uuidString
        var text: String
        var at = Date.now
    }

    private static let group = "group.org.nepalopensystems.akshar"
    private static let spokenKey = "spoken"
    private static let doubleSpaceKey = "doubleSpace"
    /// Words said longer ago than this are no longer offered.
    private static let fresh: TimeInterval = 10 * 60

    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    static var doubleSpaceEndsSentence: Bool {
        get { defaults?.object(forKey: doubleSpaceKey) as? Bool ?? true }
        set { defaults?.set(newValue, forKey: doubleSpaceKey) }
    }

    static func leave(_ text: String) {
        defaults?.set(try? JSONEncoder().encode(Spoken(text: text)), forKey: spokenKey)
    }

    static func spoken(now: Date = .now) -> Spoken? {
        guard let data = defaults?.data(forKey: spokenKey),
            let spoken = try? JSONDecoder().decode(Spoken.self, from: data),
            (0..<fresh).contains(now.timeIntervalSince(spoken.at))
        else { return nil }
        return spoken
    }
}
