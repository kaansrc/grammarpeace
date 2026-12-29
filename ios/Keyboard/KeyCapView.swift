import UIKit

/// How one key looks. Touches are handled by KeysView.
final class KeyCapView: UIView {
    enum Style: Equatable { case character, function, active }

    struct Content: Equatable {
        var title: String?
        var symbol: String?
        var fontSize: CGFloat = 23
        var style: Style = .character
        var accessibilityLabel = ""
    }

    private let face = UIView()
    private let label = UILabel()
    private let icon = UIImageView()
    private var content = Content()

    var onActivate: (() -> Void)?
    var isPressed = false {
        didSet { if isPressed != oldValue { updateColors() } }
    }
    var verticalInset: CGFloat = 5.5 {
        didSet { if verticalInset != oldValue { setNeedsLayout() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey

        face.layer.cornerRadius = Theme.keyCornerRadius
        face.layer.cornerCurve = .continuous
        face.layer.shadowColor = UIColor.black.cgColor
        face.layer.shadowOffset = CGSize(width: 0, height: 1)
        face.layer.shadowOpacity = Theme.isGlass ? 0 : 0.28
        face.layer.shadowRadius = 0
        addSubview(face)

        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        addSubview(label)

        icon.contentMode = .center
        addSubview(icon)
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(_ new: Content) {
        guard new != content else { return }
        content = new
        label.text = new.title
        label.font = .systemFont(ofSize: new.fontSize)
        icon.image = new.symbol.flatMap { Theme.symbol($0, size: 18) }
        accessibilityLabel = new.accessibilityLabel
        updateColors()
    }

    /// Hides the letters while the space bar works as a trackpad.
    func setBlank(_ blank: Bool) {
        label.alpha = blank ? 0 : 1
        icon.alpha = blank ? 0 : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = bounds.insetBy(dx: 3, dy: verticalInset)
        face.frame = inset
        face.layer.shadowPath = UIBezierPath(
            roundedRect: CGRect(origin: .zero, size: inset.size), cornerRadius: Theme.keyCornerRadius
        ).cgPath
        label.frame = inset.insetBy(dx: 2, dy: 0)
        icon.frame = inset
    }

    override func accessibilityActivate() -> Bool {
        onActivate?()
        return onActivate != nil
    }

    private func updateColors() {
        switch content.style {
        case .character: face.backgroundColor = isPressed ? Theme.pressedKey : Theme.key
        case .function: face.backgroundColor = isPressed ? Theme.key : Theme.functionKey
        case .active: face.backgroundColor = .white
        }
        let color: UIColor = content.style == .active ? .black : .label
        label.textColor = color
        icon.tintColor = color
    }
}

/// The bubble above a pressed key, which turns into a row of accents on a long press.
final class KeyCalloutView: UIView {
    private let bubble = UIView()
    private var labels: [UILabel] = []
    private(set) var options: [String] = []
    private(set) var selectedIndex = 0

    private let optionWidth: CGFloat = 38
    private let height: CGFloat = 50

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 1)
        bubble.backgroundColor = Theme.callout
        bubble.layer.cornerRadius = 10
        bubble.layer.cornerCurve = .continuous
        addSubview(bubble)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var selectedOption: String? {
        options.indices.contains(selectedIndex) ? options[selectedIndex] : nil
    }

    func showPreview(_ text: String, above key: CGRect, in bounds: CGRect) {
        show([text], width: max(key.width + 14, 46), fontSize: 30, above: key, in: bounds, highlight: false)
    }

    func showOptions(_ options: [String], above key: CGRect, in bounds: CGRect) {
        // Open towards the middle of the keyboard so every option fits, with the first one over the finger.
        let opensLeft = key.midX > bounds.midX
        let ordered = opensLeft ? Array(options.reversed()) : options
        let width = max(CGFloat(options.count) * optionWidth + 10, key.width + 10)
        show(ordered, width: width, fontSize: 24, above: key, in: bounds, highlight: true, opensLeft: opensLeft)
        highlight(opensLeft ? ordered.count - 1 : 0)
    }

    /// `x` is in the callout's superview.
    @discardableResult
    func select(at x: CGFloat) -> Bool {
        guard !options.isEmpty else { return false }
        let step = bubble.bounds.width / CGFloat(options.count)
        let index = min(max(Int((x - frame.minX) / step), 0), options.count - 1)
        guard index != selectedIndex else { return false }
        highlight(index)
        return true
    }

    private func highlight(_ index: Int) {
        selectedIndex = index
        for (position, label) in labels.enumerated() {
            let isSelected = position == index
            label.backgroundColor = isSelected ? .systemBlue : .clear
            label.textColor = isSelected ? .white : .label
        }
    }

    private func show(
        _ options: [String], width: CGFloat, fontSize: CGFloat, above key: CGRect, in bounds: CGRect,
        highlight: Bool, opensLeft: Bool? = nil
    ) {
        self.options = options
        while labels.count > options.count { labels.removeLast().removeFromSuperview() }
        while labels.count < options.count {
            let label = UILabel()
            label.textAlignment = .center
            label.layer.cornerRadius = 7
            label.layer.masksToBounds = true
            bubble.addSubview(label)
            labels.append(label)
        }

        var x = key.midX - width / 2
        if let opensLeft { x = opensLeft ? key.maxX + 5 - width : key.minX - 5 }
        x = min(max(x, bounds.minX + 2), max(bounds.maxX - width - 2, bounds.minX + 2))
        // The top row's bubble covers the toolbar. It can't go higher, a keyboard can't draw outside itself.
        let y = max(key.minY - height + 6, bounds.minY + 1)
        frame = CGRect(x: x, y: y, width: width, height: height)
        bubble.frame = CGRect(origin: .zero, size: frame.size)

        let inset: CGFloat = highlight ? 5 : 0
        let step = (width - inset * 2) / CGFloat(max(options.count, 1))
        for (index, label) in labels.enumerated() {
            label.text = options[index]
            label.font = .systemFont(ofSize: fontSize)
            label.textColor = .label
            label.backgroundColor = .clear
            label.frame = CGRect(x: inset + CGFloat(index) * step, y: inset, width: step, height: height - inset * 2)
        }
        isHidden = false
    }
}
