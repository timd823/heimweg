import SwiftUI

@main
struct HeimwegApp: App {
    @State private var modell = Modell.geteilt

    var body: some Scene {
        WindowGroup {
            StartView()
                .environment(modell)
        }
    }
}

private struct StartView: View {
    @Environment(Modell.self) private var modell
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if modell.zuhause == nil {
                WillkommenView().transition(.opacity)
            } else {
                HauptView().transition(.opacity)
            }
        }
        .animation(.smooth, value: modell.zuhause == nil)
        .task(id: phase) {
            // Nur solange die App offen ist. Unterwegs kümmert sich das Modell selbst.
            guard phase == .active else {
                if phase == .background { modell.standort.aus() }
                return
            }
            if Demo.szene != nil { return Demo.starten(modell) }
            modell.standort.an()
            while !Task.isCancelled {
                await modell.aktualisieren()
                try? await Task.sleep(for: .seconds(10))
            }
        }
        .onChange(of: modell.standort.ort) { alt, _ in
            if alt == nil { Task { await modell.aktualisieren() } }
        }
    }
}
