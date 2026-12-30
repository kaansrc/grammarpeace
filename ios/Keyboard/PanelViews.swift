import UIKit

/// A grid of equal buttons. All of them fit, so nothing scrolls.
final class MenuPanel: UIView {
    init(titles: [String], columns: Int, prominentIndex: Int?, onPick: @escaping (Int) -> Void) {
        super.init(frame: .zero)
        let grid = UIStackView()
        grid.axis = .vertical
        grid.distribution = .fillEqually
        grid.spacing = 6

        for start in stride(from: 0, to: titles.count, by: columns) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 6
            for index in start..<(start + columns) {
                if index < titles.count {
                    let style: PillButton.Style = index == prominentIndex ? .prominent : .normal
                    row.addArrangedSubview(PillButton(title: titles[index], style: style, cornerRadius: 10) { onPick(index) })
                } else {
                    row.addArrangedSubview(UIView())
                }
            }
            grid.addArrangedSubview(row)
        }
        addSubview(grid)
        grid.pin(to: self, insets: UIEdgeInsets(top: 4, left: 8, bottom: 8, right: 8))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

final class LoadingPanel: UIView {
    init(text: String, onCancel: @escaping () -> Void) {
        super.init(frame: .zero)
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.startAnimating()
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 15)
        label.textColor = .secondaryLabel
        let cancel = PillButton(title: "Cancel", action: onCancel)

        let stack = UIStackView(arrangedSubviews: [spinner, label, cancel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            cancel.widthAnchor.constraint(equalToConstant: 110),
            cancel.heightAnchor.constraint(equalToConstant: 34),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

final class MessagePanel: UIView {
    init(
        title: String? = nil, text: String,
        primary: (title: String, action: () -> Void), secondary: (title: String, action: () -> Void)? = nil
    ) {
        super.init(frame: .zero)
        let label = UILabel()
        let message = NSMutableAttributedString()
        if let title { message.append(NSAttributedString(string: title + "\n\n", attributes: [.font: UIFont.systemFont(ofSize: 15, weight: .semibold)])) }
        message.append(NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 15)]))
        label.attributedText = message
        label.numberOfLines = 0
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7

        var buttons: [UIView] = []
        if let secondary { buttons.append(PillButton(title: secondary.title, cornerRadius: 10, action: secondary.action)) }
        buttons.append(PillButton(title: primary.title, style: .prominent, cornerRadius: 10, action: primary.action))
        addSubview(PanelLayout(content: label, buttons: buttons, in: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

final class ResultPanel: UIView {
    init(result: AIResult, onRetry: @escaping () -> Void, onCopy: @escaping () -> Void, onReplace: @escaping () -> Void) {
        super.init(frame: .zero)
        let textView = UITextView()
        textView.isEditable = false
        // Selecting text inside a keyboard would steal the cursor from the app's field.
        textView.isSelectable = false
        textView.attributedText = Self.highlighted(result)
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        textView.backgroundColor = Theme.key
        textView.layer.cornerRadius = Theme.panelCornerRadius
        textView.layer.cornerCurve = .continuous
        textView.hideEdgeEffects()

        let buttons = [
            PillButton(title: "Retry", cornerRadius: 10, action: onRetry),
            PillButton(title: "Copy", cornerRadius: 10, action: onCopy),
            PillButton(title: "Replace", style: .prominent, cornerRadius: 10, action: onReplace),
        ]
        addSubview(PanelLayout(content: textView, buttons: buttons, in: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func highlighted(_ result: AIResult) -> NSAttributedString {
        let font = UIFont.systemFont(ofSize: 17)
        let plain: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.label]
        // Translations change every word, so a diff is just noise there.
        if case .translate = result.action {
            return NSAttributedString(string: result.output, attributes: plain)
        }
        let text = NSMutableAttributedString(string: "")
        for segment in result.segments {
            var attributes = plain
            switch segment.kind {
            case .same: break
            case .added:
                attributes[.foregroundColor] = Theme.added
                attributes[.font] = UIFont.systemFont(ofSize: 17, weight: .semibold)
            case .removed:
                attributes[.foregroundColor] = Theme.removed
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            text.append(NSAttributedString(string: segment.text, attributes: attributes))
        }
        return text
    }
}

/// Content on top, a row of buttons below.
private final class PanelLayout: UIView {
    init(content: UIView, buttons: [UIView], in parent: UIView) {
        super.init(frame: parent.bounds)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        let row = UIStackView(arrangedSubviews: buttons)
        row.axis = .horizontal
        row.distribution = .fillEqually
        row.spacing = 8
        for view in [content, row] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            content.bottomAnchor.constraint(equalTo: row.topAnchor, constant: -8),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            row.heightAnchor.constraint(equalToConstant: 42),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
