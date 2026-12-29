import AudioToolbox
import UIKit

/// Key clicks and vibration. iOS only allows both with Full Access.
@MainActor
final class Feedback {
    enum Key {
        case character, delete, modifier

        fileprivate var sound: SystemSoundID {
            switch self {
            case .character: return 1104
            case .delete: return 1155
            case .modifier: return 1156
            }
        }
    }

    var isAllowed = false
    var playsSound = true
    var vibrates = false {
        didSet { if vibrates { impact.prepare() } }
    }

    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let selection = UISelectionFeedbackGenerator()
    /// The first sound can take a while to load, which would hold up typing on the main thread.
    private let soundQueue = DispatchQueue(label: "keyboard.sound", qos: .userInteractive)

    func press(_ key: Key) {
        guard isAllowed else { return }
        if playsSound {
            let sound = key.sound
            soundQueue.async { AudioServicesPlaySystemSound(sound) }
        }
        if vibrates {
            impact.impactOccurred(intensity: 0.7)
            impact.prepare()
        }
    }

    /// Moving the cursor or sliding over accents.
    func tick() {
        guard isAllowed, vibrates else { return }
        selection.selectionChanged()
    }
}
