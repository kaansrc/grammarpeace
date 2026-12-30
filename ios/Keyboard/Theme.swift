import UIKit

enum Theme {
    /// iOS 26 draws the keyboard on a glass sheet with round corners, so shapes and shades differ a little.
    static let isGlass: Bool = {
        if #available(iOS 26.0, *) { return true }
        return false
    }()

    /// The system already draws the right keyboard background, so ours stays see-through.
    /// It can't be fully clear: iOS doesn't deliver touches to clear parts of a keyboard.
    /// Views with it are stacked, and white adds up to a visible box on the dark glass, so that one is black.
    static let background = dynamic(light: UIColor(white: 1, alpha: 0.01), dark: UIColor(white: 0, alpha: 0.01))

    static let key = dynamic(light: .white, dark: UIColor(white: 1, alpha: 0.3))
    static let functionKey = isGlass
        ? dynamic(light: UIColor(white: 0, alpha: 0.1), dark: UIColor(white: 1, alpha: 0.14))
        : dynamic(light: UIColor(red: 0.67, green: 0.69, blue: 0.73, alpha: 1), dark: UIColor(white: 1, alpha: 0.14))
    static let pressedKey = dynamic(light: UIColor(white: 0.82, alpha: 1), dark: UIColor(white: 1, alpha: 0.5))
    static let callout = dynamic(light: .white, dark: UIColor(white: 0.42, alpha: 1))
    static let prominent = UIColor.label
    static let onProminent = UIColor.systemBackground
    static let added = dynamic(light: UIColor(red: 0.05, green: 0.5, blue: 0.2, alpha: 1), dark: UIColor(red: 0.4, green: 0.9, blue: 0.55, alpha: 1))
    static let removed = dynamic(light: UIColor(red: 0.78, green: 0.13, blue: 0.13, alpha: 1), dark: UIColor(red: 1, green: 0.55, blue: 0.55, alpha: 1))

    static let keyCornerRadius: CGFloat = isGlass ? 8 : 5
    static let panelCornerRadius: CGFloat = 12

    static func symbol(_ name: String, size: CGFloat, weight: UIImage.SymbolWeight = .regular) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
    }

    private static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }
}

extension UIScrollView {
    /// iOS 26 and later blur whatever sits next to the edge of a scroll view. In a keyboard that lands on
    /// the toolbar and the first row, which made the buttons look like they were behind fog.
    func hideEdgeEffects() {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            topEdgeEffect.isHidden = true
            bottomEdgeEffect.isHidden = true
            leftEdgeEffect.isHidden = true
            rightEdgeEffect.isHidden = true
        }
        #endif
    }
}

enum KeyboardMetrics {
    static func toolbarHeight(compact: Bool) -> CGFloat { compact ? 40 : 48 }

    static func rowHeight(compact: Bool, width: CGFloat) -> CGFloat {
        if compact { return 40 }
        return width >= 414 ? 56 : 54
    }

    static func height(compact: Bool, width: CGFloat, rows: Int) -> CGFloat {
        toolbarHeight(compact: compact) + rowHeight(compact: compact, width: width) * CGFloat(rows) + 2
    }
}
