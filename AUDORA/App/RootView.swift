import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        @Bindable var player = app.player
        TabView(selection: $app.tab) {
            NavigationStack(path: $app.path) {
                HomeView()
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case .video(let item): VideoConverterView(item: item)
                        case .audio(let item): AudioConverterView(item: item)
                        case .trimmer(let item): AudioTrimmerView(item: item)
                        case .batch: BatchView()
                        }
                    }
            }
            .tabItem { Label("Home", systemImage: "house") }
            .tag(AppTab.home)

            NavigationStack { ConversionsView().miniPlayer() }
                .tabItem { Label("Conversions", systemImage: "arrow.left.arrow.right") }
                .badge(app.queue.active.count)
                .tag(AppTab.conversions)

            NavigationStack { FileLibraryView().miniPlayer() }
                .tabItem { Label("Files", systemImage: "folder") }
                .tag(AppTab.files)

            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
                .tag(AppTab.settings)
        }
        .overlay { if app.isImporting { ImportingOverlay() } }
        .sheet(item: $app.shownJob) { JobSheet(job: $0) }
        .sheet(isPresented: $app.showsPlayer) { PlayerView() }
        .problemAlert($app.problem)
        .problemAlert($player.problem)
    }
}

private struct ImportingOverlay: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text("Opening file").font(.headline)
                Button("Cancel") { app.cancelImport() }.frame(minHeight: 44)
            }
            .padding(24)
            .frame(minWidth: 200)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 24))
        }
        .accessibilityAddTraits(.isModal)
    }
}
