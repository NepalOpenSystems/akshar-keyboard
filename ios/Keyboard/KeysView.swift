import UIKit

/// All the keys, and every touch on them. One view follows all fingers, so that fast typing with two thumbs works.
final class KeysView: UIView {
    var onKey: (Key) -> Void = { _ in }
    /// Holding delete for long takes away whole words.
    var onDeleteWord: () -> Void = {}
    var onMoveCursor: (Int) -> Void = { _ in }
    var onPress: () -> Void = {}
    /// The system's own button shows the list of keyboards.
    let globe = UIButton()

    private(set) var page = Page.letters
    private var needs = Layout.Needs()
    private var rows: [Row] = []
    private var caps: [[KeyCap]] = []
    private let balloon = Balloon()

    /// A finger, the key it is on, and whether that key has already done its work.
    private struct Press {
        var cap: KeyCap
        var isDone = false
        var held: String?
        var cursorFrom: CGFloat?
        var isMovingCursor = false
        let order: Int
    }

    private var presses: [UITouch: Press] = [:]
    private var order = 0
    private var holding: Task<Void, Never>?

    var style = KeyCap.Style() {
        didSet { if style != oldValue { for cap in caps.joined() { cap.show(style) } } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        addSubview(globe)
        addSubview(balloon)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ page: Page, _ needs: Layout.Needs) {
        guard page != self.page || needs != self.needs || caps.isEmpty else { return }
        self.page = page
        self.needs = needs
        endAll()
        for cap in caps.joined() { cap.removeFromSuperview() }
        rows = Layout.rows(page, needs)
        caps = rows.map { row in
            row.keys.map { item in
                let cap = KeyCap(item.key)
                cap.show(style)
                cap.onActivate = { [weak self] in self?.onKey(item.key) }
                insertSubview(cap, belowSubview: globe)
                return cap
            }
        }
        globe.isHidden = !caps.joined().contains { $0.key == .globe }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty else { return }
        let side: CGFloat = 3
        let unit = (bounds.width - 2 * side) / 10
        let height = bounds.height / CGFloat(rows.count)
        for (i, row) in rows.enumerated() {
            var x = side + (row.isCentred ? (10 - row.keys.reduce(0) { $0 + $1.width }) / 2 * unit : 0)
            for (cap, item) in zip(caps[i], row.keys) {
                cap.frame = CGRect(x: x, y: CGFloat(i) * height, width: item.width * unit, height: height)
                x += item.width * unit
                if item.key == .globe { globe.frame = cap.frame }
            }
        }
        bringSubviewToFront(balloon)
    }

    /// The nearest key in the row under the finger, so that there are no dead gaps.
    private func cap(at point: CGPoint) -> KeyCap? {
        guard !caps.isEmpty, bounds.height > 0 else { return nil }
        let row = min(max(Int(point.y / bounds.height * CGFloat(caps.count)), 0), caps.count - 1)
        return caps[row].min { away($0, point) < away($1, point) }
    }

    private func away(_ cap: KeyCap, _ point: CGPoint) -> CGFloat {
        max(cap.frame.minX - point.x, point.x - cap.frame.maxX, 0)
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // The next finger down ends the keys before it, so letters keep their order.
            for other in presses.keys.sorted(by: { presses[$0]!.order < presses[$1]!.order }) { finish(other) }
            guard let cap = cap(at: touch.location(in: self)) else { continue }
            order += 1
            presses[touch] = Press(cap: cap, cursorFrom: touch.location(in: self).x, order: order)
            cap.isPressed = true
            onPress()
            begin(touch, cap)
        }
    }

    private func begin(_ touch: UITouch, _ cap: KeyCap) {
        holding?.cancel()
        switch cap.key {
        case .sign(let text, let hold):
            let shown = style.shift == .off ? text : text.uppercased()
            balloon.show(shown, over: cap.frame, in: bounds)
            guard let hold else { return }
            holding = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(380))
                guard !Task.isCancelled, let self, presses[touch] != nil else { return }
                presses[touch]?.held = hold
                balloon.show(hold, over: cap.frame, in: bounds, isHeld: true)
            }
        case .delete:
            presses[touch]?.isDone = true
            onKey(.delete)
            holding = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(420))
                var count = 0
                while !Task.isCancelled, let self, presses[touch] != nil {
                    count += 1
                    if count > 20 { onDeleteWord() } else { onKey(.delete) }
                    try? await Task.sleep(for: .milliseconds(count > 20 ? 220 : 90))
                }
            }
        case .shift, .page:
            presses[touch]?.isDone = true
            onKey(cap.key)
        case .space, .enter, .globe:
            break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let press = presses[touch] else { continue }
            let point = touch.location(in: self)
            if press.cap.key == .space {
                moveCursor(touch, press, point.x)
            } else if case .sign = press.cap.key, press.held == nil, let cap = cap(at: point), cap !== press.cap,
                case .sign = cap.key
            {
                press.cap.isPressed = false
                cap.isPressed = true
                presses[touch]?.cap = cap
                begin(touch, cap)
            }
        }
    }

    /// Sliding along the space bar moves the cursor.
    private func moveCursor(_ touch: UITouch, _ press: Press, _ x: CGFloat) {
        guard let from = press.cursorFrom else { return }
        let step: CGFloat = press.isMovingCursor ? 9 : 16
        let moves = Int((x - from) / step)
        guard moves != 0 else { return }
        presses[touch]?.isMovingCursor = true
        presses[touch]?.isDone = true
        presses[touch]?.cursorFrom = x
        onMoveCursor(press.isMovingCursor ? moves : moves.signum())
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { finish(touch) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { drop(touch) }
    }

    private func finish(_ touch: UITouch) {
        guard let press = drop(touch), !press.isDone else { return }
        if let held = press.held {
            onKey(.sign(held))
        } else {
            onKey(press.cap.key)
        }
    }

    @discardableResult
    private func drop(_ touch: UITouch) -> Press? {
        guard let press = presses.removeValue(forKey: touch) else { return nil }
        press.cap.isPressed = false
        holding?.cancel()
        balloon.hide()
        return press
    }

    private func endAll() {
        for touch in presses.keys { drop(touch) }
    }
}
