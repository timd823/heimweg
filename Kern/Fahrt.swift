import Foundation

/// Wo man auf dem Heimweg gerade ist. Damit füttert die App den Sperrbildschirm und die Dynamic Island.
struct Fahrtstand: Codable, Hashable, Sendable {
    enum Phase: String, Codable, Hashable, Sendable {
        case losgehen, zurHaltestelle, fahren, umsteigen, heimgehen, angekommen
    }

    var phase: Phase
    /// Der Countdown läuft von ... bis ...
    var von: Date
    var bis: Date
    /// Die Linie, um die es gerade geht: in der man sitzt oder die man als Nächstes nimmt.
    var linie: Linie?
    var richtung: String?
    /// Haltestelle zum Einsteigen oder Aussteigen
    var ort: String?
    var gleis: String?
    var danach: Linie?
    var verspaetung = 0
    var echtzeit = false
    /// Ankunft am Ziel
    var ankunft: Date
    var geplatzt = false
    /// Womit man den Weg ohne Bus und Bahn zurücklegt.
    var eigen: Art = .fuss
    /// Leer heißt nach Hause.
    var ziel: String?

    var titel: String {
        switch phase {
        case .losgehen: return eigen == .fuss ? "Losgehen in" : "Losfahren in"
        case .zurHaltestelle: return "Abfahrt in"
        case .fahren: return "Aussteigen in"
        case .umsteigen: return "Weiter in"
        case .heimgehen: return ziel == nil ? "Zu Hause in" : "Am Ziel in"
        case .angekommen: return ziel == nil ? "Willkommen zu Hause" : "Du bist da"
        }
    }

    /// Eine Zeile, die sagt, was zu tun ist.
    var hinweis: String {
        let bahnsteig = gleis.map { ", \($0)" } ?? ""
        switch phase {
        case .losgehen, .zurHaltestelle: return (ort ?? ziel ?? "Nach Hause") + bahnsteig
        case .fahren: return "Ausstieg \(ort ?? "am Ziel")"
        case .umsteigen: return "Umsteigen: \(ort ?? "Haltestelle")\(bahnsteig)"
        case .heimgehen:
            switch eigen {
            case .rad: return "Mit dem Fahrrad"
            case .scooter: return "Mit dem E-Scooter"
            default: return "Zu Fuß"
            }
        case .angekommen: return "Gut angekommen"
        }
    }
}

struct Meldung: Hashable, Sendable {
    var id: String
    var zeit: Date
    var titel: String
    var text: String
}

enum Fahrt {
    static func stand(_ v: Verbindung, puffer: Int, begonnen: Date, ziel: String? = nil, jetzt: Date) -> Fahrtstand {
        let fahrten = v.fahrten
        var s = Fahrtstand(phase: .angekommen, von: v.start, bis: v.ende, ankunft: v.ende)
        s.geplatzt = v.geplatzterUmstieg != nil
        s.ziel = ziel
        if jetzt >= v.ende { return s }
        s.eigen = v.abschnitte.first { !$0.istFahrt }?.art ?? .fuss
        if fahrten.isEmpty, jetzt < v.start {
            s.phase = .losgehen
            (s.von, s.bis) = (min(begonnen, jetzt), v.start)
            return s
        }

        func einsteigen(_ f: Abschnitt, _ danach: Abschnitt?) {
            s.linie = f.linie
            s.richtung = f.richtung
            s.ort = f.von.name
            s.gleis = f.von.gleis
            s.danach = danach?.linie
            s.verspaetung = f.verspaetung
            s.echtzeit = f.echtzeit
        }

        for (i, f) in fahrten.enumerated() {
            let danach = i + 1 < fahrten.count ? fahrten[i + 1] : nil
            if jetzt < f.start {
                if i > 0 {
                    s.phase = .umsteigen
                    (s.von, s.bis) = (fahrten[i - 1].ende, f.start)
                } else if jetzt < v.losgehen(puffer: puffer) {
                    s.phase = .losgehen
                    (s.von, s.bis) = (min(begonnen, jetzt), v.losgehen(puffer: puffer))
                } else {
                    s.phase = .zurHaltestelle
                    (s.von, s.bis) = (v.losgehen(puffer: puffer), f.start)
                }
                einsteigen(f, danach)
                s.von = min(s.von, s.bis)
                return s
            }
            if jetzt < f.ende {
                s.phase = .fahren
                (s.von, s.bis) = (f.start, f.ende)
                einsteigen(f, danach)
                s.ort = f.nach.name
                s.gleis = nil
                return s
            }
        }
        s.phase = .heimgehen
        s.eigen = v.abschnitte.last { !$0.istFahrt }?.art ?? .fuss
        s.von = min(fahrten.last?.ende ?? v.start, v.ende)
        return s
    }

    /// Wann sich die Anzeige als Nächstes ändert.
    static func naechsterWechsel(_ v: Verbindung, puffer: Int, jetzt: Date) -> Date? {
        ([v.losgehen(puffer: puffer), v.ende] + v.fahrten.flatMap { [$0.start, $0.ende] }).filter { $0 > jetzt }.min()
    }

    /// Mitteilungen, die auch kommen, wenn iOS die App beendet hat.
    static func meldungen(_ v: Verbindung, puffer: Int, ziel: String? = nil, jetzt: Date, zone: TimeZone = .current) -> [Meldung] {
        var alle: [Meldung] = []
        let fahrten = v.fahrten
        let los = v.abschnitte.first { !$0.istFahrt }?.art ?? .fuss == .fuss ? "Jetzt losgehen" : "Jetzt losfahren"
        // Nur eine Schätzung, deshalb nie versprechen und nie drängeln.
        let schranke = v.schranken.map { $0.geschaetzt && $0.warten == 0 ? " Die Schranke ist dann voraussichtlich offen." : " Plane Zeit für die Schranke ein." } ?? ""
        if let f = fahrten.first, v.anlauf > 0 {
            alle.append(Meldung(id: "losgehen", zeit: v.losgehen(puffer: puffer), titel: los,
                                text: "\(f.linie?.name ?? "Abfahrt") um \(Zeit.uhr(f.start, zone)) ab \(f.von.name)" + (f.von.gleis.map { ", \($0)" } ?? "") + schranke))
        } else if fahrten.isEmpty {
            alle.append(Meldung(id: "losgehen", zeit: v.start, titel: los, text: "Ankunft um \(Zeit.uhr(v.ende, zone))." + schranke))
        }
        for (i, f) in fahrten.enumerated() {
            // Zwei Minuten vorher, auf kurzen Fahrten eine.
            let vorher: TimeInterval = f.dauer >= 240 ? 120 : 60
            guard f.dauer > vorher else { continue }
            let danach = i + 1 < fahrten.count ? fahrten[i + 1] : nil
            let weiter = danach.map { "Dann weiter mit \($0.linie?.name ?? "Anschluss") um \(Zeit.uhr($0.start, zone))" + ($0.von.gleis.map { ", \($0)" } ?? "") + "." }
            alle.append(Meldung(id: "aussteigen-\(i)", zeit: f.ende.addingTimeInterval(-vorher), titel: "Gleich aussteigen: \(f.nach.name)",
                                text: weiter ?? (ziel == nil ? "Du bist um \(Zeit.uhr(v.ende, zone)) zu Hause." : "Du bist um \(Zeit.uhr(v.ende, zone)) am Ziel.")))
        }
        return alle.filter { $0.zeit > jetzt }
    }
}
