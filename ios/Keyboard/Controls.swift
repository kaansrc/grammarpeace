import UIKit

/// A rounded button with text, an icon or both.
final class PillButton: UIControl {
    enum Style { case normal, prominent, plain }

    private let label = UILabel()
    private let icon = UIImageView()
    private let stack = UIStackView()
    private let style: Style

    var title: String? {
        didSet {
            label.text = title
            label.isHidden = title == nil
            accessibilityLabel = title
        }
    }

    init(
        title: String? = nil, symbol: String? = nil, style: Style = .normal,
        fontSize: CGFloat = 15, cornerRadius: CGFloat = 17, action: @escaping () -> Void
    ) {
        self.style = style
        super.init(frame: .zero)

        label.font = .systemFont(ofSize: fontSize, weight: .semibold)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        icon.image = symbol.flatMap { Theme.symbol($0, size: fontSize - 1, weight: .semibold) }
        icon.contentMode = .center
        icon.isHidden = symbol == nil

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(label)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 6),
        ])

        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        isAccessibilityElement = true
        accessibilityTraits = .button
        addAction(UIAction { _ in action() }, for: .touchUpInside)

        let color: UIColor = style == .prominent ? Theme.onProminent : .label
        label.textColor = color
        icon.tintColor = color
        updateBackground()
        // didSet doesn't run for values set inside init.
        self.title = title
        label.text = title
        label.isHidden = title == nil
        accessibilityLabel = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isHighlighted: Bool {
        didSet { updateBackground() }
    }

    private func updateBackground() {
        switch style {
        case .normal: backgroundColor = isHighlighted ? Theme.pressedKey : Theme.key
        case .prominent: backgroundColor = isHighlighted ? Theme.prominent.withAlphaComponent(0.7) : Theme.prominent
        case .plain: backgroundColor = isHighlighted ? Theme.functionKey : Theme.background
        }
    }
}

extension UIView {
    func pin(to other: UIView, insets: UIEdgeInsets = .zero) {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: other.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: other.trailingAnchor, constant: -insets.right),
            topAnchor.constraint(equalTo: other.topAnchor, constant: insets.top),
            bottomAnchor.constraint(equalTo: other.bottomAnchor, constant: -insets.bottom),
        ])
    }
}
