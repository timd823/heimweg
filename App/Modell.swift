import ActivityKit
import Foundation
import Observation

struct Zuhause: Codable, Hashable {
    var name: String
    var adresse: String
    var ort: Punkt
}

/// Ein begonnener Heimweg. Er wird gespeichert, damit er einen Neustart der App übersteht.
struct LaufenderHeimweg: Codable, Hashable {
    var verbindung: Verbindung
    var begonnen: Date
    var frisch: Date
}

@MainActor @Observable
final class Modell {
    static let geteilt = Modell()

    let standort = Standort()
    private(set) var zuhause: Zuhause?
    private(set) var antwort: Fahrplan.Antwort?
    private(set) var letzte: Verbindung?
    /// Die Suche nach der letzten Verbindung ist fertig, auch wenn sie nichts gefunden hat.
    private(set) var letzteBekannt = false
    private(set) var regenHier: Regen?
    private(set) var regenDaheim: Regen?
    private(set) var ohneNetz = false
    private(set) var laedt = false
    private(set) var heimweg: LaufenderHeimweg?

    /// Reserve in Minuten, bevor man losmuss.
    var puffer = 2 { didSet { ablage.set(puffer, forKey: "puffer"); if heimweg != nil { anzeigen() } } }
    var melden = true { didSet { ablage.set(melden, forKey: "melden"); if heimweg != nil { anzeigen() } } }

    @ObservationIgnored private let ablage = UserDefaults.standard
    @ObservationIgnored private var gesuchtAm = Date.distantPast
    @ObservationIgnored private var gesuchtAb: Punkt?
    @ObservationIgnored private var letzteAm = Date.distantPast
    @ObservationIgnored private var letzteAb: Punkt?
    @ObservationIgnored private var regenAm = Date.distantPast
    @ObservationIgnored private var regenAb: Punkt?
    @ObservationIgnored private var begleitung: Task<Void, Never>?
    @ObservationIgnored private var aktivitaet: Activity<HeimwegAttribute>?
    @ObservationIgnored private var gewarnt = false

    private init() {
        puffer = UserDefaults.standard.object(forKey: "puffer") as? Int ?? 2
        melden = UserDefaults.standard.object(forKey: "melden") as? Bool ?? true
        if Demo.szene != nil {
            Demo.einrichten(self)
            return
        }
        zuhause = lesen("zuhause")
        heimweg = lesen("heimweg")
        aktivitaet = Activity<HeimwegAttribute>.activities.first
        if let h = heimweg, h.verbindung.ende.addingTimeInterval(900) > .now {
            begleiten()
        } else {
            heimweg = nil
            ablage.removeObject(forKey: "heimweg")
            Task { for a in Activity<HeimwegAttribute>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
        }
    }

    var entfernung: Double? {
        guard let hier = standort.ort, let ziel = zuhause?.ort else { return nil }
        return hier.meter(bis: ziel)
    }

    func rat(_ jetzt: Date) -> Rat? {
        guard let entfernung else { return nil }
        if entfernung < Auswahl.daheim { return .zuHause }
        guard let antwort else { return nil }
        return Auswahl.rat(antwort, entfernung: entfernung, jetzt: jetzt)
    }

    func wohnen(_ neu: Zuhause) {
        zuhause = neu
        schreiben(neu, "zuhause")
        (antwort, letzte, letzteBekannt, regenDaheim) = (nil, nil, false, nil)
        (gesuchtAm, letzteAm, regenAm) = (.distantPast, .distantPast, .distantPast)
        Task { await aktualisieren() }
    }

    // MARK: Suchen

    /// Darf oft aufgerufen werden. Gefragt wird höchstens einmal pro Minute, der Fahrplandienst wird von Freiwilligen betrieben.
    func aktualisieren(sofort: Bool = false) async {
        guard Demo.szene == nil, heimweg == nil, !laedt, let ziel = zuhause?.ort, let hier = standort.ort, hier.meter(bis: ziel) >= Auswahl.daheim else { return }
        let jetzt = Date.now
        let bewegt = gesuchtAb.map { $0.meter(bis: hier) > 150 } ?? true
        let alter = jetzt.timeIntervalSince(gesuchtAm)
        guard sofort || alter >= 60 || bewegt && alter >= 15 else { return }
        laedt = true
        defer { laedt = false }
        gesuchtAm = jetzt
        async let regen: Void = regenHolen(hier, ziel, jetzt)
        do {
            let neu = try Fahrplan.lesen(await Netz.holen(Fahrplan.naechste(von: hier, nach: ziel, ab: jetzt)))
            if zuhause?.ort == ziel {
                antwort = neu
                gesuchtAb = hier
                ohneNetz = false
                await letzteHolen(hier, ziel, jetzt)
            }
        } catch {
            ohneNetz = true
        }
        await regen
    }

    private func letzteHolen(_ hier: Punkt, _ ziel: Punkt, _ jetzt: Date) async {
        let grenze = Letzte.grenze(jetzt)
        let weit = letzteAb.map { $0.meter(bis: hier) > 500 } ?? true
        let weg = letzte.map { $0.losgehen() < jetzt } ?? false
        guard !letzteBekannt || weit || weg || jetzt.timeIntervalSince(letzteAm) >= 1200 else { return }
        guard let daten = try? await Netz.holen(Fahrplan.spaeteste(von: hier, nach: ziel, bis: grenze)), let a = try? Fahrplan.lesen(daten), zuhause?.ort == ziel else { return }
        letzte = Letzte.finden(a.verbindungen, ueblich: antwort?.verbindungen.filter { !$0.entfaellt }.map(\.dauer).min(), jetzt: jetzt, grenze: grenze)
        (letzteBekannt, letzteAm, letzteAb) = (true, jetzt, hier)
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
        heimweg = LaufenderHeimweg(verbindung: v, begonnen: .now, frisch: gesuchtAm)
        schreiben(heimweg, "heimweg")
        if Demo.szene == nil, melden {
            Task {
                _ = await Mitteilungen.erlauben()
                if self.heimweg != nil { self.anzeigen() }
            }
        }
        if ActivityAuthorizationInfo().areActivitiesEnabled, let s = stand(.now) {
            aktivitaet = try? Activity.request(attributes: HeimwegAttribute(ziel: zuhause?.name ?? "Zuhause"), content: inhalt(s))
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
        gesuchtAm = .distantPast
        if let a = aktivitaet {
            aktivitaet = nil
            let ende = Fahrtstand(phase: .angekommen, von: h.begonnen, bis: .now, ankunft: .now)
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
        heimweg.map { Fahrt.stand($0.verbindung, puffer: puffer, begonnen: $0.begonnen, jetzt: jetzt) }
    }

    /// Läuft bis zur Ankunft: Zeiten auffrischen, Sperrbildschirm und Mitteilungen nachziehen.
    private func begleiten() {
        standort.begleiten(true)
        begleitung?.cancel()
        begleitung = Task {
            while !Task.isCancelled, let h = heimweg {
                if Date.now.timeIntervalSince(h.frisch) >= 60 { await auffrischen() }
                guard !Task.isCancelled, let h = heimweg else { return }
                if let entfernung, entfernung < Auswahl.daheim { return beenden(angekommen: true) }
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
        guard h.verbindung.ersteFahrt != nil,
              let daten = try? await Netz.holen(Fahrplan.auffrischen(h.verbindung.id)),
              let neu = try? Fahrplan.eineLesen(daten), neu.fahrten.count == h.verbindung.fahrten.count,
              heimweg?.begonnen == h.begonnen else { return }
        heimweg?.verbindung = neu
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
        Mitteilungen.planen(melden ? Fahrt.meldungen(h.verbindung, puffer: puffer, jetzt: .now) : [])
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
    func vorfuehren(_ z: Zuhause?, _ a: Fahrplan.Antwort?, _ l: Verbindung?, _ hier: Regen?, _ daheim: Regen?) {
        (zuhause, antwort, letzte, letzteBekannt, regenHier, regenDaheim) = (z, a, l, true, hier, daheim)
    }
}
