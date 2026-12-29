import Foundation

enum Art: String, Codable, Hashable, Sendable {
    case fuss, sbahn, ubahn, tram, bus, zug, fernzug, faehre, sonst
}

struct Halt: Codable, Hashable, Sendable {
    var name: String
    var ort: Punkt
    /// Fertig zum Anzeigen: "Gleis 3" oder "Steig C"
    var gleis: String?
    /// Das Gleis weicht vom Fahrplan ab.
    var gleisNeu = false
    var zeit: Date
    var geplant: Date
    var entfaellt = false
}

/// Das Schild einer Linie: Name und Farben des Verkehrsbetriebs, falls bekannt.
struct Linie: Codable, Hashable, Sendable {
    var name: String
    var art: Art
    var farbe: String?
    var schrift: String?
}

/// Ein Stück der Reise: ein Fußweg oder eine Fahrt.
struct Abschnitt: Codable, Hashable, Sendable {
    var art: Art
    var linie: Linie?
    var richtung: String?
    var von: Halt
    var nach: Halt
    var echtzeit = false
    var entfaellt = false
    var meter: Double?
    var zwischenhalte: [Halt] = []
    var weg: [Punkt] = []
    var hinweise: [String] = []

    var start: Date { von.zeit }
    var ende: Date { nach.zeit }
    var dauer: TimeInterval { ende.timeIntervalSince(start) }
    var istFahrt: Bool { art != .fuss }
    /// Verspätung der Abfahrt in Minuten.
    var verspaetung: Int { Int((von.zeit.timeIntervalSince(von.geplant) / 60).rounded()) }
}

struct Verbindung: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var abschnitte: [Abschnitt]
    var umstiege: Int

    var fahrten: [Abschnitt] { abschnitte.filter(\.istFahrt) }
    var ersteFahrt: Abschnitt? { abschnitte.first(where: \.istFahrt) }
    var start: Date { abschnitte.first?.start ?? .distantPast }
    var ende: Date { abschnitte.last?.ende ?? .distantPast }
    var dauer: TimeInterval { ende.timeIntervalSince(start) }
    var entfaellt: Bool { abschnitte.contains { $0.entfaellt || $0.istFahrt && ($0.von.entfaellt || $0.nach.entfaellt) } }
    var echtzeit: Bool { fahrten.contains(where: \.echtzeit) }

    /// Fußweg bis zur ersten Abfahrt.
    var anlauf: TimeInterval {
        abschnitte.prefix { !$0.istFahrt }.reduce(0) { $0 + $1.dauer }
    }

    /// Wann man spätestens losmuss. Der Puffer ist Reserve, damit man nicht rennt.
    func losgehen(puffer: Int = 0) -> Date {
        guard let f = ersteFahrt else { return start }
        return f.start.addingTimeInterval(-anlauf - Double(puffer * 60))
    }

    /// Der erste Umstieg, der nach den aktuellen Zeiten nicht mehr klappt.
    var geplatzterUmstieg: Abschnitt? {
        var bereit: Date?
        for a in abschnitte {
            if a.istFahrt {
                if let b = bereit, a.start < b { return a }
                bereit = a.ende
            } else if let b = bereit {
                bereit = b.addingTimeInterval(a.dauer)
            }
        }
        return nil
    }
}
