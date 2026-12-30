import Dispatch

/// Something slow to open. It opens in the background, and whoever needs it first waits for it.
final class Opening<Value: Sendable>: @unchecked Sendable {
    private let group = DispatchGroup()
    /// Written once, before the group is left.
    private var value: Value?

    init(_ open: @escaping @Sendable () -> Value?) {
        DispatchQueue.global(qos: .userInitiated).async(group: group) { self.value = open() }
    }

    /// Nil if it could not be opened, or not in time.
    func wait(atMost time: DispatchTimeInterval = .seconds(10)) -> Value? {
        group.wait(timeout: .now() + time) == .success ? value : nil
    }
}
