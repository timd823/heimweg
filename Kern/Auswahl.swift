import Foundation

/// Was die App gerade rät.
enum Rat: Hashable, Sendable {
    case zuHause
    case zuFuss(Verbindung)
    case fahrt(Verbindung)
    case nichts
}

/// Wie eilig es ist, daraus wird die Farbe.
enum Eile: Hashable, Sendable {
    case ruhig, bald, jetzt
}

enum Auswahl {
    /// So nah am Ziel gilt man als zu Hause.
    static let daheim = 120.0
    /// Ein Umstieg lohnt sich erst, wenn man dadurch mehr als vier Minuten früher da ist.
    static let umstiegKostet = 240.0

    /// Alles, was man noch erreicht, nach Abfahrt sortiert.
    static func erreichbar(_ alle: [Verbindung], jetzt: Date) -> [Verbindung] {
        alle.filter { !$0.entfaellt && $0.geplatzterUmstieg == nil && $0.losgehen() >= jetzt.addingTimeInterval(-30) }
            .sorted { ($0.losgehen(), $0.ende) < ($1.losgehen(), $1.ende) }
    }

    static func rat(_ antwort: Fahrplan.Antwort, entfernung: Double, jetzt: Date) -> Rat {
        if entfernung < daheim { return .zuHause }
        func note(_ v: Verbindung) -> Double { v.ende.timeIntervalSince(jetzt) + Double(v.umstiege) * umstiegKostet }
        let beste = erreichbar(antwort.verbindungen, jetzt: jetzt).filter { $0.ersteFahrt != nil }.min { note($0) < note($1) }
        if let fuss = antwort.zuFuss, beste.map({ jetzt.addingTimeInterval(fuss.dauer) <= $0.ende }) ?? true { return .zuFuss(fuss) }
        return beste.map(Rat.fahrt) ?? .nichts
    }

    static func eile(bis zeit: Date, jetzt: Date) -> Eile {
        let rest = zeit.timeIntervalSince(jetzt)
        return rest < 60 ? .jetzt : rest <= 300 ? .bald : .ruhig
    }

    /// Ganze Minuten bis zum Losgehen, lieber zu knapp als zu großzügig gerundet.
    static func minuten(bis zeit: Date, jetzt: Date) -> Int { max(0, Int(zeit.timeIntervalSince(jetzt) / 60)) }
}

/// Die letzte sinnvolle Verbindung der Nacht.
enum Letzte {
    static let stunde = 4

    /// Um 4 Uhr früh endet die Nacht. Wer um 1 Uhr fragt, meint noch dieselbe Nacht.
    static func grenze(_ jetzt: Date, _ zone: TimeZone = .current) -> Date {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = zone
        return k.nextDate(after: jetzt, matching: DateComponents(hour: stunde, minute: 0, second: 0), matchingPolicy: .nextTime)
            ?? jetzt.addingTimeInterval(6 * 3600)
    }

    /// Nachts findet die Suche auch Verbindungen, bei denen man Stunden am Bahnhof sitzt. Die zählen nicht.
    static func finden(_ alle: [Verbindung], ueblich: TimeInterval?, jetzt: Date, grenze: Date) -> Verbindung? {
        let gut = alle.filter { $0.ersteFahrt != nil && !$0.entfaellt && $0.ende <= grenze && $0.losgehen() >= jetzt }
        guard let schnell = [gut.map(\.dauer).min(), ueblich].compactMap({ $0 }).min() else { return nil }
        let erlaubt = max(schnell * 2, schnell + 45 * 60)
        return gut.filter { $0.dauer <= erlaubt }.max { $0.losgehen() < $1.losgehen() }
    }
}
