import Foundation

/// Erfundene Daten für die Bilder aus dem Simulator: -demo <szene>. Auf dem iPhone passiert hier nichts.
@MainActor
enum Demo {
    nonisolated static let szene: String? = UserDefaults.standard.string(forKey: "demo")
    /// Zeigt auf iOS 26 die Fassung für ältere Geräte: -ohneglas YES.
    nonisolated static let ohneGlas = UserDefaults.standard.bool(forKey: "ohneglas")
    static var gross: Bool { ["gross", "verbindung", "unterwegs", "daheim", "schranke", "radunterwegs"].contains(szene) || UserDefaults.standard.bool(forKey: "gross") }
    static var pfad: [Verbindung] { szene == "verbindung" ? [verbindung(ab: 9)] : [] }

    static func einrichten(_ m: Modell) {
        let hier = Punkt(lat: 52.5219, lon: 13.4132)
        guard szene != "willkommen" else { return }
        m.standort.vorgeben(hier)
        guard szene != "suche" else { return }
        if szene == "scooterzug" { return mitnehmen(m) }
        if ["rad", "schranke", "radunterwegs"].contains(szene) { return radeln(m) }
        let daheim = ["daheim", "daheimkarte", "ziel", "bahnhof"].contains(szene)
        if daheim { m.standort.vorgeben(ziel) }
        let regen = Regen(werte: (0..<24).map { Regen.Wert(zeit: .now.addingTimeInterval(Double($0) * 300), menge: (3...9).contains($0) ? 1.8 : 0) })
        if szene == "bahnhof" {
            // Mit dem E-Scooter von zu Hause zum Ostkreuz, 1,1 km bei 20 km/h.
            let weg = [(52.5106, 13.4601), (52.5089, 13.4622), (52.5077, 13.4668), (52.5049, 13.4689), (52.5030, 13.4691)].map { Punkt(lat: $0.0, lon: $0.1) }
            func ende(_ p: Punkt, _ s: Double) -> Halt { Halt(name: "", ort: p, zeit: .now.addingTimeInterval(s), geplant: .now.addingTimeInterval(s)) }
            m.vorfuehren(zuhause: Ziel(name: "Zuhause", adresse: "Boxhagener Straße 12, Berlin", ort: ziel), ziel: Ziel(name: "S Ostkreuz", adresse: "Bahnhof", ort: weg[4], bahnhof: true), modus: .scooter,
                         Fahrplan.Antwort(verbindungen: [], direkt: Verbindung(id: "roller", abschnitte: [Abschnitt(art: .scooter, von: ende(weg[0], 0), nach: ende(weg[4], 198), meter: 1100, weg: weg)], umstiege: 0)),
                         lage: nil, letzte: nil, regen: regen, bahnhoefe: [], zuletzt: [])
            return
        }
        let eilig = szene == "eilig"
        let alle = (eilig ? [3, 13, 23] : [9, 19, 29, 39]).map { verbindung(ab: $0, plus: $0 == 9 || $0 == 3 ? 2 : 0) }
        func bahnhof(_ n: String, _ lat: Double, _ lon: Double) -> Ziel { Ziel(name: n, adresse: "Bahnhof", ort: Punkt(lat: lat, lon: lon), bahnhof: true) }
        m.vorfuehren(zuhause: Ziel(name: "Zuhause", adresse: "Boxhagener Straße 12, Berlin", ort: ziel), ziel: nil, modus: .bahn,
                     Fahrplan.Antwort(verbindungen: alle, direkt: nil), lage: nil, letzte: verbindung(ab: 101), regen: regen,
                     bahnhoefe: [bahnhof("S+U Warschauer Straße", 52.5056, 13.4490), bahnhof("S Ostkreuz", 52.5030, 13.4691), bahnhof("S+U Frankfurter Allee", 52.5154, 13.4744), bahnhof("S Ostbahnhof", 52.5103, 13.4346)],
                     zuletzt: daheim ? [Ziel(name: "Tempelhofer Feld", adresse: "Tempelhofer Damm, Berlin", ort: Punkt(lat: 52.4751, lon: 13.4030))] : [])
    }

    /// Mit dem Rad durch München-Daglfing, über einen Bahnübergang der S8.
    private static func radeln(_ m: Modell) {
        let weg = [(48.15428, 11.64862), (48.14869, 11.64916), (48.14905, 11.65086), (48.14776, 11.65103), (48.14770, 11.65171), (48.14673, 11.65442), (48.14585, 11.65382), (48.14486, 11.65363), (48.14482, 11.65493), (48.14084, 11.65367), (48.13969, 11.65366), (48.13996, 11.65543), (48.14018, 11.65535)].map { Punkt(lat: $0.0, lon: $0.1) }
        let ziel = Ziel(name: "Zuhause", adresse: "Burgauerstraße 20, München", ort: weg[weg.count - 1])
        m.standort.vorgeben(weg[0])
        func halt(_ p: Punkt, _ s: Double) -> Halt { Halt(name: "", ort: p, zeit: .now.addingTimeInterval(s), geplant: .now.addingTimeInterval(s)) }
        let fahrt = Verbindung(id: "rad", abschnitte: [Abschnitt(art: .rad, von: halt(weg[0], 0), nach: halt(weg[weg.count - 1], 331), meter: 2240, weg: weg)], umstiege: 0)
        let ort = Punkt(lat: 48.14873, lon: 11.64945)
        func zug(_ minute: Double) -> Zug {
            Zug(name: "S8", weg: [Punkt(lat: ort.lat - 0.004, lon: ort.lon), Punkt(lat: ort.lat + 0.004, lon: ort.lon)],
                ab: .now.addingTimeInterval(minute * 60 - 30), an: .now.addingTimeInterval(minute * 60 + 30), echtzeit: true)
        }
        let lage = Schranken.Lage(weg: weg, schranken: [Schranke(id: 1, ort: ort, bauart: .voll, name: "Daglfinger Str.")], zuege: [zug(2.6), zug(17)], bis: .now.addingTimeInterval(7200))
        m.vorfuehren(zuhause: ziel, ziel: nil, modus: .rad, Fahrplan.Antwort(verbindungen: [], direkt: fahrt), lage: lage, letzte: nil,
                     regen: Regen(werte: (0..<24).map { Regen.Wert(zeit: .now.addingTimeInterval(Double($0) * 300), menge: 0) }), bahnhoefe: [], zuletzt: [])
    }

    /// Mit dem E-Scooter zum Bahnhof, mit der S-Bahn nach Köln und dort weiter.
    private static func mitnehmen(_ m: Modell) {
        let start = Punkt(lat: 50.9916, lon: 7.1350), gladbach = Punkt(lat: 50.9905, lon: 7.1213), muelheim = Punkt(lat: 50.9583, lon: 7.0135), ziel = Punkt(lat: 50.9580, lon: 6.9700)
        m.standort.vorgeben(start)
        func halt(_ n: String, _ p: Punkt, _ minute: Double, _ gleis: String? = nil) -> Halt {
            Halt(name: n, ort: p, gleis: gleis, zeit: .now.addingTimeInterval(minute * 60 + 20), geplant: .now.addingTimeInterval(minute * 60 + 20))
        }
        func fahrt(_ ab: Double) -> Verbindung {
            let ein = halt("Bergisch Gladbach", gladbach, ab, "Gleis 1"), aus = halt("Köln-Mülheim", muelheim, ab + 11)
            return Verbindung(id: "zug\(ab)", abschnitte: [
                Abschnitt(art: .scooter, von: halt("START", start, ab - 3), nach: ein, meter: 1000),
                Abschnitt(art: .sbahn, linie: Linie(name: "S11", art: .sbahn, farbe: nil, schrift: nil), richtung: "Düsseldorf Flughafen", von: ein, nach: aus, echtzeit: true),
                Abschnitt(art: .scooter, von: aus, nach: halt("END", ziel, ab + 24), meter: 4300),
            ], umstiege: 0)
        }
        m.vorfuehren(zuhause: Ziel(name: "Zuhause", adresse: "Köln", ort: ziel), ziel: nil, modus: .scooter, Fahrplan.Antwort(verbindungen: [fahrt(12), fahrt(32), fahrt(52)], direkt: nil),
                     lage: nil, letzte: nil, regen: Regen(werte: (0..<24).map { Regen.Wert(zeit: .now.addingTimeInterval(Double($0) * 300), menge: 0) }), bahnhoefe: [], zuletzt: [])
    }

    /// Eine Live-Aktivität lässt iOS erst zu, wenn die App sichtbar ist.
    static func starten(_ m: Modell) {
        if szene == "radunterwegs", let d = m.direkt(.now) { m.losgehen(d) }
        if szene == "unterwegs" || szene == "insel" { m.losgehen(verbindung(ab: -4)) }
    }

    private static let ziel = Punkt(lat: 52.5106, lon: 13.4601)

    /// S-Bahn vom Alexanderplatz bis Warschauer Straße, dann eine Tram. "ab" sind die Minuten bis zur Abfahrt.
    private static func verbindung(ab: Int, plus: Int = 0) -> Verbindung {
        func in_(_ m: Int) -> Date { Date.now.addingTimeInterval(Double(ab + m) * 60 + 20) }
        func halt(_ n: String, _ lat: Double, _ lon: Double, _ m: Int, gleis: String? = nil, spaet: Int = 0) -> Halt {
            Halt(name: n, ort: Punkt(lat: lat, lon: lon), gleis: gleis, zeit: in_(m), geplant: in_(m - spaet))
        }
        let alex = halt("S+U Alexanderplatz", 52.5215, 13.4112, 0, gleis: "Gleis 3", spaet: plus)
        let warschauer = halt("S+U Warschauer Straße", 52.5056, 13.4490, 8, spaet: plus)
        let steig = halt("S+U Warschauer Straße", 52.5059, 13.4492, 12)
        let boxi = halt("Simplonstraße", 52.5084, 13.4600, 16)
        return Verbindung(id: "demo\(ab)", abschnitte: [
            Abschnitt(art: .fuss, von: halt("START", 52.5219, 13.4132, -4), nach: alex, meter: 280),
            Abschnitt(art: .sbahn, linie: Linie(name: "S7", art: .sbahn, farbe: "816DA6", schrift: "FFFFFF"), richtung: "S Ahrensfelde", von: alex, nach: warschauer, echtzeit: true,
                      zwischenhalte: [halt("S+U Jannowitzbrücke", 52.5147, 13.4180, 2), halt("S Ostbahnhof", 52.5103, 13.4346, 5)]),
            Abschnitt(art: .fuss, von: warschauer, nach: steig, meter: 140),
            Abschnitt(art: .tram, linie: Linie(name: "M13", art: .tram, farbe: "CC0A22", schrift: "FFFFFF"), richtung: "Wedding, Virchow-Klinikum", von: steig, nach: boxi, echtzeit: true,
                      zwischenhalte: [halt("Libauer Straße", 52.5072, 13.4545, 14)]),
            Abschnitt(art: .fuss, von: boxi, nach: halt("END", ziel.lat, ziel.lon, 20), meter: 310),
        ], umstiege: 1)
    }
}
