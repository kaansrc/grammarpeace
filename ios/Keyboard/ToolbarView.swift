import UIKit

/// The bar above the keys. Everything fits without scrolling on purpose, see `hideEdgeEffects()`.
///
/// Fix always stays on the left. The rest shows writing tools, or word suggestions while a word is being typed.
final class ToolbarView: UIView {
    enum Mode: Equatable {
        case tools
        case suggestions([Suggestions.Item])
        /// A panel is open: title and close button.
        case panel(String)
    }

    enum Action {
        case fix, undo, improve, tone, translate, showTools, close
        case suggestion(Suggestions.Item)
    }

    private let onAction: (Action) -> Void
    private var mode: Mode = .tools
    private var canUndo = false

    private lazy var fixButton = PillButton(title: "✌️ Fix", style: .prominent) { [weak self] in self?.onAction(.fix) }
    private lazy var undoButton = PillButton(title: "Undo", symbol: "arrow.uturn.backward", style: .prominent) { [weak self] in
        self?.onAction(.undo)
    }
    private lazy var tools = row([
        PillButton(title: "Improve") { [weak self] in self?.onAction(.improve) },
        PillButton(title: "Tone") { [weak self] in self?.onAction(.tone) },
        PillButton(title: "Translate") { [weak self] in self?.onAction(.translate) },
    ], spacing: 6)
    private lazy var suggestionLabels = (0..<3).map { index in
        SuggestionButton { [weak self] in
            guard let self, case .suggestions(let items) = mode, items.indices.contains(index) else { return }
            onAction(.suggestion(items[index]))
        }
    }
    private lazy var suggestions = row(suggestionLabels, spacing: 0)
    private lazy var toolsButton = PillButton(symbol: "wand.and.stars", style: .plain) { [weak self] in
        self?.onAction(.showTools)
    }
    private let titleLabel = UILabel()
    private lazy var closeButton = PillButton(symbol: "xmark") { [weak self] in self?.onAction(.close) }

    init(onAction: @escaping (Action) -> Void) {
        self.onAction = onAction
        super.init(frame: .zero)
        backgroundColor = Theme.background
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        toolsButton.accessibilityLabel = "Writing tools"
        closeButton.accessibilityLabel = "Close"
        for view in [fixButton, undoButton, tools, suggestions, toolsButton, titleLabel, closeButton] { addSubview(view) }
        updateVisibility()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var isPickingSuggestion: Bool { suggestionLabels.contains(where: \.isTracking) }

    func update(mode: Mode, canUndo: Bool) {
        guard mode != self.mode || canUndo != self.canUndo else { return }
        self.mode = mode
        self.canUndo = canUndo
        switch mode {
        case .tools: break
        case .panel(let title): titleLabel.text = title
        case .suggestions(let items):
            for (index, button) in suggestionLabels.enumerated() {
                button.show(items.indices.contains(index) ? items[index] : nil, hasDivider: index < items.count - 1)
            }
        }
        updateVisibility()
        setNeedsLayout()
    }

    private func updateVisibility() {
        var isTools = false, isSuggestions = false, isPanel = false
        switch mode {
        case .tools: isTools = true
        case .suggestions: isSuggestions = true
        case .panel: isPanel = true
        }
        fixButton.isHidden = isPanel || canUndo
        undoButton.isHidden = isPanel || !canUndo
        tools.isHidden = !isTools
        suggestions.isHidden = !isSuggestions
        toolsButton.isHidden = !isSuggestions
        titleLabel.isHidden = !isPanel
        closeButton.isHidden = !isPanel
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height: CGFloat = 34
        // The glass sheet's round corners need a bit more room.
        let side: CGFloat = Theme.isGlass ? 10 : 6
        let y = (bounds.height - height) / 2 + (Theme.isGlass ? 2 : 0)
        let leading = CGRect(x: side, y: y, width: 78, height: height)
        fixButton.frame = leading
        undoButton.frame = leading

        let rest = CGRect(x: leading.maxX + 6, y: y, width: bounds.width - leading.maxX - 6 - side, height: height)
        tools.frame = rest
        toolsButton.frame = CGRect(x: rest.maxX - 38, y: y, width: 38, height: height)
        suggestions.frame = CGRect(x: rest.minX, y: y, width: rest.width - 42, height: height)

        closeButton.frame = CGRect(x: bounds.width - side - height, y: y, width: height, height: height)
        titleLabel.frame = CGRect(x: side + 8, y: y, width: bounds.width - side * 2 - height - 16, height: height)
    }

    private func row(_ views: [UIView], spacing: CGFloat) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = spacing
        return stack
    }
}

/// One word in the suggestion bar.
private final class SuggestionButton: UIControl {
    private let label = UILabel()
    private let divider = UIView()

    init(action: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = Theme.background
        layer.cornerRadius = 8
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.65
        label.lineBreakMode = .byTruncatingMiddle
        divider.backgroundColor = .separator
        addSubview(label)
        addSubview(divider)
        isAccessibilityElement = true
        accessibilityTraits = .button
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ item: Suggestions.Item?, hasDivider: Bool) {
        label.text = item?.label
        label.font = .systemFont(ofSize: 17, weight: item?.isCorrection == true ? .semibold : .regular)
        accessibilityLabel = item?.text
        isEnabled = item != nil
        isAccessibilityElement = item != nil
        divider.isHidden = !hasDivider
    }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? Theme.key : Theme.background }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 5, dy: 0)
        divider.frame = CGRect(x: bounds.width - 0.5, y: 8, width: 1, height: bounds.height - 16)
    }
}
