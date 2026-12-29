import SwiftUI

/// Was die App zeigt, sobald der Heimweg läuft.
struct UnterwegsView: View {
    @Environment(Modell.self) private var modell

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { zeit in
            if let h = modell.heimweg, let stand = modell.stand(zeit.date) {
                VStack(spacing: 14) {
                    SperrbildView(stand: stand).karte()
                    if stand.geplatzt || h.verbindung.entfaellt {
                        BreiterKnopf(titel: "Neue Verbindung suchen", symbol: "arrow.triangle.2.circlepath") { neu() }.hauptknopf()
                    }
                    Zeitleiste(verbindung: h.verbindung).karte()
                    BreiterKnopf(titel: "Heimweg beenden", symbol: "xmark") { modell.beenden() }.nebenknopf().tint(.red)
                    Text("Du kannst das iPhone sperren. Der Countdown steht auf dem Sperrbildschirm, und zum Aussteigen bekommst du eine Mitteilung.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
        }
    }

    private func neu() {
        modell.beenden()
        Task { await modell.aktualisieren(sofort: true) }
    }
}
