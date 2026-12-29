import SwiftUI

@main
struct AudoraApp: App {
    @State private var app = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(.brandText)
                .onAppear {
                    app.settings.applyAppearance()
                    #if DEBUG
                    DebugLaunch.run(app)
                    #endif
                }
                .onOpenURL { app.open($0) }
        }
        .onChange(of: phase) { _, new in
            // Files can be added or removed from the Files app.
            if new == .active { app.library.refresh() }
        }
    }
}

#if DEBUG
/// Lets the automated tests open a file from disk. Not part of the release app.
enum DebugLaunch {
    @MainActor private static var done = false

    @MainActor static func run(_ app: AppModel) {
        guard !done else { return }
        done = true
        let environment = ProcessInfo.processInfo.environment
        if environment["AUDORA_DARK"] == "1" { app.settings.appearance = .dark }
        if environment["AUDORA_DARK"] == "0" { app.settings.appearance = .light }
        if let path = environment["AUDORA_OPEN"] { app.open(URL(fileURLWithPath: path)) }
        if let path = environment["AUDORA_TRIM"] {
            app.importFiles(.success([URL(fileURLWithPath: path)])) { app.show(.trimmer($0.first)) }
        }
    }
}
#endif
