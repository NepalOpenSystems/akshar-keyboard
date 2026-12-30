import CoreGraphics

enum Key: Hashable {
    /// Writes `text`. Holding it writes `hold`.
    case sign(String, hold: String? = nil)
    case shift, delete, space, enter, globe
    case page(Page)
}

enum Page: Hashable {
    case letters, numbers, signs
    /// Only digits, for fields that take nothing else.
    case pad(point: Bool)
}

/// One row: its keys and how wide each is, in tenths of the keyboard.
struct Row {
    var keys: [(key: Key, width: CGFloat)]
    var isCentred: Bool { keys.reduce(0) { $0 + $1.width } < 9.99 }

    init(_ keys: [(Key, CGFloat)]) { self.keys = keys.map { (key: $0.0, width: $0.1) } }

    init(_ signs: String, holds: String = "", width: CGFloat = 1) {
        let holds = holds.map(String.init)
        keys = signs.enumerated().map {
            (.sign(String($1), hold: $0 < holds.count ? holds[$0] : nil), width)
        }
    }
}

enum Layout {
    struct Needs: Equatable {
        var globe = false
        /// Signs next to the space bar that addresses need, such as @.
        var address: String?
        var isNepali = true
    }

    static func rows(_ page: Page, _ needs: Needs) -> [Row] {
        let digits = needs.isNepali ? "१२३४५६७८९०" : ""
        switch page {
        case .letters:
            return [
                Row("qwertyuiop", holds: digits),
                Row("asdfghjkl"),
                Row([(.shift, 1.5)] + Row("zxcvbnm").keys.map { ($0.key, $0.width) } + [(.delete, 1.5)]),
                last(.page(.numbers), needs),
            ]
        case .numbers:
            return [
                Row("1234567890", holds: "१२३४५६७८९०"),
                Row([
                    (.sign("-"), 1), (.sign("/"), 1), (.sign(":"), 1), (.sign(";"), 1), (.sign("("), 1),
                    (.sign(")"), 1), (.sign("रु"), 1), (.sign("&"), 1), (.sign("@"), 1), (.sign("\""), 1),
                ]),
                Row(
                    [(.page(.signs), 1.5)] + Row(".,?!'", width: 1.4).keys.map { ($0.key, $0.width) } + [(.delete, 1.5)]
                ),
                last(.page(.letters), needs),
            ]
        case .signs:
            return [
                Row("[]{}#%^*+="),
                Row("_\\|~<>$€£•"),
                Row(
                    [(.page(.numbers), 1.5)] + Row("।,?!'", width: 1.4).keys.map { ($0.key, $0.width) } + [
                        (.delete, 1.5)
                    ]),
                last(.page(.letters), needs),
            ]
        case .pad(let point):
            let third: CGFloat = 10 / 3
            return [
                Row("123", width: third), Row("456", width: third), Row("789", width: third),
                Row([
                    (point ? .sign(".") : needs.globe ? .globe : .enter, third), (.sign("0"), third), (.delete, third),
                ]),
            ]
        }
    }

    private static func last(_ other: Key, _ needs: Needs) -> Row {
        var keys: [(Key, CGFloat)] = [(other, 1.5)]
        if needs.globe { keys.append((.globe, 1)) }
        let end = needs.address ?? (needs.isNepali ? "।" : ".")
        let signs: [(Key, CGFloat)] = end.map { (.sign(String($0)), 1) }
        let taken = keys.reduce(0) { $0 + $1.1 } + CGFloat(signs.count) + 2
        return Row(keys + [(.space, 10 - taken)] + signs + [(.enter, 2)])
    }
}
