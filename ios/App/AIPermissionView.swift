import SwiftUI

/// Asks before any text goes to an AI provider for the first time.
struct AIPermissionView: View {
    let recipient: AIRecipient
    let onAllow: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(recipient.question)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(recipient.explanation)
                Text("You can change this in Settings.")
                if let policy = recipient.privacyPolicy {
                    Link("\(recipient.name) privacy policy", destination: policy)
                }
                Link("GrammarPeace privacy policy", destination: AppLinks.privacyPolicy)
                // Inside the scroll view, because iOS 26 blurs what's next to its edge.
                HStack(spacing: 12) {
                    Button("Not now") { dismiss() }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Allow", action: onAllow)
                        .buttonStyle(PrimaryButtonStyle())
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .presentationDetents([.medium, .large])
    }
}

enum AppLinks {
    static let privacyPolicy = URL(string: "https://grammarpeace.com/privacy.html")!
    static let issues = URL(string: "https://github.com/kaansrc/grammarpeace/issues")!
}
