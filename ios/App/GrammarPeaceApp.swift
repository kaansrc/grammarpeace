import SwiftUI

@main
struct GrammarPeaceApp: App {
    @StateObject private var model = SettingsModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}

struct RootView: View {
    enum Tab { case write, keyboard, settings }

    @ObservedObject var model: SettingsModel
    @State private var tab: Tab = .write
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            WriteView(model: model, openSettings: { tab = .settings })
                .tabItem { Label("Write", systemImage: "square.and.pencil") }
                .tag(Tab.write)
            KeyboardSetupView(model: model, openSettings: { tab = .settings })
                .tabItem { Label("Keyboard", systemImage: "keyboard") }
                .tag(Tab.keyboard)
            SettingsView(model: model)
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .onAppear {
            // New users land on setup instead of an editor that can't do anything yet.
            if !model.isSetUp { tab = .keyboard }
        }
        .sheet(item: $model.permissionRequest) { request in
            AIPermissionView(recipient: request.recipient, onAllow: { model.allow(request) })
        }
        .onChange(of: scenePhase) { phase in
            // Coming back from iOS Settings, where the keyboard gets turned on.
            if phase == .active { model.refreshKeyboardStatus() }
        }
    }
}

extension View {
    /// Shows Done at the top while a field is being edited, to close the keyboard.
    func doneButton(while isEditing: FocusState<Bool>.Binding) -> some View {
        toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if isEditing.wrappedValue {
                    Button("Done") { isEditing.wrappedValue = false }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

/// Black on white, or white on black in dark mode. The system's prominent style keeps white text on a white button there.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Color(UIColor.systemBackground))
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            // Not Color.primary, which turns see-through on a glass sheet.
            .background(Capsule().fill(Color(UIColor.label)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
    }
}
