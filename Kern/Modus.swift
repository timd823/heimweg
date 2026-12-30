import Foundation

/// Womit man unterwegs ist. Bei Fahrrad und E-Scooter zählt auch der Weg zum Bahnhof.
/// Das Rad bleibt dort stehen, den Scooter kann man zusammengeklappt mitnehmen.
enum Modus: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case bahn, rad, scooter, fuss

    var id: String { rawValue }

    var name: String {
        switch self {
        case .bahn: return "Bus & Bahn"
        case .rad: return "Fahrrad"
        case .scooter: return "E-Scooter"
        case .fuss: return "Zu Fuß"
        }
    }

    /// Wie man die Wege ohne Bus und Bahn zurücklegt.
    var weg: Art {
        switch self {
        case .bahn, .fuss: return .fuss
        case .rad: return .rad
        case .scooter: return .scooter
        }
    }

    var faehrt: Bool { weg != .fuss }
}

/// Tempo in km/h, in den Einstellungen änderbar.
struct Tempo: Codable, Hashable, Sendable {
    var rad = 25
    var scooter = 20
    /// Den E-Scooter im Zug mitnehmen und nach dem Aussteigen weiterfahren.
    var mitnehmen = true

    func nimmtMit(_ m: Modus) -> Bool { m == .scooter && mitnehmen }

    /// Meter pro Sekunde, so will es der Fahrplandienst.
    func proSekunde(_ m: Modus) -> Double? {
        switch m {
        case .rad: return Double(rad) / 3.6
        case .scooter: return Double(scooter) / 3.6
        default: return nil
        }
    }
}

extension Tempo {
    /// Ältere Fassungen haben noch nicht alles gespeichert.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        rad = try c.decodeIfPresent(Int.self, forKey: .rad) ?? rad
        scooter = try c.decodeIfPresent(Int.self, forKey: .scooter) ?? scooter
        mitnehmen = try c.decodeIfPresent(Bool.self, forKey: .mitnehmen) ?? mitnehmen
    }
}

/// Wohin es geht: nach Hause, zu einem Bahnhof oder an einen anderen Ort.
struct Ziel: Codable, Hashable, Sendable {
    var name: String
    var adresse: String
    var ort: Punkt
    var bahnhof: Bool?

    /// Ein Bahnhof ist groß, da ist man schon am Eingang angekommen.
    var naehe: Double { bahnhof == true ? 200 : Auswahl.daheim }
}
