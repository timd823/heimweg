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
        case .rad: return "bicycle"
        case .scooter: return "scooter"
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
        case .rad, .scooter: return .blue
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
        case .losgehen, .zurHaltestelle, .heimgehen: return eigen.symbol
        case .fahren: return linie?.art.symbol ?? "tram.fill"
        case .umsteigen: return "arrow.triangle.swap"
        case .angekommen: return zielSymbol
        }
    }

    var zielSymbol: String { ziel == nil ? "house.fill" : "mappin.circle.fill" }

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

extension Modus {
    var symbol: String { self == .bahn ? "tram.fill" : weg.symbol }
}

extension Ziel {
    var symbol: String { bahnhof == true ? "tram.fill" : "mappin" }
}

/// Das Andreaskreuz, wie es am Bahnübergang steht.
struct Andreaskreuz: View {
    var groesse: CGFloat = 18

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { seite in
                Capsule().fill(.white)
                    .overlay(HStack(spacing: groesse * 0.5) { ForEach(0..<2, id: \.self) { _ in Rectangle().fill(.red).frame(width: groesse * 0.3) } })
                    .clipShape(.capsule)
                    .overlay(Capsule().strokeBorder(.black.opacity(0.35), lineWidth: 0.75))
                    .frame(width: groesse * 1.15, height: groesse * 0.27)
                    .rotationEffect(.degrees(38 * seite))
            }
        }
        .frame(width: groesse * 1.1, height: groesse)
        // Als fertiges Bild, sonst färbt das Glas darunter die Farben um.
        .drawingGroup()
        .accessibilityHidden(true)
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
