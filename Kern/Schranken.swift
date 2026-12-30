import Foundation

/// Bahnübergänge auf dem Weg und eine Schätzung, wann sie zu sind.
///
/// Echte Schließzeiten veröffentlicht niemand. Die App nimmt die Zugzeiten aus dem Fahrplan, rechnet aus, wann ein Zug
/// am Übergang vorbeikommt, und hält davor und danach Abstand. Güterzüge stehen in keinem Fahrplan.
struct Schranke: Codable, Hashable, Sendable {
    enum Bauart: String, Codable, Hashable, Sendable { case halb, voll, unbekannt }

    var id: Int64
    var ort: Punkt
    var bauart: Bauart
    /// Meist die Straße, etwa "Daglfinger Str."
    var name: String?
    /// Jemand schaut nach, ob der Übergang frei ist, bevor der Zug ein Signal bekommt. Das dauert.
    var ueberwacht: Bool?

    /// Sekunden, die sie vor dem Zug schon zu ist. Einfache Halbschranken schließen erst kurz vorher.
    var vorlauf: TimeInterval { ueberwacht == true ? 180 : bauart == .halb ? 60 : 120 }
}

/// Ein Zug zwischen zwei Halten.
struct Zug: Hashable, Sendable {
    var name: String
    var weg: [Punkt]
    var ab: Date
    var an: Date
    var echtzeit: Bool
}

/// Ein Rechteck auf der Karte.
struct Kasten: Codable, Hashable, Sendable {
    var sued: Double, west: Double, nord: Double, ost: Double

    init?(_ punkte: [Punkt], rand: Double) {
        guard let a = punkte.map(\.lat).min(), let b = punkte.map(\.lon).min(), let c = punkte.map(\.lat).max(), let d = punkte.map(\.lon).max() else { return nil }
        (sued, west, nord, ost) = (a - rand, b - rand, c + rand, d + rand)
    }

    /// Auf etwa einen Kilometer nach außen gerundet: Der Dienst erfährt so nicht den genauen Weg, und das Ergebnis passt länger.
    var grob: Kasten {
        var k = self
        (k.sued, k.west, k.nord, k.ost) = ((sued * 100).rounded(.down) / 100, (west * 100).rounded(.down) / 100, (nord * 100).rounded(.up) / 100, (ost * 100).rounded(.up) / 100)
        return k
    }

    func enthaelt(_ k: Kasten) -> Bool { k.sued >= sued && k.west >= west && k.nord <= nord && k.ost <= ost }
}

/// Was die Schranken für eine Verbindung bedeuten.
struct Schrankenplan: Codable, Hashable, Sendable {
    struct Stelle: Codable, Hashable, Sendable {
        var ort: Punkt
        var name: String?
        /// Wann man dort ankommt.
        var ankunft: Date
        /// Dann ist voraussichtlich zu: um die Ankunft herum, sonst die nächste Schließung danach.
        var zuVon: Date?
        var zuBis: Date?
        var zug: String?
        var offen: Bool
    }

    var stellen: [Stelle]
    /// So viele Sekunden früher geht man los als ohne Schranken.
    var frueher: TimeInterval = 0
    /// So lange steht man voraussichtlich trotzdem davor.
    var warten: TimeInterval = 0
    /// Falsch, wenn für diese Zeit keine Zugzeiten vorlagen.
    var geschaetzt = true
}

enum Schranken {
    /// Eine Minute Luft, falls es sich staut.
    static let reserve: TimeInterval = 60
    /// Ohne Zugzeiten wird eine mittlere Wartezeit eingeplant.
    static let pauschal: TimeInterval = 180

    // MARK: Fragen und lesen

    /// OpenStreetMap über Overpass. Doku: https://wiki.openstreetmap.org/wiki/Overpass_API
    static func adresse(_ k: Kasten) -> URL {
        let feld = String(format: "%.2f,%.2f,%.2f,%.2f", locale: posix, k.sued, k.west, k.nord, k.ost)
        var c = URLComponents(string: "https://overpass-api.de/api/interpreter")!
        c.queryItems = [URLQueryItem(name: "data", value: "[out:json][timeout:15];node[\"railway\"~\"^(level_crossing|crossing)$\"](\(feld));out 500;")]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!
    }

    static func lesen(_ daten: Data) throws -> [Schranke] {
        struct Punktdaten: Decodable { let id: Int64, lat: Double, lon: Double, tags: [String: String]? }
        struct Antwort: Decodable { let elements: [Punktdaten] }
        return try JSONDecoder().decode(Antwort.self, from: daten).elements.compactMap { p in
            let art: Schranke.Bauart
            switch p.tags?["crossing:barrier"] {
            case "no": return nil
            case "half": art = .halb
            case nil:
                // Bei Fußgängerübergängen ohne Angabe ist fast nie eine Schranke, bei Straßen oft.
                guard p.tags?["railway"] == "level_crossing" else { return nil }
                art = .unbekannt
            default: art = .voll
            }
            return Schranke(id: p.id, ort: Punkt(lat: p.lat, lon: p.lon), bauart: art, name: name(p.tags?["name"] ?? p.tags?["railway:ref"]),
                            ueberwacht: ["camera", "attendant", "yes"].contains(p.tags?["crossing:supervision"] ?? "") ? true : nil)
        }
    }

    /// Aus "BÜ Thomas-Hauser-Straße" wird "Thomas-Hauser-Straße". Reine Nummern sagen einem nichts.
    private static func name(_ roh: String?) -> String? {
        guard let n = roh?.replacingOccurrences(of: #"^(BÜ|Bü|Bahnübergang)\s+"#, with: "", options: .regularExpression), n.filter(\.isLetter).count >= 4 else { return nil }
        return n
    }

    /// Alle Züge, die in einem Zeitraum durch das Rechteck fahren.
    static func zuegeAdresse(_ k: Kasten, von: Date, bis: Date) -> URL {
        func ecke(_ a: Double, _ b: Double) -> String { String(format: "%.4f,%.4f", locale: posix, a, b) }
        var c = URLComponents(string: Fahrplan.basis + "/api/v6/map/trips")!
        c.queryItems = [
            // Bei Stufe 8 kommen alle Züge und S-Bahnen, aber keine Busse.
            URLQueryItem(name: "zoom", value: "8"), URLQueryItem(name: "min", value: ecke(k.sued, k.west)), URLQueryItem(name: "max", value: ecke(k.nord, k.ost)),
            URLQueryItem(name: "startTime", value: Zeit.schreiben(von)), URLQueryItem(name: "endTime", value: Zeit.schreiben(bis)), URLQueryItem(name: "precision", value: "5"),
        ]
        return c.url!
    }

    static func zuegeLesen(_ daten: Data) throws -> [Zug] {
        struct Fahrtname: Decodable { let displayName: String? }
        struct Stueck: Decodable { let trips: [Fahrtname], mode: String, departure: String, arrival: String, realTime: Bool?, polyline: String }
        // U-Bahnen und Trams haben fast nie Schranken, Fernbusse schickt der Dienst ungefragt mit.
        let zugarten: Set = ["SUBURBAN", "RAIL", "REGIONAL_RAIL", "REGIONAL_FAST_RAIL", "LONG_DISTANCE", "HIGHSPEED_RAIL", "NIGHT_RAIL"]
        return try JSONDecoder().decode([Stueck].self, from: daten).compactMap { s in
            guard zugarten.contains(s.mode), let ab = Zeit.lesen(s.departure), let an = Zeit.lesen(s.arrival), an >= ab else { return nil }
            return Zug(name: s.trips.first?.displayName.map(Fahrplan.ohneZugnummer) ?? "Zug", weg: Strecke.entpacken(s.polyline, stellen: 5), ab: ab, an: an, echtzeit: s.realTime ?? false)
        }
    }

    private static let posix = Locale(identifier: "en_US_POSIX")

    // MARK: Lage

    /// Ein Übergang auf dem Weg, mit dem Anteil der Strecke bis dahin.
    struct Querung: Hashable, Sendable {
        var schranke: Schranke
        var anteil: Double
    }

    struct Sperre: Hashable, Sendable {
        var von: Date
        var bis: Date
        var zug: String
    }

    /// Bahnübergänge, über die ein Weg wirklich führt, der Reihe nach.
    static func aufWeg(_ weg: [Punkt], _ schranken: [Schranke], zuege: [Zug] = []) -> [Querung] {
        guard weg.count > 1 else { return [] }
        let laenge = zip(weg, weg.dropFirst()).reduce(0) { $0 + $1.0.meter(bis: $1.1) }
        guard laenge > 0 else { return [] }
        let treffer: [(s: Schranke, meter: Double)] = schranken.compactMap { s in
            guard let n = Strecke.naechster(s.ort, auf: weg), n.abstand <= 15 else { return nil }
            // Wer vor den Gleisen abbiegt, kommt nah heran, muss aber nicht hinüber.
            let nahe = zuege.filter { Strecke.naechster(s.ort, auf: $0.weg).map { $0.abstand <= gleisnah } ?? false }
            guard nahe.isEmpty || nahe.contains(where: { Strecke.kreuzen(weg, $0.weg, nahe: s.ort, umkreis: 80) }) else { return nil }
            return (s, n.meter)
        }.sorted { $0.meter < $1.meter }
        var liste: [(s: Schranke, meter: Double)] = []
        for t in treffer {
            // Zwei Gleise nebeneinander sind zwei Punkte in der Karte, Gehwege oft noch mehr, aber es ist eine Schranke.
            // Es zählt, was irgendein Punkt weiß, und davon das Vorsichtigere.
            if let l = liste.last, t.meter - l.meter < 60 {
                let i = liste.count - 1
                if l.s.bauart != .voll, t.s.bauart != .halb { liste[i].s.bauart = t.s.bauart }
                if t.s.ueberwacht == true { liste[i].s.ueberwacht = true }
                if l.s.name == nil { liste[i].s.name = t.s.name }
            } else {
                liste.append(t)
            }
        }
        return liste.map { Querung(schranke: $0.s, anteil: $0.meter / laenge) }
    }

    /// Die Karte zeigt die Mitte des Übergangs, die Züge fahren auf ihrem Gleis etwas daneben.
    private static let gleisnah = 40.0

    /// Wann eine Schranke voraussichtlich zu ist. Überschneiden sich zwei Züge, bleibt sie dazwischen unten.
    static func sperren(_ s: Schranke, _ zuege: [Zug]) -> [Sperre] {
        let einzeln: [Sperre] = zuege.compactMap { z in
            guard let n = Strecke.naechster(s.ort, auf: z.weg), n.abstand <= gleisnah, n.laenge > 0 else { return nil }
            let vorbei = z.ab.addingTimeInterval(z.an.timeIntervalSince(z.ab) * n.meter / n.laenge)
            // Fahrpläne kennen nur ganze Minuten, ohne Echtzeit ist die Zeit noch unsicherer.
            let luft: TimeInterval = z.echtzeit ? 30 : 60
            return Sperre(von: vorbei.addingTimeInterval(-s.vorlauf - luft), bis: vorbei.addingTimeInterval(20 + luft), zug: z.name)
        }.sorted { $0.von < $1.von }
        return einzeln.reduce(into: []) { liste, n in
            if let l = liste.last, n.von <= l.bis.addingTimeInterval(20) {
                liste[liste.count - 1].bis = max(l.bis, n.bis)
                if !l.zug.components(separatedBy: ", ").contains(n.zug) { liste[liste.count - 1].zug += ", \(n.zug)" }
            } else {
                liste.append(n)
            }
        }
    }

    // MARK: Planen

    /// Alles, was man über einen Weg wissen muss: wo Übergänge sind und wann sie zu sind.
    struct Lage: Sendable {
        struct Punktlage: Sendable { var querung: Querung; var sperren: [Sperre] }
        var punkte: [Punktlage]
        /// Bis dahin sind die Zugzeiten bekannt. Fehlt das, gibt es keine.
        var bis: Date?

        init(weg: [Punkt], schranken: [Schranke], zuege: [Zug]?, bis: Date?) {
            punkte = Schranken.aufWeg(weg, schranken, zuege: zuege ?? []).map { Punktlage(querung: $0, sperren: Schranken.sperren($0.schranke, zuege ?? [])) }
                // Ohne Angabe zur Schranke und ohne Züge ist es meist ein altes Anschlussgleis.
                .filter { zuege == nil || $0.querung.schranke.bauart != .unbekannt || !$0.sperren.isEmpty }
            self.bis = zuege == nil ? nil : bis
        }

        init(punkte: [Punktlage], bis: Date?) { (self.punkte, self.bis) = (punkte, bis) }

        /// Fährt man um "start" los: die Stationen und wie lange man vor geschlossenen Schranken steht.
        func fahren(ab start: Date, dauer: TimeInterval) -> (stellen: [Schrankenplan.Stelle], warten: TimeInterval, frei: Bool) {
            var warten: TimeInterval = 0, frei = true
            var stellen: [Schrankenplan.Stelle] = []
            for p in punkte {
                let an = start.addingTimeInterval(dauer * p.querung.anteil + warten)
                // Offen muss sie auch noch sein, wenn man eine Minute später kommt.
                let stoert = p.sperren.first { $0.von < an.addingTimeInterval(Schranken.reserve) && $0.bis > an }
                let zeigen = stoert ?? p.sperren.first { $0.von >= an }
                if let s = stoert {
                    frei = false
                    warten += max(0, s.bis.timeIntervalSince(an))
                }
                stellen.append(Schrankenplan.Stelle(ort: p.querung.schranke.ort, name: p.querung.schranke.name, ankunft: an, zuVon: zeigen?.von, zuBis: zeigen?.bis, zug: zeigen?.zug, offen: stoert == nil))
            }
            return (stellen, warten, frei)
        }

        func kennt(_ zeit: Date) -> Bool { bis.map { zeit <= $0 } ?? false }
    }

    private static let schritt: TimeInterval = 15

    /// Der direkte Weg, ab jetzt. Losfahren soll man dann, wenn alle Schranken offen sind. Muss man dafür länger als
    /// zehn Minuten warten, geht es gleich los und die Wartezeit steht mit drin.
    static func direkt(_ v: Verbindung, _ lage: Lage?, jetzt: Date) -> Verbindung {
        guard v.ersteFahrt == nil else { return v }
        guard let lage, !lage.punkte.isEmpty else { return v.verlegt(auf: jetzt) }
        guard lage.kennt(jetzt.addingTimeInterval(v.dauer)) else { return ungewiss(v, lage, start: jetzt).verlegt(auf: jetzt, laenger: pauschal) }
        // Feste Zeiten im Raster, sonst würde die Losfahrzeit mit der Uhr mitwandern.
        let raster = Date(timeIntervalSinceReferenceDate: (jetzt.timeIntervalSinceReferenceDate / schritt).rounded(.up) * schritt)
        let zeiten = [jetzt] + (0...40).map { raster.addingTimeInterval(Double($0) * schritt) }
        for start in zeiten {
            let f = lage.fahren(ab: start, dauer: v.dauer)
            if f.frei {
                var neu = v.verlegt(auf: start, laenger: reserve)
                neu.schranken = Schrankenplan(stellen: f.stellen)
                return neu
            }
        }
        let f = lage.fahren(ab: jetzt, dauer: v.dauer)
        var neu = v.verlegt(auf: jetzt, laenger: f.warten + reserve)
        neu.schranken = Schrankenplan(stellen: f.stellen, warten: f.warten)
        return neu
    }

    /// Der Weg zum Bahnhof: so spät wie möglich los, dass die Schranken offen sind und man die Bahn sicher bekommt.
    static func zurBahn(_ v: Verbindung, _ lage: Lage?, puffer: Int) -> Verbindung {
        var neu = v
        neu.schranken = nil
        guard let lage, !lage.punkte.isEmpty, let bahn = v.ersteFahrt else { return neu }
        let normal = neu.losgehen(puffer: puffer), spaetestens = normal.addingTimeInterval(-reserve)
        guard lage.kennt(bahn.start) else {
            neu = ungewiss(neu, lage, start: normal.addingTimeInterval(-pauschal))
            neu.schranken?.frueher = pauschal
            return neu
        }
        func plan(_ start: Date, _ f: (stellen: [Schrankenplan.Stelle], warten: TimeInterval, frei: Bool)) -> Verbindung {
            var n = neu
            n.schranken = Schrankenplan(stellen: f.stellen, frueher: normal.timeIntervalSince(start), warten: f.warten)
            return n
        }
        let zeiten = (0...60).map { spaetestens.addingTimeInterval(-Double($0) * schritt) }
        for start in zeiten {
            let f = lage.fahren(ab: start, dauer: v.anlauf)
            if f.frei { return plan(start, f) }
        }
        // Viel befahrene Strecke: dann eben mit Warten, aber rechtzeitig.
        for start in zeiten {
            let f = lage.fahren(ab: start, dauer: v.anlauf)
            if start.addingTimeInterval(f.warten) <= spaetestens { return plan(start, f) }
        }
        let start = zeiten.last!
        return plan(start, lage.fahren(ab: start, dauer: v.anlauf))
    }

    /// Ohne Zugzeiten weiß die App nur, dass da eine Schranke ist.
    private static func ungewiss(_ v: Verbindung, _ lage: Lage, start: Date) -> Verbindung {
        var neu = v
        let dauer = v.ersteFahrt == nil ? v.dauer : v.anlauf
        neu.schranken = Schrankenplan(stellen: lage.punkte.map {
            Schrankenplan.Stelle(ort: $0.querung.schranke.ort, name: $0.querung.schranke.name, ankunft: start.addingTimeInterval(dauer * $0.querung.anteil), offen: true)
        }, warten: pauschal, geschaetzt: false)
        return neu
    }
}
