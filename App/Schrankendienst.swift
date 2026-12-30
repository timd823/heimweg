import Foundation

/// Holt Bahnübergänge und Zugzeiten und rechnet sie in die Verbindungen ein.
actor Schrankendienst {
    struct Ergebnis: Sendable {
        var antwort: Fahrplan.Antwort
        var direkt: Schranken.Lage?
        /// Die Übergänge ließen sich nicht prüfen.
        var unklar = false
    }

    private struct Gebiet: Codable { var kasten: Kasten; var schranken: [Schranke]; var am: Date }

    private static let schluessel = "bahnuebergaenge"
    private var gebiete: [Gebiet] = UserDefaults.standard.data(forKey: Schrankendienst.schluessel).flatMap { try? JSONDecoder().decode([Gebiet].self, from: $0) } ?? []
    private var fahrplan: (kasten: Kasten, am: Date, bis: Date, liste: [Zug])?
    private var gescheitertAm = Date.distantPast

    func pruefen(_ a: Fahrplan.Antwort, puffer: Int, jetzt: Date) async -> Ergebnis {
        var ergebnis = Ergebnis(antwort: a)
        // Nur bis zum ersten Einsteigen: Danach bestimmt die Bahn, wann man an der Schranke steht.
        let anfaenge = a.verbindungen.map(Self.anfang), ganz = a.direkt.map(Self.anfang) ?? []
        guard let kasten = Kasten(anfaenge.flatMap { $0 } + ganz, rand: 0.002) else { return ergebnis }
        guard let schranken = await uebergaenge(in: kasten, jetzt: jetzt) else {
            ergebnis.unklar = true
            return ergebnis
        }
        let betroffen = (anfaenge + [ganz]).flatMap { Schranken.aufWeg($0, schranken) }.map(\.schranke.ort)
        guard let umgebung = Kasten(betroffen, rand: 0.002) else { return ergebnis }
        // Ohne Übergang auf dem Weg wird der Fahrplandienst gar nicht erst gefragt.
        let letzter = a.verbindungen.compactMap { $0.ersteFahrt?.start }.max() ?? jetzt
        let bis = min(max(letzter, jetzt.addingTimeInterval((a.direkt?.dauer ?? 0) + 1200)), jetzt.addingTimeInterval(5400)).addingTimeInterval(300)
        let (zuege, bekannt) = await zugzeiten(in: umgebung, jetzt: jetzt, bis: bis)
        if let d = a.direkt { ergebnis.direkt = Schranken.Lage(weg: Self.anfang(d), schranken: schranken, zuege: zuege, bis: bekannt) }
        ergebnis.antwort.verbindungen = a.verbindungen.map {
            Schranken.zurBahn($0, Schranken.Lage(weg: Self.anfang($0), schranken: schranken, zuege: zuege, bis: bekannt), puffer: puffer)
        }
        return ergebnis
    }

    private static func anfang(_ v: Verbindung) -> [Punkt] { v.abschnitte.prefix { !$0.istFahrt }.flatMap(\.weg) }

    /// Bahnübergänge werden selten gebaut. Eine Gegend wird einen Monat lang gemerkt.
    private func uebergaenge(in k: Kasten, jetzt: Date) async -> [Schranke]? {
        if let g = gebiete.first(where: { $0.kasten.enthaelt(k) && jetzt.timeIntervalSince($0.am) < 30 * 86_400 }) { return g.schranken }
        guard jetzt.timeIntervalSince(gescheitertAm) >= 120 else { return nil }
        let grob = k.grob
        guard let daten = try? await Netz.holen(Schranken.adresse(grob)), let neu = try? Schranken.lesen(daten) else {
            gescheitertAm = jetzt
            return nil
        }
        gebiete = Array(([Gebiet(kasten: grob, schranken: neu, am: jetzt)] + gebiete.filter { !grob.enthaelt($0.kasten) }).prefix(6))
        if let d = try? JSONEncoder().encode(gebiete) { UserDefaults.standard.set(d, forKey: Self.schluessel) }
        return neu
    }

    /// Höchstens alle drei Minuten, die Antwort ist groß.
    private func zugzeiten(in k: Kasten, jetzt: Date, bis: Date) async -> ([Zug]?, Date?) {
        if let z = fahrplan, z.kasten.enthaelt(k), jetzt.timeIntervalSince(z.am) < 180, z.bis >= bis.addingTimeInterval(-300) { return (z.liste, z.bis) }
        guard let daten = try? await Netz.holen(Schranken.zuegeAdresse(k, von: jetzt.addingTimeInterval(-120), bis: bis)), let liste = try? Schranken.zuegeLesen(daten) else {
            // Lieber etwas ältere Zugzeiten als gar keine.
            if let z = fahrplan, z.kasten.enthaelt(k), jetzt.timeIntervalSince(z.am) < 900 { return (z.liste, z.bis) }
            return (nil, nil)
        }
        fahrplan = (k, jetzt, bis, liste)
        return (liste, bis)
    }
}
