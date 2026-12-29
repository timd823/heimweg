import SwiftUI

extension Color {
    init?(hex: String?) {
        guard let hex, let z = UInt32(hex, radix: 16) else { return nil }
        self.init(red: Double(z >> 16 & 0xff) / 255, green: Double(z >> 8 & 0xff) / 255, blue: Double(z & 0xff) / 255)
    }
}

extension Art {
    var symbol: String {
        switch self {
        case .fuss: return "figure.walk"
        case .sbahn, .zug, .sonst: return "tram.fill"
        case .ubahn: return "tram.fill.tunnel"
        case .tram: return "lightrail.fill"
        case .bus: return "bus.fill"
        case .fernzug: return "train.side.front.car"
        case .faehre: return "ferry.fill"
        }
    }

    /// Falls der Verkehrsbetrieb keine eigene Farbe nennt: die in Deutschland üblichen.
    var farbe: Color {
        switch self {
        case .fuss: return .secondary
        case .sbahn: return Color(red: 0.0, green: 0.52, blue: 0.29)
        case .ubahn: return Color(red: 0.0, green: 0.32, blue: 0.68)
        case .tram: return Color(red: 0.80, green: 0.04, blue: 0.13)
        case .bus: return Color(red: 0.58, green: 0.15, blue: 0.47)
        case .faehre: return Color(red: 0.0, green: 0.50, blue: 0.73)
        case .zug, .fernzug, .sonst: return Color(red: 0.35, green: 0.37, blue: 0.42)
        }
    }
}

extension Linie {
    var flaeche: Color { Color(hex: farbe) ?? art.farbe }
    /// Ohne eigene Schriftfarbe entscheidet die Helligkeit der Fläche.
    var text: Color {
        if let s = Color(hex: schrift), schrift != farbe { return s }
        guard let farbe, let z = UInt32(farbe, radix: 16) else { return .white }
        let hell = 0.299 * Double(z >> 16 & 0xff) + 0.587 * Double(z >> 8 & 0xff) + 0.114 * Double(z & 0xff)
        return hell > 165 ? .black : .white
    }
}

extension Fahrtstand {
    var symbol: String {
        switch phase {
        case .losgehen, .zurHaltestelle, .heimgehen: return "figure.walk"
        case .fahren: return linie?.art.symbol ?? "tram.fill"
        case .umsteigen: return "arrow.triangle.swap"
        case .angekommen: return "house.fill"
        }
    }

    var farbe: Color {
        if geplatzt { return .red }
        switch phase {
        case .losgehen, .zurHaltestelle: return .orange
        case .fahren: return .blue
        case .umsteigen: return .orange
        case .heimgehen, .angekommen: return .green
        }
    }
}

/// Das Schild einer Linie, wie an der Haltestelle.
struct LinienSchild: View {
    let linie: Linie
    var schrift: Font = .subheadline

    var body: some View {
        Text(linie.name)
            .font(schrift.weight(.bold))
            .fontDesign(.rounded)
            .lineLimit(1)
            .foregroundStyle(linie.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(linie.flaeche, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .accessibilityLabel("Linie \(linie.name)")
    }
}

/// Zählt ohne Zutun der App herunter, auch auf dem Sperrbildschirm.
struct Countdown: View {
    let stand: Fahrtstand

    var body: some View {
        Text(timerInterval: min(stand.von, stand.bis)...stand.bis, countsDown: true)
            .monospacedDigit()
    }
}
