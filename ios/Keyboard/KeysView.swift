import UIKit

@MainActor
protocol KeysViewDelegate: AnyObject {
    /// A finger went down on a key. Used for sound and vibration.
    func keysView(_ view: KeysView, didPress action: KeyAction)
    func keysView(_ view: KeysView, didCommit action: KeyAction)
    func keysView(_ view: KeysView, didPickAlternate text: String)
    func keysView(_ view: KeysView, didRepeatDelete step: Int)
    func keysView(_ view: KeysView, didChangeShift isDown: Bool)
    func keysView(_ view: KeysView, didMoveCursor steps: Int)
    /// How far up the space bar catches a tap that landed on this letter, as a share of a row. See `SpaceReach`.
    func keysView(_ view: KeysView, spaceReachOver letter: String) -> CGFloat
    /// A small change under a finger that is already down, like the next accent.
    func keysViewDidTick(_ view: KeysView)
}

/// All keys in one view that follows every finger itself.
///
/// One gesture per key can't keep up with fast typing: a second finger gets ignored while the first is still down,
/// and the gaps between keys swallow taps. Here every touch belongs to the closest key, and pressing the next key
/// types the previous one right away.
final class KeysView: UIView {
    struct State: Equatable {
        var options = KeyboardGeometry.Options()
        var isUppercase = false
        var isShiftLocked = false
        var returnLabel = "return"
        var spaceLabel = "space"
        var isCompact = false
    }

    weak var delegate: KeysViewDelegate?
    /// The callout lives in the whole keyboard's view so the top row can use the space over the toolbar.
    weak var calloutHost: UIView? {
        didSet { calloutHost?.addSubview(callout) }
    }
    /// A real button, because iOS shows its keyboard list from the button's own touch events.
    let globeButton = UIButton(type: .custom)

    private var state = State()
    private var geometry = KeyboardGeometry(options: .init(), size: .zero)
    private var caps: [KeyCapView] = []
    private let callout = KeyCalloutView()
    private var touches: [UITouch: Tracking] = [:]
    private var holdTask: Task<Void, Never>?

    private final class Tracking {
        enum Mode {
            case key
            /// Picking an accent.
            case alternates
            /// Moving the cursor with the space bar.
            case cursor(lastX: CGFloat)
            /// Finished before the finger went up, for example by the next key.
            case done
        }

        /// The key itself, not its position: the layout can change while a finger is down.
        var slot: KeySlot
        var mode = Mode.key
        /// "123" switches layers on touch down, so sliding from it to a digit types that digit.
        var startedOnLayerKey = false

        init(slot: KeySlot) { self.slot = slot }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = Theme.background
        callout.isHidden = true
        globeButton.accessibilityLabel = "Next keyboard"
        globeButton.isHidden = true
        addSubview(globeButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Drawing

    func update(_ new: State) {
        guard new != state else { return }
        let relayout = new.options != state.options || new.isCompact != state.isCompact
        state = new
        if relayout { rebuild() } else { refreshCaps() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        rebuild()
    }

    private func rebuild() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        geometry = KeyboardGeometry(options: state.options, size: bounds.size)

        while caps.count > geometry.slots.count { caps.removeLast().removeFromSuperview() }
        while caps.count < geometry.slots.count {
            let cap = KeyCapView()
            caps.append(cap)
            insertSubview(cap, belowSubview: globeButton)
        }
        globeButton.isHidden = true
        for (cap, slot) in zip(caps, geometry.slots) {
            cap.frame = slot.frame
            cap.verticalInset = state.isCompact ? 3 : 5.5
            cap.onActivate = { [weak self] in
                guard let self else { return }
                if slot.action == .shift {
                    delegate?.keysView(self, didChangeShift: true)
                    delegate?.keysView(self, didChangeShift: false)
                } else {
                    delegate?.keysView(self, didCommit: slot.action)
                }
            }
            if slot.action == .globe {
                globeButton.frame = slot.frame
                globeButton.isHidden = false
            }
        }
        refreshCaps()
    }

    private func refreshCaps() {
        for (cap, slot) in zip(caps, geometry.slots) { cap.update(content(for: slot.action)) }
        refreshPressed()
    }

    private func refreshPressed() {
        let pressed = Set(touches.values.compactMap { tracking -> KeyAction? in
            if case .key = tracking.mode { return tracking.slot.action }
            return nil
        })
        for (cap, slot) in zip(caps, geometry.slots) { cap.isPressed = pressed.contains(slot.action) }
    }

    private func title(for character: String) -> String {
        state.options.layer == .letters && state.isUppercase
            ? state.options.layout.uppercase(character)
            : character
    }

    private func content(for action: KeyAction) -> KeyCapView.Content {
        switch action {
        case .character(let character):
            let title = title(for: character)
            return .init(title: title, fontSize: state.isCompact ? 20 : 24, accessibilityLabel: title)
        case .shift:
            let symbol = state.isShiftLocked ? "capslock.fill" : state.isUppercase ? "shift.fill" : "shift"
            return .init(symbol: symbol, style: state.isUppercase ? .active : .function,
                         accessibilityLabel: state.isShiftLocked ? "Caps lock" : "Shift")
        case .backspace: return .init(symbol: "delete.left", style: .function, accessibilityLabel: "Delete")
        case .letters: return .init(title: "ABC", fontSize: 16, style: .function, accessibilityLabel: "Letters")
        case .numbers: return .init(title: "123", fontSize: 16, style: .function, accessibilityLabel: "Numbers")
        case .symbols: return .init(title: "#+=", fontSize: 16, style: .function, accessibilityLabel: "Symbols")
        case .globe: return .init(symbol: "globe", style: .function, accessibilityLabel: "Next keyboard")
        case .emoji: return .init(symbol: "face.smiling", style: .function, accessibilityLabel: "Emoji")
        case .space: return .init(title: state.spaceLabel, fontSize: 16, accessibilityLabel: "Space")
        case .enter: return .init(title: state.returnLabel, fontSize: 16, style: .function, accessibilityLabel: state.returnLabel)
        }
    }

    // MARK: Touches

    override func touchesBegan(_ began: Set<UITouch>, with event: UIEvent?) {
        for touch in began {
            // The key before this one is typed first, and that can change the layout.
            finishPendingKeys()
            guard let slot = slot(meantBy: touch) else { continue }
            let tracking = Tracking(slot: slot)
            touches[touch] = tracking
            let action = slot.action
            delegate?.keysView(self, didPress: action)

            switch action {
            case .shift:
                delegate?.keysView(self, didChangeShift: true)
            case .backspace:
                delegate?.keysView(self, didCommit: .backspace)
                startRepeatingDelete()
            case .letters, .numbers, .symbols:
                tracking.startedOnLayerKey = true
                delegate?.keysView(self, didCommit: action)
                // The layer just changed under the finger.
                tracking.slot = self.slot(under: touch) ?? slot
            case .character(let character):
                showPreview(for: slot)
                waitForLongPress(touch, options: KeyCharacters.alternates(for: character))
            case .space:
                waitForCursorMode(touch)
            case .emoji, .enter, .globe:
                break
            }
        }
        refreshPressed()
    }

    override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
        for touch in moved {
            guard let tracking = touches[touch] else { continue }
            switch tracking.mode {
            case .alternates:
                guard let host = calloutHost else { continue }
                if callout.select(at: touch.location(in: host).x) { delegate?.keysViewDidTick(self) }
            case .cursor(let lastX):
                let distance: CGFloat = 9
                let x = touch.location(in: self).x
                let steps = Int((x - lastX) / distance)
                guard steps != 0 else { continue }
                tracking.mode = .cursor(lastX: lastX + CGFloat(steps) * distance)
                delegate?.keysView(self, didMoveCursor: steps)
            case .key:
                slide(touch, tracking)
            case .done:
                break
            }
        }
    }

    /// Rolling onto a neighbouring key before letting go picks that key.
    private func slide(_ touch: UITouch, _ tracking: Tracking) {
        let current = tracking.slot
        let point = touch.location(in: self)
        // A little slack, so a wobbling thumb on the border doesn't change the key.
        if current.hitFrame.insetBy(dx: -8, dy: -8).contains(point) { return }
        let isLetter: Bool = { if case .character = current.action { return true } else { return false } }()
        guard isLetter || tracking.startedOnLayerKey,
              let slot = slot(under: touch), slot != current,
              case .character(let character) = slot.action else { return }

        tracking.slot = slot
        showPreview(for: slot)
        waitForLongPress(touch, options: KeyCharacters.alternates(for: character))
        refreshPressed()
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        for touch in ended {
            guard let tracking = touches.removeValue(forKey: touch) else { continue }
            finish(tracking)
        }
        if touches.isEmpty { reset() }
        refreshPressed()
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        for touch in cancelled {
            guard let tracking = touches.removeValue(forKey: touch) else { continue }
            if tracking.slot.action == .shift {
                delegate?.keysView(self, didChangeShift: false)
            } else if case .key = tracking.mode {
                // Another finger can still be down, and delete must not keep going because of it.
                stopHolding()
            }
        }
        if touches.isEmpty { reset() }
        refreshPressed()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // The keyboard can go away with a finger still down. Delete must not keep going after that.
        if window == nil {
            touches.removeAll()
            reset()
        }
    }

    /// Fast typists press the next key before lifting the last one, so the last one is typed first.
    private func finishPendingKeys() {
        for tracking in touches.values {
            switch tracking.slot.action {
            case .character, .space, .enter: finish(tracking)
            default: break
            }
        }
        stopHolding()
    }

    private func finish(_ tracking: Tracking) {
        let mode = tracking.mode
        tracking.mode = .done
        let action = tracking.slot.action

        switch mode {
        case .done:
            if action == .shift { delegate?.keysView(self, didChangeShift: false) }
        case .cursor:
            for cap in caps { cap.setBlank(false) }
            stopHolding()
        case .alternates:
            let picked = callout.selectedOption
            stopHolding()
            if let picked { delegate?.keysView(self, didPickAlternate: picked) }
        case .key:
            // Letting go of shift must not hide the bubble of the letter that's still held.
            if action != .shift { stopHolding() }
            switch action {
            case .shift:
                delegate?.keysView(self, didChangeShift: false)
            case .backspace, .letters, .numbers, .symbols, .globe:
                break // Already handled on touch down.
            case .character:
                delegate?.keysView(self, didCommit: action)
                // Back to letters after sliding from 123, like the system keyboard.
                if tracking.startedOnLayerKey { delegate?.keysView(self, didCommit: .letters) }
            case .space, .enter, .emoji:
                delegate?.keysView(self, didCommit: action)
            }
        }
    }

    private func reset() {
        stopHolding()
        for cap in caps { cap.setBlank(false) }
    }

    private func stopHolding() {
        holdTask?.cancel()
        holdTask = nil
        callout.isHidden = true
    }

    // MARK: Holding a key

    private func slot(under touch: UITouch) -> KeySlot? {
        geometry.index(at: touch.location(in: self)).map { geometry.slots[$0] }
    }

    /// The key under a finger that just came down, or the space bar if it was barely missed.
    private func slot(meantBy touch: UITouch) -> KeySlot? {
        guard let slot = slot(under: touch) else { return nil }
        guard state.options.layer == .letters, case .character(let letter) = slot.action,
              let space = geometry.spaceBar(justBelow: touch.location(in: self)),
              space.distance < delegate?.keysView(self, spaceReachOver: letter) ?? 0 else { return slot }
        return space.slot
    }

    private func showPreview(for slot: KeySlot) {
        guard let host = calloutHost, case .character(let character) = slot.action else {
            callout.isHidden = true
            return
        }
        // In landscape there's no room above the keys, so the pressed color has to do.
        guard !state.isCompact else { return }
        let key = convert(slot.frame, to: host)
        callout.showPreview(title(for: character), above: key, in: host.bounds)
        host.bringSubviewToFront(callout)
    }

    private func hold(for seconds: TimeInterval, then action: @escaping @MainActor () -> Void) {
        holdTask?.cancel()
        holdTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    private func waitForLongPress(_ touch: UITouch, options: [String]) {
        holdTask?.cancel()
        guard !options.isEmpty else { return }
        hold(for: 0.38) { [weak self] in
            guard let self, let tracking = touches[touch], case .key = tracking.mode, let host = calloutHost else { return }
            tracking.mode = .alternates
            let key = convert(tracking.slot.frame, to: host)
            callout.showOptions(options.map { self.title(for: $0) }, above: key, in: host.bounds)
            host.bringSubviewToFront(callout)
            delegate?.keysViewDidTick(self)
        }
    }

    private func waitForCursorMode(_ touch: UITouch) {
        hold(for: 0.35) { [weak self] in
            guard let self, let tracking = touches[touch], case .key = tracking.mode else { return }
            tracking.mode = .cursor(lastX: touch.location(in: self).x)
            for cap in caps { cap.setBlank(true) }
            refreshPressed()
            delegate?.keysViewDidTick(self)
        }
    }

    private func startRepeatingDelete() {
        holdTask?.cancel()
        holdTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(DeleteRepeat.initialDelay * 1_000_000_000))
            var step = 0
            while !Task.isCancelled {
                guard let self else { return }
                delegate?.keysView(self, didRepeatDelete: step)
                let interval = DeleteRepeat.step(step).interval
                step += 1
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }
}
