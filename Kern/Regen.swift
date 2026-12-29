import Foundation

/// Regen an einem Ort für die nächsten zwei Stunden, aus dem Radar des Deutschen Wetterdienstes.
/// Doku: https://brightsky.dev/docs/
struct Regen: Codable, Hashable, Sendable {
    struct Wert: Codable, Hashable, Sendable {
        var zeit: Date
        /// Millimeter pro Stunde
        var menge: Double
    }

    enum Aussicht: Hashable, Sendable {
        case trocken
        case kommt(Date)
        case endet(Date)
        case bleibt
    }

    var werte: [Wert]

    /// Darunter ist es Radarrauschen oder ein paar Tropfen.
    static let nass = 0.3
    static let schritt: TimeInterval = 300

    static func adresse(_ p: Punkt, ab: Date) -> URL {
        var c = URLComponents(string: "https://api.brightsky.dev/radar")!
        let posix = Locale(identifier: "en_US_POSIX")
        c.queryItems = [
            // Zwei Stellen sind etwa ein Kilometer, feiner ist das Radar nicht.
            URLQueryItem(name: "lat", value: String(format: "%.2f", locale: posix, p.lat)),
            URLQueryItem(name: "lon", value: String(format: "%.2f", locale: posix, p.lon)),
            URLQueryItem(name: "distance", value: "1000"),
            URLQueryItem(name: "format", value: "plain"),
            URLQueryItem(name: "date", value: Zeit.schreiben(ab.addingTimeInterval(-schritt))),
            URLQueryItem(name: "last_date", value: Zeit.schreiben(ab.addingTimeInterval(2 * 3600))),
        ]
        return c.url!
    }

    static func lesen(_ daten: Data) throws -> Regen {
        struct Bild: Decodable { let timestamp: String; let precipitation_5: [[Int?]] }
        struct Antwort: Decodable { let radar: [Bild] }
        let bilder = try JSONDecoder().decode(Antwort.self, from: daten).radar
        return Regen(werte: bilder.compactMap { b in
            let felder = b.precipitation_5.joined().compactMap { $0 }.filter { $0 >= 0 }
            guard let zeit = Zeit.lesen(b.timestamp), !felder.isEmpty else { return nil }
            // Das Radar zählt Hundertstel Millimeter in fünf Minuten.
            return Wert(zeit: zeit, menge: Double(felder.reduce(0, +)) / Double(felder.count) * 0.01 * 12)
        }.sorted { $0.zeit < $1.zeit })
    }

    /// Ab dem laufenden Fünf-Minuten-Schritt.
    func ab(_ jetzt: Date) -> [Wert] { werte.filter { $0.zeit > jetzt.addingTimeInterval(-Regen.schritt) } }

    func aussicht(_ jetzt: Date) -> Aussicht? {
        let kommend = ab(jetzt)
        guard let erster = kommend.first else { return nil }
        if erster.menge >= Regen.nass {
            // Eine einzelne trockene Lücke ist noch kein Ende.
            for (i, w) in kommend.enumerated() where w.menge < Regen.nass {
                if i + 1 >= kommend.count || kommend[i + 1].menge < Regen.nass { return .endet(w.zeit) }
            }
            return .bleibt
        }
        return kommend.first { $0.menge >= Regen.nass }.map { .kommt($0.zeit) } ?? .trocken
    }

    /// Stärkster Regen in einem Zeitraum, etwa während eines Fußwegs.
    func staerke(von: Date, bis: Date) -> Double {
        werte.filter { $0.zeit > von.addingTimeInterval(-Regen.schritt) && $0.zeit < bis }.map(\.menge).max() ?? 0
    }

    /// Wird man auf einem der Fußwege nass? Am Anfang zählt der Regen hier, am Ende der zu Hause.
    static func schirm(_ v: Verbindung, hier: Regen?, daheim: Regen?) -> Bool {
        let erste = v.abschnitte.firstIndex(where: \.istFahrt) ?? v.abschnitte.count
        return v.abschnitte.enumerated().contains { i, a in
            guard !a.istFahrt, a.dauer >= 60 else { return false }
            return ((i < erste ? hier : daheim)?.staerke(von: a.start, bis: a.ende) ?? 0) >= nass
        }
    }
}
