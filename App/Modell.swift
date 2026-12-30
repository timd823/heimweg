import ActivityKit
import Foundation
import Observation

/// Ein begonnener Heimweg. Er wird gespeichert, damit er einen Neustart der App übersteht.
struct LaufenderHeimweg: Codable, Hashable {
    var verbindung: Verbindung
    var begonnen: Date
    var frisch: Date
    /// Leer heißt nach Hause.
    var ziel: Ziel?
    var modus: Modus?
}

@MainActor @Observable
final class Modell {
    static let geteilt = Modell()

    let standort = Standort()
    private(set) var zuhause: Ziel?
    /// Ein anderes Ziel als zu Hause, etwa ein Bahnhof.
    private(set) var anderes: Ziel?
    private(set) var zuletzt: [Ziel] = []
    private(set) var bahnhoefe: [Ziel] = []
    /// Was die letzte Suche ergeben hat, je Fahrmodus. Beim Hin- und Herschalten muss nicht neu gefragt werden.
    private var funde: [Modus: Fund] = [:]
    private(set) var regenHier: Regen?
    private(set) var regenDaheim: Regen?
    private(set) var ohneNetz = false
    private(set) var laedt = false
    private(set) var heimweg: LaufenderHeimweg?

    struct Fund {
        var antwort: Fahrplan.Antwort
        var am: Date
        var ab: Punkt
        /// Bahnübergänge auf dem direkten Weg.
        var direktLage: Schranken.Lage?
        var letzte: Verbindung?
        /// Die Suche nach der letzten Verbindung ist fertig, auch wenn sie nichts gefunden hat.
        var letzteBekannt = false
        var letzteAm = Date.distantPast
        var letzteAb: Punkt?
        /// Der Dienst für die Bahnübergänge war nicht erreichbar.
        var schrankenUnklar = false
    }

    var ziel: Ziel? { anderes ?? zuhause }
    var nachHause: Bool { anderes == nil }
    var antwort: Fahrplan.Antwort? { funde[modus]?.antwort }
    var letzte: Verbindung? { funde[modus]?.letzte }
    var letzteBekannt: Bool { funde[modus]?.letzteBekannt ?? false }
    var schrankenUnklar: Bool { funde[modus]?.schrankenUnklar ?? false }

    var modus = Modus.bahn {
        didSet {
            guard modus != oldValue else { return }
            if Demo.szene == nil { ablage.set(modus.rawValue, forKey: "modus") }
            Task { await aktualisieren() }
        }
    }
    var tempo = Tempo() {
        didSet {
            guard tempo != oldValue else { return }
            schreiben(tempo, "tempo")
            for m in [Modus.rad, .scooter] {
                funde[m] = nil
                versuchtAm[m] = nil
            }
        }
    }

    /// Reserve in Minuten, bevor man losmuss.
    var puffer = 2 {
        didSet {
            ablage.set(puffer, forKey: "puffer")
            // Die Schranken sind auf die alte Reserve gerechnet.
            for m in funde.keys { funde[m]?.am = .distantPast }
            if heimweg != nil { anzeigen() }
        }
    }
    var melden = true { didSet { ablage.set(melden, forKey: "melden"); if heimweg != nil { anzeigen() } } }

    @ObservationIgnored private let ablage = UserDefaults.standard
    @ObservationIgnored private var versuchtAm: [Modus: Date] = [:]
    @ObservationIgnored private var bahnhoefeAb: Punkt?
    @ObservationIgnored private let schranken = Schrankendienst()
    @ObservationIgnored private var regenAm = Date.distantPast
    @ObservationIgnored private var regenAb: Punkt?
    @ObservationIgnored private var begleitung: Task<Void, Never>?
    @ObservationIgnored private var aktivitaet: Activity<HeimwegAttribute>?
    @ObservationIgnored private var gewarnt = false

    private init() {
        puffer = UserDefaults.standard.object(forKey: "puffer") as? Int ?? 2
        melden = UserDefaults.standard.object(forKey: "melden") as? Bool ?? true
        if let m = ablage.string(forKey: "modus").flatMap(Modus.init) { modus = m }
        if Demo.szene != nil {
            Demo.einrichten(self)
            return
        }
        zuhause = lesen("zuhause")
        zuletzt = lesen("zuletzt") ?? []
        if let t: Tempo = lesen("tempo") { tempo = t }
        heimweg = lesen("heimweg")
        anderes = heimweg?.ziel
        aktivitaet = Activity<HeimwegAttribute>.activities.first
        if let h = heimweg, h.verbindung.ende.addingTimeInterval(900) > .now {
            begleiten()
        } else {
            heimweg = nil
            anderes = nil
            ablage.removeObject(forKey: "heimweg")
            Task { for a in Activity<HeimwegAttribute>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
        }
    }

    var entfernung: Double? {
        guard let hier = standort.ort, let ziel = ziel?.ort else { return nil }
        return hier.meter(bis: ziel)
    }

    var daheim: Bool {
        guard let hier = standort.ort, let z = zuhause else { return false }
        return hier.meter(bis: z.ort) < z.naehe
    }

    func rat(_ jetzt: Date) -> Rat? {
        guard let entfernung, let ziel else { return nil }
        if entfernung < ziel.naehe { return .da }
        guard var a = antwort else { return nil }
        a.direkt = direkt(jetzt)
        return Auswahl.rat(a, entfernung: entfernung, naehe: ziel.naehe, modus: modus, jetzt: jetzt)
    }

    /// Der Weg ohne Bus und Bahn, so gelegt, dass die Schranken offen sind.
    func direkt(_ jetzt: Date) -> Verbindung? {
        guard let f = funde[modus], let d = f.antwort.direkt else { return nil }
        return Schranken.direkt(d, f.direktLage, jetzt: jetzt)
    }

    func wohnen(_ neu: Ziel) {
        zuhause = neu
        schreiben(neu, "zuhause")
        anderes = nil
        neuSuchen()
    }

    /// Ohne Ziel geht es nach Hause.
    func fahren(nach neu: Ziel?) {
        guard heimweg == nil else { return }
        if let z = neu {
            zuletzt = Array(([z] + zuletzt.filter { $0.ort.meter(bis: z.ort) > 50 }).prefix(5))
            schreiben(zuletzt, "zuletzt")
        }
        guard neu != anderes else { return }
        anderes = neu
        neuSuchen()
    }

    private func neuSuchen() {
        funde = [:]
        versuchtAm = [:]
        (regenDaheim, regenAm) = (nil, .distantPast)
        Task { await aktualisieren() }
    }

    // MARK: Suchen

    /// Darf oft aufgerufen werden. Gefragt wird höchstens einmal pro Minute, der Fahrplandienst wird von Freiwilligen betrieben.
    func aktualisieren(sofort: Bool = false) async {
        guard Demo.szene == nil, heimweg == nil, !laedt, let ziel, let hier = standort.ort else { return }
        if daheim { await bahnhoefeHolen() }
        guard hier.meter(bis: ziel.ort) >= ziel.naehe else { return }
        let jetzt = Date.now, m = modus, v = tempo, reserve = puffer
        let bewegt = funde[m].map { $0.ab.meter(bis: hier) > 150 } ?? true
        let alter = jetzt.timeIntervalSince(funde[m]?.am ?? versuchtAm[m] ?? .distantPast)
        guard sofort || alter >= 60 || bewegt && alter >= 15 else { return }
        laedt = true
        versuchtAm[m] = jetzt
        async let regen: Void = regenHolen(hier, ziel.ort, jetzt)
        do {
            let neu = try Fahrplan.lesen(await Netz.holen(Fahrplan.naechste(von: hier, nach: ziel.ort, ab: jetzt, modus: m, tempo: v)), modus: m)
            if passt(ziel, v) {
                let alt = funde[m]
                // Erst zeigen, dann nach den Schranken sehen.
                funde[m] = Fund(antwort: neu, am: jetzt, ab: hier, letzte: alt?.letzte, letzteBekannt: alt?.letzteBekannt ?? false, letzteAm: alt?.letzteAm ?? .distantPast, letzteAb: alt?.letzteAb)
                ohneNetz = false
                let geprueft = await schranken.pruefen(neu, puffer: reserve, jetzt: jetzt)
                if passt(ziel, v), var f = funde[m], f.am == jetzt {
                    (f.antwort, f.direktLage, f.schrankenUnklar) = (geprueft.antwort, geprueft.direkt, geprueft.unklar)
                    funde[m] = f
                }
                if m != .fuss { await letzteHolen(hier, ziel, jetzt, m, v) }
            }
        } catch {
            ohneNetz = true
        }
        await regen
        laedt = false
        // Wurde währenddessen umgeschaltet, fehlt das Neue noch.
        if m != modus && funde[modus] == nil || ziel != self.ziel { await aktualisieren() }
    }

    private func passt(_ z: Ziel, _ v: Tempo) -> Bool { z == ziel && v == tempo }

    private func letzteHolen(_ hier: Punkt, _ ziel: Ziel, _ jetzt: Date, _ m: Modus, _ v: Tempo) async {
        guard let f = funde[m] else { return }
        let grenze = Letzte.grenze(jetzt)
        let weg = f.letzte.map { $0.spaetestens < jetzt } ?? false
        let weit = f.letzteAb.map { $0.meter(bis: hier) > 500 } ?? true
        guard !f.letzteBekannt || weit || weg || jetzt.timeIntervalSince(f.letzteAm) >= 1200 else { return }
        guard let daten = try? await Netz.holen(Fahrplan.spaeteste(von: hier, nach: ziel.ort, bis: grenze, modus: m, tempo: v)), let a = try? Fahrplan.lesen(daten, modus: m), passt(ziel, v), var neu = funde[m] else { return }
        neu.letzte = Letzte.finden(a.verbindungen, ueblich: f.antwort.verbindungen.filter { !$0.entfaellt }.map(\.dauer).min(), jetzt: jetzt, grenze: grenze)
        (neu.letzteBekannt, neu.letzteAm, neu.letzteAb) = (true, jetzt, hier)
        funde[m] = neu
    }

    /// Für die Zielauswahl. Bahnhöfe ziehen nicht um, einmal pro Gegend reicht.
    func bahnhoefeHolen() async {
        guard Demo.szene == nil, let hier = standort.ort, bahnhoefeAb.map({ $0.meter(bis: hier) > 1000 }) ?? true else { return }
        bahnhoefeAb = hier
        do {
            bahnhoefe = try Fahrplan.bahnhoefeLesen(await Netz.holen(Fahrplan.bahnhoefe(um: hier)), um: hier)
        } catch {
            bahnhoefeAb = nil
        }
    }

    private func regenHolen(_ hier: Punkt, _ ziel: Punkt, _ jetzt: Date) async {
        let weit = regenAb.map { $0.meter(bis: hier) > 2000 } ?? true
        guard weit || jetzt.timeIntervalSince(regenAm) >= 300 else { return }
        (regenAm, regenAb) = (jetzt, hier)
        // Außerhalb von Deutschland gibt es kein Radar, dann bleibt die Kachel weg.
        async let a = try? Regen.lesen(await Netz.holen(Regen.adresse(hier, ab: jetzt)))
        async let b = try? Regen.lesen(await Netz.holen(Regen.adresse(ziel, ab: jetzt)))
        (regenHier, regenDaheim) = await (a, b)
    }

    // MARK: Heimweg

    func losgehen(_ v: Verbindung) {
        guard heimweg == nil else { return }
        gewarnt = false
        let los = v.ersteFahrt == nil && v.start < .now ? v.verlegt(auf: .now) : v
        heimweg = LaufenderHeimweg(verbindung: los, begonnen: .now, frisch: funde[modus]?.am ?? .now, ziel: anderes, modus: modus)
        schreiben(heimweg, "heimweg")
        if Demo.szene == nil, melden {
            Task {
                _ = await Mitteilungen.erlauben()
                if self.heimweg != nil { self.anzeigen() }
            }
        }
        if ActivityAuthorizationInfo().areActivitiesEnabled, let s = stand(.now) {
            aktivitaet = try? Activity.request(attributes: HeimwegAttribute(ziel: ziel?.name ?? "Zuhause"), content: inhalt(s))
        }
        if Demo.szene == nil { begleiten() }
    }

    func beenden(angekommen: Bool = false) {
        guard let h = heimweg else { return }
        begleitung?.cancel()
        begleitung = nil
        heimweg = nil
        ablage.removeObject(forKey: "heimweg")
        standort.begleiten(false)
        Mitteilungen.planen([])
        funde = [:]
        versuchtAm = [:]
        // Wer am Bahnhof ankommt, will als Nächstes wieder nach Hause.
        if angekommen { anderes = nil }
        if let a = aktivitaet {
            aktivitaet = nil
            let ende = Fahrtstand(phase: .angekommen, von: h.begonnen, bis: .now, ankunft: .now, ziel: h.ziel?.name)
            Task {
                if angekommen {
                    await a.end(ActivityContent(state: ende, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(600)))
                } else {
                    await a.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    func stand(_ jetzt: Date) -> Fahrtstand? {
        heimweg.map { Fahrt.stand($0.verbindung, puffer: puffer, begonnen: $0.begonnen, ziel: $0.ziel?.name, jetzt: jetzt) }
    }

    /// Läuft bis zur Ankunft: Zeiten auffrischen, Sperrbildschirm und Mitteilungen nachziehen.
    private func begleiten() {
        standort.begleiten(true)
        begleitung?.cancel()
        begleitung = Task {
            while !Task.isCancelled, let h = heimweg {
                if Date.now.timeIntervalSince(h.frisch) >= 60 { await auffrischen() }
                guard !Task.isCancelled, let h = heimweg else { return }
                if let entfernung, entfernung < (ziel?.naehe ?? Auswahl.daheim) { return beenden(angekommen: true) }
                if h.verbindung.ende.addingTimeInterval(900) < .now { return beenden(angekommen: true) }
                anzeigen()
                let wechsel = Fahrt.naechsterWechsel(h.verbindung, puffer: puffer, jetzt: .now)?.timeIntervalSinceNow ?? 30
                try? await Task.sleep(for: .seconds(min(30, max(0.5, wechsel + 0.2))))
            }
        }
    }

    private func auffrischen() async {
        guard let h = heimweg else { return }
        // Auch ein Fehlversuch zählt, sonst fragt die App ohne Netz pausenlos nach.
        heimweg?.frisch = .now
        let m = h.modus ?? .bahn
        if h.verbindung.ersteFahrt == nil, let plan = h.verbindung.schranken, h.verbindung.start > .now {
            // Noch nicht losgefahren: Vielleicht hat der Zug inzwischen Verspätung.
            let ohne = h.verbindung.verlegt(auf: h.verbindung.start, laenger: -(plan.geschaetzt ? plan.warten + Schranken.reserve : plan.warten))
            let lage = await schranken.pruefen(Fahrplan.Antwort(verbindungen: [], direkt: ohne), puffer: puffer, jetzt: .now).direkt
            guard heimweg?.begonnen == h.begonnen, let lage else { return }
            heimweg?.verbindung = Schranken.direkt(ohne, lage, jetzt: .now)
            schreiben(heimweg, "heimweg")
            return
        }
        guard h.verbindung.ersteFahrt != nil,
              let daten = try? await Netz.holen(Fahrplan.auffrischen(h.verbindung.id, modus: m, tempo: tempo)),
              let neu = try? Fahrplan.eineLesen(daten, modus: m), neu.fahrten.count == h.verbindung.fahrten.count,
              heimweg?.begonnen == h.begonnen else { return }
        // Nach dem Losgehen ist der Schrankenplan entschieden, vorher darf er sich noch ändern.
        var geplant = neu
        if h.verbindung.losgehen(puffer: puffer) > .now {
            geplant = await schranken.pruefen(Fahrplan.Antwort(verbindungen: [neu], direkt: nil), puffer: puffer, jetzt: .now).antwort.verbindungen.first ?? neu
            guard heimweg?.begonnen == h.begonnen else { return }
        } else {
            geplant.schranken = h.verbindung.schranken
        }
        heimweg?.verbindung = geplant
        schreiben(heimweg, "heimweg")
        if neu.geplatzterUmstieg != nil || neu.entfaellt, !gewarnt {
            gewarnt = true
            if melden {
                Mitteilungen.sofort(Meldung(id: "geplatzt", zeit: .now, titel: neu.entfaellt ? "Deine Bahn fällt aus" : "Anschluss klappt nicht mehr",
                                            text: "Tippe hier, um eine neue Verbindung zu suchen."))
            }
        }
    }

    private func anzeigen() {
        guard let h = heimweg, let s = stand(.now) else { return }
        Mitteilungen.planen(melden ? Fahrt.meldungen(h.verbindung, puffer: puffer, ziel: h.ziel?.name, jetzt: .now) : [])
        if let a = aktivitaet, a.content.state != s {
            Task { await a.update(inhalt(s)) }
        }
    }

    private func inhalt(_ s: Fahrtstand) -> ActivityContent<Fahrtstand> {
        ActivityContent(state: s, staleDate: s.bis.addingTimeInterval(120))
    }

    // MARK: Ablage

    private func lesen<T: Decodable>(_ name: String) -> T? {
        ablage.data(forKey: name).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func schreiben<T: Encodable>(_ wert: T, _ name: String) {
        guard Demo.szene == nil else { return }
        ablage.set(try? JSONEncoder().encode(wert), forKey: name)
    }

    /// Nur für die Bilder aus dem Simulator.
    func vorfuehren(zuhause z: Ziel?, ziel: Ziel?, modus m: Modus, _ a: Fahrplan.Antwort?, lage: Schranken.Lage?, letzte l: Verbindung?, regen: Regen?, bahnhoefe b: [Ziel], zuletzt t: [Ziel]) {
        (zuhause, anderes, modus, regenHier, regenDaheim, bahnhoefe, zuletzt) = (z, ziel, m, regen, regen, b, t)
        if let a { funde[m] = Fund(antwort: a, am: .now, ab: standort.ort ?? Punkt(lat: 0, lon: 0), direktLage: lage, letzte: l, letzteBekannt: true) }
    }
}
