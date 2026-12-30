import Foundation

enum Art: String, Codable, Hashable, Sendable {
    case fuss, rad, scooter, sbahn, ubahn, tram, bus, zug, fernzug, faehre, sonst

    /// Aus eigener Kraft oder mit eigenem Akku, also ohne Fahrplan.
    var eigen: Bool { self == .fuss || self == .rad || self == .scooter }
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
    var istFahrt: Bool { !art.eigen }
    /// Verspätung der Abfahrt in Minuten.
    var verspaetung: Int { Int((von.zeit.timeIntervalSince(von.geplant) / 60).rounded()) }
}

struct Verbindung: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var abschnitte: [Abschnitt]
    var umstiege: Int
    /// Nur wenn auf dem Weg Bahnübergänge liegen.
    var schranken: Schrankenplan?

    var fahrten: [Abschnitt] { abschnitte.filter(\.istFahrt) }
    var ersteFahrt: Abschnitt? { abschnitte.first(where: \.istFahrt) }
    var start: Date { abschnitte.first?.start ?? .distantPast }
    var ende: Date { abschnitte.last?.ende ?? .distantPast }
    var dauer: TimeInterval { ende.timeIntervalSince(start) }
    var entfaellt: Bool { abschnitte.contains { $0.entfaellt || $0.istFahrt && ($0.von.entfaellt || $0.nach.entfaellt) } }
    var echtzeit: Bool { fahrten.contains(where: \.echtzeit) }

    /// Der Scooter fährt in der Bahn mit, weil es danach mit ihm weitergeht.
    var mitScooter: Bool { ersteFahrt != nil && abschnitte.last?.art == .scooter }

    /// Weg bis zur ersten Abfahrt.
    var anlauf: TimeInterval {
        abschnitte.prefix { !$0.istFahrt }.reduce(0) { $0 + $1.dauer }
    }

    /// Wann man losgehen soll. Der Puffer ist Reserve, damit man nicht rennt. Offene Schranken sind eingeplant.
    func losgehen(puffer: Int = 0) -> Date {
        guard let f = ersteFahrt else { return start }
        return f.start.addingTimeInterval(-anlauf - Double(puffer * 60) - (schranken?.frueher ?? 0))
    }

    /// Danach ist die Bahn weg, ohne jede Reserve gerechnet.
    var spaetestens: Date { ersteFahrt.map { $0.start.addingTimeInterval(-anlauf) } ?? start }

    /// Derselbe Weg zu einer anderen Zeit. Nur für Wege ohne Fahrplan.
    func verlegt(auf neu: Date, laenger: TimeInterval = 0) -> Verbindung {
        var v = self
        let um = neu.timeIntervalSince(start)
        for i in v.abschnitte.indices {
            v.abschnitte[i].von.zeit.addTimeInterval(um)
            v.abschnitte[i].nach.zeit.addTimeInterval(um)
            v.abschnitte[i].von.geplant = v.abschnitte[i].von.zeit
            v.abschnitte[i].nach.geplant = v.abschnitte[i].nach.zeit
        }
        if let letzter = v.abschnitte.indices.last {
            v.abschnitte[letzter].nach.zeit.addTimeInterval(laenger)
            v.abschnitte[letzter].nach.geplant = v.abschnitte[letzter].nach.zeit
        }
        return v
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
