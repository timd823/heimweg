import Foundation

/// Fragt Transitous (MOTIS) und übersetzt die Antwort. Doku: https://transitous.org/api/
enum Fahrplan {
    static let basis = "https://api.transitous.org"

    struct Antwort: Sendable {
        var verbindungen: [Verbindung]
        var zuFuss: Verbindung?
    }

    /// Die nächsten Verbindungen ab jetzt.
    static func naechste(von: Punkt, nach: Punkt, ab: Date) -> URL {
        adresse("/api/v6/plan", strecke(von, nach) + [("time", Zeit.schreiben(ab)), ("numItineraries", "6"), ("maxItineraries", "10")])
    }

    /// Die spätesten Verbindungen, die bis zu einer Uhrzeit ankommen.
    static func spaeteste(von: Punkt, nach: Punkt, bis: Date) -> URL {
        adresse("/api/v6/plan", strecke(von, nach) + [
            ("time", Zeit.schreiben(bis)), ("arriveBy", "true"), ("numItineraries", "8"), ("maxItineraries", "12"), ("detailedLegs", "false"),
        ])
    }

    /// Dieselbe Verbindung mit frischen Zeiten, viel sparsamer als eine neue Suche.
    static func auffrischen(_ id: String) -> URL {
        adresse("/api/v6/refresh-itinerary", [("itineraryId", id), ("language", "de")])
    }

    static func lesen(_ daten: Data) throws -> Antwort {
        let roh = try JSONDecoder().decode(Roh.Plan.self, from: daten)
        let fuss = (roh.direct ?? []).compactMap(\.wert).filter { $0.legs.allSatisfy { $0.mode == "WALK" } }
        return Antwort(verbindungen: roh.itineraries.compactMap(\.wert).compactMap(verbindung),
                       zuFuss: fuss.compactMap(verbindung).min { $0.dauer < $1.dauer })
    }

    static func eineLesen(_ daten: Data) throws -> Verbindung? {
        verbindung(try JSONDecoder().decode(Roh.Reise.self, from: daten))
    }

    // MARK: Übersetzen

    private static func strecke(_ von: Punkt, _ nach: Punkt) -> [(String, String)] {
        [("fromPlace", ort(von)), ("toPlace", ort(nach)), ("maxPreTransitTime", "1500"), ("maxPostTransitTime", "1500"), ("language", "de")]
    }

    /// Fünf Stellen sind etwa ein Meter, genauer muss es niemand wissen.
    private static func ort(_ p: Punkt) -> String {
        String(format: "%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), p.lat, p.lon)
    }

    private static func adresse(_ pfad: String, _ felder: [(String, String)]) -> URL {
        var c = URLComponents(string: basis + pfad)!
        c.queryItems = felder.map { URLQueryItem(name: $0.0, value: $0.1) }
        // Ein Plus gilt in Adressen als Leerzeichen, in der Kennung einer Verbindung kann es aber vorkommen.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!
    }

    private static func verbindung(_ r: Roh.Reise) -> Verbindung? {
        let teile = r.legs.compactMap(abschnitt)
        // Fehlt ein Stück, stimmt die ganze Verbindung nicht.
        guard !teile.isEmpty, teile.count == r.legs.count else { return nil }
        return Verbindung(id: r.id ?? r.startTime, abschnitte: teile, umstiege: r.transfers ?? max(0, teile.filter(\.istFahrt).count - 1))
    }

    private static func abschnitt(_ l: Roh.Stueck) -> Abschnitt? {
        guard let start = Zeit.lesen(l.startTime), let ende = Zeit.lesen(l.endTime) else { return nil }
        let art = art(l.mode)
        let von = halt(l.from, art, zeit: start, geplant: l.scheduledStartTime), nach = halt(l.to, art, zeit: ende, geplant: l.scheduledEndTime)
        var linie: Linie?
        if art != .fuss {
            linie = Linie(name: name(l, art), art: art, farbe: farbe(l.routeColor), schrift: farbe(l.routeTextColor))
        }
        return Abschnitt(
            art: art, linie: linie, richtung: l.headsign, von: von, nach: nach,
            echtzeit: l.realTime ?? false, entfaellt: l.cancelled ?? false, meter: l.distance,
            zwischenhalte: (l.intermediateStops ?? []).compactMap { h in
                guard let z = (h.arrival ?? h.departure).flatMap(Zeit.lesen) else { return nil }
                return halt(h, art, zeit: z, geplant: h.scheduledArrival ?? h.scheduledDeparture)
            },
            weg: l.legGeometry.map { Strecke.entpacken($0.points, stellen: $0.precision ?? 6) } ?? [],
            hinweise: (l.alerts ?? []).compactMap(\.headerText).filter { !$0.isEmpty }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
    }

    private static func halt(_ p: Roh.Ort, _ art: Art, zeit: Date, geplant: String?) -> Halt {
        let gleis = p.track ?? p.scheduledTrack
        return Halt(name: haltName(p.name), ort: Punkt(lat: p.lat, lon: p.lon), gleis: gleis.flatMap { steig($0, art) },
                    gleisNeu: p.scheduledTrack != nil && gleis != p.scheduledTrack,
                    zeit: zeit, geplant: geplant.flatMap(Zeit.lesen) ?? zeit, entfaellt: p.cancelled ?? false)
    }

    /// "S+U Alexanderplatz Bhf (Berlin)" und "U Alexanderplatz (Berlin) [Tram]": In der Stadt weiß man, in welcher Stadt man ist.
    /// Andere Klammern bleiben, sonst würde aus Frankfurt (Oder) Frankfurt.
    private static func haltName(_ n: String) -> String {
        let kurz = n.replacingOccurrences(of: #"\s*\[[^\]]*\]$"#, with: "", options: .regularExpression).replacingOccurrences(of: #"\s*\(Berlin\)$"#, with: "", options: .regularExpression)
        return kurz.isEmpty ? n : kurz
    }

    /// Aus "8", "Gl. 8" und "Pos. 10" wird "Gleis 8" und "Steig 10".
    private static func steig(_ roh: String, _ art: Art) -> String? {
        let kurz = roh.replacingOccurrences(of: #"^(Gleis|Gl\.|Pos\.|Steig|Bussteig|Bstg\.?|Bahnsteig)\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        guard !kurz.isEmpty else { return nil }
        return ([.bus, .tram, .faehre].contains(art) ? "Steig " : "Gleis ") + kurz
    }

    private static func name(_ l: Roh.Stueck, _ art: Art) -> String {
        for n in [l.displayName, l.routeShortName, l.tripShortName, l.routeLongName] {
            // Hinter Regionalzügen steht die Zugnummer: "RE7 (3742)".
            if let n = n?.replacingOccurrences(of: #"\s*\(\d+\)$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces), !n.isEmpty { return n }
        }
        switch art {
        case .bus: return "Bus"
        case .tram: return "Tram"
        case .faehre: return "Fähre"
        default: return "Zug"
        }
    }

    /// Manche Betriebe liefern Weiß auf Weiß oder gar keine Farbe, dann nimmt die App ihre eigene.
    private static func farbe(_ text: String?) -> String? {
        guard let t = text?.replacingOccurrences(of: "#", with: "").uppercased(), t.count == 6, UInt32(t, radix: 16) != nil else { return nil }
        return t
    }

    private static func art(_ m: String) -> Art {
        switch m {
        case "WALK": return .fuss
        case "SUBURBAN": return .sbahn
        case "SUBWAY", "METRO": return .ubahn
        case "TRAM", "CABLE_CAR", "FUNICULAR": return .tram
        case "BUS", "COACH", "ODM", "RIDE_SHARING", "FLEX": return .bus
        case "HIGHSPEED_RAIL", "LONG_DISTANCE", "NIGHT_RAIL": return .fernzug
        case "RAIL", "REGIONAL_RAIL", "REGIONAL_FAST_RAIL": return .zug
        case "FERRY": return .faehre
        default: return .sonst
        }
    }

    // MARK: Rohdaten

    private enum Roh {
        /// Eine unlesbare Verbindung soll nicht alle anderen mitreißen.
        struct Nachsichtig<T: Decodable>: Decodable {
            let wert: T?
            init(from d: Decoder) throws { wert = try? T(from: d) }
        }
        struct Plan: Decodable { let itineraries: [Nachsichtig<Reise>]; let direct: [Nachsichtig<Reise>]? }
        struct Reise: Decodable { let id: String?; let startTime: String; let transfers: Int?; let legs: [Stueck] }
        struct Stueck: Decodable {
            let mode: String, startTime: String, endTime: String
            let scheduledStartTime: String?, scheduledEndTime: String?
            let from: Ort, to: Ort
            let realTime: Bool?, cancelled: Bool?, distance: Double?
            let headsign: String?, displayName: String?, routeShortName: String?, routeLongName: String?, tripShortName: String?
            let routeColor: String?, routeTextColor: String?
            let intermediateStops: [Ort]?, legGeometry: Form?, alerts: [Hinweis]?
        }
        struct Ort: Decodable {
            let name: String, lat: Double, lon: Double
            let track: String?, scheduledTrack: String?, cancelled: Bool?
            let arrival: String?, departure: String?, scheduledArrival: String?, scheduledDeparture: String?
        }
        struct Form: Decodable { let points: String; let precision: Int? }
        struct Hinweis: Decodable { let headerText: String? }
    }
}
