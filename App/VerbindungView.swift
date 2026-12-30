import SwiftUI

/// Alle Einzelheiten einer Verbindung.
struct VerbindungView: View {
    @Environment(Modell.self) private var modell
    let verbindung: Verbindung
    let gestartet: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Zeit.uhr(verbindung.start)) – \(Zeit.uhr(verbindung.ende))").font(.title.bold()).fontDesign(.rounded).monospacedDigit()
                        Text(uebersicht).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if let f = verbindung.ersteFahrt { Puenktlichkeit(fahrt: f) }
                }
                Zeitleiste(verbindung: verbindung, ziel: modell.anderes).karte()
                if verbindung.mitScooter { MitnahmeHinweis() }
                if let s = verbindung.schranken { SchrankenKarte(plan: s) }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 90)
        }
        .navigationTitle("Verbindung")
        .navigationBarTitleDisplayMode(.inline)
        .durchsichtig()
        .safeAreaInset(edge: .bottom) {
            if modell.heimweg == nil {
                BreiterKnopf(titel: modell.nachHause ? "Heimweg starten" : "Route starten", symbol: "location.fill") {
                    modell.losgehen(verbindung)
                    gestartet()
                }
                .hauptknopf()
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
            }
        }
    }

    private var uebersicht: String {
        if verbindung.ersteFahrt == nil { return Zeit.dauer(verbindung.dauer) + " · ohne Bus und Bahn" }
        let n = verbindung.umstiege
        return Zeit.dauer(verbindung.dauer) + " · " + (n == 0 ? "ohne Umstieg" : n == 1 ? "1 Umstieg" : "\(n) Umstiege")
    }
}

struct Zeitleiste: View {
    let verbindung: Verbindung
    var ziel: Ziel?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(verbindung.abschnitte.enumerated()), id: \.offset) { _, a in
                if a.istFahrt {
                    FahrtStueck(fahrt: a)
                } else if a.dauer >= 60 || (a.meter ?? 0) >= 50 {
                    FussStueck(weg: a)
                }
            }
            HStack(spacing: 12) {
                Text(Zeit.uhr(verbindung.ende)).font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 46, alignment: .leading)
                Image(systemName: ziel?.symbol ?? "house.fill").foregroundStyle(ziel == nil ? .green : .blue).frame(width: 18)
                Text(ziel?.name ?? "Zu Hause").font(.headline)
            }
            .padding(.top, 4)
        }
    }
}

private struct FussStueck: View {
    let weg: Abschnitt

    var body: some View {
        HStack(spacing: 12) {
            Text(Zeit.uhr(weg.start)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().frame(width: 46, alignment: .leading)
            VStack(spacing: 5) { ForEach(0..<4, id: \.self) { _ in Circle().fill(.tertiary).frame(width: 4, height: 4) } }.frame(width: 18)
            Label(text, systemImage: weg.art.symbol).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private var text: String {
        Zeit.dauer(weg.dauer) + (weg.meter.map { " · " + Strecke.laenge($0) } ?? "")
    }
}

private struct FahrtStueck: View {
    let fahrt: Abschnitt
    @State private var offen = false

    var body: some View {
        let farbe = fahrt.linie?.flaeche ?? .blue
        VStack(alignment: .leading, spacing: 0) {
            halt(fahrt.von, fett: true)
            HStack(alignment: .top, spacing: 12) {
                Color.clear.frame(width: 46, height: 1)
                Color.clear.frame(width: 18, height: 1)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        if let l = fahrt.linie { LinienSchild(linie: l) }
                        if let r = fahrt.richtung { Text(r).font(.subheadline).lineLimit(1) }
                    }
                    if fahrt.entfaellt { hinweis("Fällt aus") }
                    ForEach(fahrt.hinweise.prefix(3), id: \.self) { hinweis($0) }
                    if fahrt.zwischenhalte.isEmpty {
                        Text("Nächster Halt aussteigen, \(Zeit.dauer(fahrt.dauer))").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Button { withAnimation(.smooth) { offen.toggle() } } label: {
                            HStack(spacing: 4) {
                                Text("\(fahrt.zwischenhalte.count + 1) Halte, \(Zeit.dauer(fahrt.dauer))")
                                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).rotationEffect(.degrees(offen ? 180 : 0))
                            }
                            .font(.subheadline).foregroundStyle(.secondary).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 10)
            }
            if offen {
                ForEach(Array(fahrt.zwischenhalte.enumerated()), id: \.offset) { _, h in
                    HStack(spacing: 12) {
                        Text(Zeit.uhr(h.zeit)).font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 46, alignment: .leading)
                        Circle().fill(.white).frame(width: 6, height: 6).frame(width: 18)
                        Text(h.name).font(.subheadline).foregroundStyle(.secondary).strikethrough(h.entfaellt)
                    }
                    .padding(.vertical, 5)
                }
                .padding(.bottom, 4)
            }
            halt(fahrt.nach, fett: true)
        }
        .background(alignment: .leading) {
            // Die farbige Linie liegt hinter den Punkten: 46 Uhrzeit, 12 Abstand, 18 Spalte.
            Capsule().fill(farbe).frame(width: 8).padding(.leading, 46 + 12 + 5).padding(.vertical, 5)
        }
        .padding(.vertical, 4)
    }

    private func halt(_ h: Halt, fett: Bool) -> some View {
        let spaet = Int((h.zeit.timeIntervalSince(h.geplant) / 60).rounded())
        return HStack(alignment: .center, spacing: 12) {
            Text(Zeit.uhr(h.zeit)).font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(fahrt.echtzeit ? (spaet > 0 ? Color.red : .green) : .primary)
                .frame(width: 46, alignment: .leading)
            Circle().fill(.white).frame(width: 8, height: 8).frame(width: 18)
            Text(h.name).font(.headline).lineLimit(2)
            Spacer(minLength: 0)
            if let g = h.gleis {
                Text(g).font(.caption.weight(.semibold)).foregroundStyle(h.gleisNeu ? Color.red : .secondary).lineLimit(1)
            }
        }
    }

    private func hinweis(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange).lineLimit(3)
    }
}
