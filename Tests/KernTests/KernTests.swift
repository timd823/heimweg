import XCTest
@testable import HeimwegKern

private let berlin = TimeZone(identifier: "Europe/Berlin")!
private func t(_ uhr: String, tag: String = "2026-12-30") -> Date { Zeit.lesen("\(tag)T\(uhr):00+01:00")! }

private func fuss(_ von: String, _ bis: String) -> Abschnitt {
    let p = Punkt(lat: 52.5, lon: 13.4)
    return Abschnitt(art: .fuss, von: Halt(name: "A", ort: p, zeit: t(von), geplant: t(von)), nach: Halt(name: "B", ort: p, zeit: t(bis), geplant: t(bis)))
}

private func fahrt(_ linie: String, _ von: String, _ bis: String, ab: String = "Mitte", an: String = "Ostkreuz", gleis: String? = nil, plus: Int = 0, entfaellt: Bool = false) -> Abschnitt {
    let p = Punkt(lat: 52.5, lon: 13.4)
    return Abschnitt(art: .sbahn, linie: Linie(name: linie, art: .sbahn),
                     von: Halt(name: ab, ort: p, gleis: gleis, zeit: t(von), geplant: t(von).addingTimeInterval(Double(-plus * 60))),
                     nach: Halt(name: an, ort: p, zeit: t(bis), geplant: t(bis)), entfaellt: entfaellt)
}

private func verbindung(_ teile: Abschnitt...) -> Verbindung {
    Verbindung(id: UUID().uuidString, abschnitte: teile, umstiege: max(0, teile.filter(\.istFahrt).count - 1))
}

final class ZeitTests: XCTestCase {
    func testLesenUndSchreiben() {
        XCTAssertEqual(Zeit.lesen("2026-12-30T22:41:00Z"), Zeit.lesen("2026-12-30T23:41:00+01:00"))
        XCTAssertNotNil(Zeit.lesen("2026-12-30T22:41:00.123Z"))
        XCTAssertNil(Zeit.lesen("heute"))
        XCTAssertEqual(Zeit.schreiben(t("23:41")), "2026-12-30T22:41:00Z")
        XCTAssertEqual(Zeit.uhr(t("00:05"), berlin), "00:05")
    }

    func testDauer() {
        XCTAssertEqual(Zeit.dauer(490), "8 Min")
        XCTAssertEqual(Zeit.dauer(3900), "1 Std 5 Min")
        XCTAssertEqual(Zeit.dauer(7200), "2 Std")
        XCTAssertEqual(Zeit.dauer(-50), "0 Min")
    }
}

final class StreckeTests: XCTestCase {
    func testBeispielVonGoogle() {
        let p = Strecke.entpacken("_p~iF~ps|U_ulLnnqC_mqNvxq`@", stellen: 5)
        XCTAssertEqual(p.count, 3)
        XCTAssertEqual(p[0].lat, 38.5, accuracy: 1e-6)
        XCTAssertEqual(p[0].lon, -120.2, accuracy: 1e-6)
        XCTAssertEqual(p[2].lat, 43.252, accuracy: 1e-6)
        XCTAssertEqual(p[2].lon, -126.453, accuracy: 1e-6)
    }

    func testKaputteLinie() {
        XCTAssertTrue(Strecke.entpacken("", stellen: 6).isEmpty)
        XCTAssertTrue(Strecke.entpacken("~~~~~~~~~~~~~~~~~~~~~~~~~~", stellen: 6).isEmpty)
        XCTAssertTrue(Strecke.entpacken("\u{1}\u{2}äöü", stellen: 6).isEmpty)
    }

    func testEntfernung() {
        // Berlin Hauptbahnhof bis Alexanderplatz sind gut zweieinhalb Kilometer Luftlinie.
        XCTAssertEqual(Punkt(lat: 52.5251, lon: 13.3694).meter(bis: Punkt(lat: 52.5219, lon: 13.4132)), 2980, accuracy: 60)
    }
}

final class FahrplanTests: XCTestCase {
    private func json(_ zweite: String = "", kaputt: String = "") -> Data {
        Data("""
        {"requestParameters":{},"debugOutput":{},"from":{"name":"START","lat":52.5,"lon":13.4},"to":{"name":"END","lat":52.51,"lon":13.5},
        "direct":[{"id":"w","duration":2400,"startTime":"2026-12-30T22:00:00Z","endTime":"2026-12-30T22:40:00Z","transfers":0,"legs":[
          {"mode":"WALK","from":{"name":"START","lat":52.5,"lon":13.4},"to":{"name":"END","lat":52.51,"lon":13.5},"duration":2400,
           "startTime":"2026-12-30T22:00:00Z","endTime":"2026-12-30T22:40:00Z","scheduledStartTime":"2026-12-30T22:00:00Z","scheduledEndTime":"2026-12-30T22:40:00Z",
           "realTime":false,"scheduled":true,"distance":3100.5,"legGeometry":{"points":"","precision":6,"length":0}}]}],
        "itineraries":[\(kaputt){"id":"a+b/c=","duration":1980,"startTime":"2026-12-30T22:08:00Z","endTime":"2026-12-30T22:41:00Z","transfers":0,"legs":[
          {"mode":"WALK","from":{"name":"START","lat":52.5,"lon":13.4},"to":{"name":"S+U Alexanderplatz Bhf (Berlin)","lat":52.52,"lon":13.41},"duration":240,
           "startTime":"2026-12-30T22:08:00Z","endTime":"2026-12-30T22:12:00Z","scheduledStartTime":"2026-12-30T22:05:00Z","scheduledEndTime":"2026-12-30T22:09:00Z",
           "realTime":true,"scheduled":true,"distance":310,"legGeometry":{"points":"_p~iF~ps|U","precision":5,"length":1}},
          {"mode":"SUBURBAN","from":{"name":"U Alexanderplatz (Berlin) [Tram]","lat":52.52,"lon":13.41,"track":"Gl. 4","scheduledTrack":"3"},
           "to":{"name":"Frankfurt (Oder)","lat":52.50,"lon":13.47},"duration":600,
           "startTime":"2026-12-30T22:12:00Z","endTime":"2026-12-30T22:22:00Z","scheduledStartTime":"2026-12-30T22:09:00Z","scheduledEndTime":"2026-12-30T22:21:00Z",
           "realTime":true,"scheduled":true,"headsign":"Ahrensfelde","routeShortName":"S7","displayName":"S7 (3742)","routeColor":"816da6","routeTextColor":"FFFFFF",
           "intermediateStops":[{"name":"Jannowitzbrücke","lat":52.51,"lon":13.42,"arrival":"2026-12-30T22:14:00Z","departure":"2026-12-30T22:14:30Z"}],
           "alerts":[{"headerText":"Bauarbeiten","descriptionText":"x"},{"headerText":"Bauarbeiten","descriptionText":"y"}],
           "legGeometry":{"points":"","precision":6,"length":0}},
          {"mode":"WALK","from":{"name":"Ostkreuz","lat":52.50,"lon":13.47},"to":{"name":"END","lat":52.51,"lon":13.5},"duration":1140,
           "startTime":"2026-12-30T22:22:00Z","endTime":"2026-12-30T22:41:00Z","scheduledStartTime":"2026-12-30T22:21:00Z","scheduledEndTime":"2026-12-30T22:40:00Z",
           "realTime":false,"scheduled":true,"distance":900,"legGeometry":{"points":"","precision":6,"length":0}}]}\(zweite)],
        "previousPageCursor":"","nextPageCursor":""}
        """.utf8)
    }

    func testLesen() throws {
        let a = try Fahrplan.lesen(json())
        XCTAssertEqual(a.verbindungen.count, 1)
        XCTAssertEqual(a.direkt?.dauer, 2400)
        let v = a.verbindungen[0], s = v.fahrten[0]
        XCTAssertEqual(s.linie, Linie(name: "S7", art: .sbahn, farbe: "816DA6", schrift: "FFFFFF"))
        XCTAssertEqual(s.verspaetung, 3)
        XCTAssertEqual(s.von.gleis, "Gleis 4")
        XCTAssertTrue(s.von.gleisNeu)
        XCTAssertEqual(s.von.name, "U Alexanderplatz")
        XCTAssertEqual(s.nach.name, "Frankfurt (Oder)")
        XCTAssertFalse(s.nach.gleisNeu)
        XCTAssertEqual(s.zwischenhalte.map(\.name), ["Jannowitzbrücke"])
        XCTAssertEqual(s.hinweise, ["Bauarbeiten"])
        XCTAssertEqual(v.abschnitte[0].weg.count, 1)
        XCTAssertEqual(v.losgehen(puffer: 2), t("23:06"))
        XCTAssertTrue(v.echtzeit)
    }

    /// Kommt eine Verbindung in unbekannter Form, bleiben die anderen erhalten.
    func testKaputteVerbindungStoertNicht() throws {
        XCTAssertEqual(try Fahrplan.lesen(json(kaputt: "{\"legs\":7},")).verbindungen.count, 1)
        XCTAssertThrowsError(try Fahrplan.lesen(Data("{\"error\":\"kaputt\"}".utf8)))
    }

    func testAdressen() {
        let u = Fahrplan.naechste(von: Punkt(lat: 52.5, lon: 13.4), nach: Punkt(lat: 48.1, lon: 11.5), ab: t("23:00")).absoluteString
        XCTAssertTrue(u.hasPrefix("https://api.transitous.org/api/v6/plan?fromPlace=52.50000,13.40000&toPlace=48.10000,11.50000"), u)
        XCTAssertTrue(u.contains("time=2026-12-30T22:00:00Z"), u)
        // Ein Plus in der Kennung würde sonst als Leerzeichen ankommen.
        XCTAssertTrue(Fahrplan.auffrischen("a+b/c=&x").absoluteString.contains("itineraryId=a%2Bb/c%3D%26x"), Fahrplan.auffrischen("a+b/c=&x").absoluteString)
    }
}

final class AuswahlTests: XCTestCase {
    private let jetzt = t("23:00")

    func testLosgehenRechnetFusswegUndPufferAb() {
        let v = verbindung(fuss("23:05", "23:12"), fahrt("S7", "23:12", "23:22"), fuss("23:22", "23:30"))
        XCTAssertEqual(v.losgehen(), t("23:05"))
        XCTAssertEqual(v.losgehen(puffer: 3), t("23:02"))
        // Hat die Bahn Verspätung, darf man später los, auch wenn der Fußweg noch die alten Zeiten hat.
        let spaet = verbindung(fuss("23:05", "23:12"), fahrt("S7", "23:17", "23:27", plus: 5), fuss("23:27", "23:35"))
        XCTAssertEqual(spaet.losgehen(), t("23:10"))
    }

    func testRatNimmtDieFruehesteAnkunft() {
        let langsam = verbindung(fuss("23:02", "23:05"), fahrt("Bus", "23:05", "23:50"))
        let schnell = verbindung(fuss("23:06", "23:10"), fahrt("S7", "23:10", "23:30"))
        XCTAssertEqual(rat([langsam, schnell]), .fahrt(schnell))
    }

    func testUmstiegMussSichLohnen() {
        let direkt = verbindung(fuss("23:02", "23:05"), fahrt("S7", "23:05", "23:33"))
        let knapp = verbindung(fuss("23:02", "23:05"), fahrt("S5", "23:05", "23:15"), fahrt("U5", "23:20", "23:31"))
        XCTAssertEqual(rat([direkt, knapp]), .fahrt(direkt))
    }

    func testVerpassteUndAusgefalleneZaehlenNicht() {
        let weg = verbindung(fuss("22:55", "23:01"), fahrt("S7", "23:01", "23:20"))
        let aus = verbindung(fuss("23:05", "23:10"), fahrt("S7", "23:10", "23:30", entfaellt: true))
        let geplatzt = verbindung(fuss("23:05", "23:10"), fahrt("S7", "23:10", "23:30"), fuss("23:30", "23:34"), fahrt("U5", "23:32", "23:40"))
        XCTAssertEqual(rat([weg, aus, geplatzt]), .nichts)
        XCTAssertEqual(geplatzt.geplatzterUmstieg?.linie?.name, "U5")
    }

    func testZuFussWennSchneller() {
        let bahn = verbindung(fuss("23:15", "23:20"), fahrt("S7", "23:20", "23:30"))
        let laufen = verbindung(fuss("23:00", "23:18"))
        XCTAssertEqual(rat([bahn], laufen), .direkt(laufen))
        XCTAssertEqual(rat([bahn], verbindung(fuss("23:00", "23:45"))), .fahrt(bahn))
        XCTAssertEqual(rat([bahn], laufen, entfernung: 50), .da)
        XCTAssertEqual(rat([], laufen), .direkt(laufen))
    }

    func testEile() {
        XCTAssertEqual(Auswahl.eile(bis: t("23:10"), jetzt: jetzt), .ruhig)
        XCTAssertEqual(Auswahl.eile(bis: t("23:04"), jetzt: jetzt), .bald)
        XCTAssertEqual(Auswahl.eile(bis: jetzt.addingTimeInterval(59), jetzt: jetzt), .jetzt)
        XCTAssertEqual(Auswahl.minuten(bis: jetzt.addingTimeInterval(119), jetzt: jetzt), 1)
        XCTAssertEqual(Auswahl.minuten(bis: jetzt.addingTimeInterval(-119), jetzt: jetzt), 0)
    }

    private func rat(_ v: [Verbindung], _ laufen: Verbindung? = nil, entfernung: Double = 5000) -> Rat {
        Auswahl.rat(Fahrplan.Antwort(verbindungen: v, direkt: laufen), entfernung: entfernung, jetzt: jetzt)
    }
}

final class LetzteTests: XCTestCase {
    func testGrenze() {
        XCTAssertEqual(Letzte.grenze(t("23:00"), berlin), t("04:00", tag: "2026-12-31"))
        XCTAssertEqual(Letzte.grenze(t("01:00", tag: "2026-12-31"), berlin), t("04:00", tag: "2026-12-31"))
        XCTAssertEqual(Letzte.grenze(t("05:00"), berlin), t("04:00", tag: "2026-12-31"))
    }

    /// Um 23:50 fährt die letzte Bahn. Wer später losgeht, wartet bis zum ersten Zug am Morgen.
    func testLangesWartenZaehltNicht() {
        let g = t("04:00", tag: "2026-12-31")
        let letzte = verbindung(fuss("23:45", "23:50"), fahrt("S7", "23:50", "23:59"))
        var warten = verbindung(fuss("23:55", "23:58"), fahrt("Bus", "23:58", "23:59"))
        warten.abschnitte.append(Abschnitt(art: .zug, von: warten.abschnitte[1].nach,
                                           nach: Halt(name: "Ziel", ort: Punkt(lat: 0, lon: 0), zeit: t("03:55", tag: "2026-12-31"), geplant: t("03:55", tag: "2026-12-31"))))
        XCTAssertEqual(Letzte.finden([letzte, warten], ueblich: 900, jetzt: t("23:00"), grenze: g), letzte)
        XCTAssertNil(Letzte.finden([warten], ueblich: 900, jetzt: t("23:00"), grenze: g))
        XCTAssertNil(Letzte.finden([letzte], ueblich: nil, jetzt: t("23:46"), grenze: g))
        XCTAssertNil(Letzte.finden([], ueblich: 900, jetzt: t("23:00"), grenze: g))
    }
}

final class RegenTests: XCTestCase {
    private let jetzt = t("23:00")
    private func regen(_ m: Double...) -> Regen {
        Regen(werte: m.enumerated().map { Regen.Wert(zeit: jetzt.addingTimeInterval(Double($0.offset) * 300), menge: $0.element) })
    }

    func testLesen() throws {
        let r = try Regen.lesen(Data(#"{"radar":[{"timestamp":"2026-12-30T22:05:00+00:00","source":"x","precipitation_5":[[10,20,0],[10,20,null],[0,20,0]]},{"timestamp":"2026-12-30T22:00:00+00:00","source":"x","precipitation_5":[[0,0],[0,0]]}],"geometry":{},"bbox":[1,2,3,4],"latlon_position":{"x":1,"y":1}}"#.utf8))
        XCTAssertEqual(r.werte.map(\.zeit), [t("23:00"), t("23:05")])
        XCTAssertEqual(r.werte[1].menge, 1.2, accuracy: 0.001)
    }

    func testAussicht() {
        XCTAssertEqual(regen(0, 0.1, 0, 0).aussicht(jetzt), .trocken)
        XCTAssertEqual(regen(0, 0, 1, 2).aussicht(jetzt), .kommt(t("23:10")))
        XCTAssertEqual(regen(1, 1, 0, 0).aussicht(jetzt), .endet(t("23:10")))
        // Fünf trockene Minuten zwischendrin sind kein Ende.
        XCTAssertEqual(regen(1, 0, 1, 1).aussicht(jetzt), .bleibt)
        XCTAssertNil(regen().aussicht(jetzt))
        // Alte Werte zählen nicht.
        XCTAssertEqual(regen(5, 5, 0, 0).aussicht(t("23:10")), .trocken)
    }

    func testSchirmNurWennManDraussenIst() {
        let v = verbindung(fuss("23:00", "23:05"), fahrt("S7", "23:05", "23:15"), fuss("23:15", "23:20"))
        XCTAssertFalse(Regen.schirm(v, hier: regen(0, 2, 2, 0, 0), daheim: regen(0, 0, 0, 0, 0)))
        XCTAssertTrue(Regen.schirm(v, hier: regen(0, 0, 0, 0, 0), daheim: regen(0, 0, 0, 1, 0)))
        XCTAssertTrue(Regen.schirm(v, hier: regen(1, 0, 0, 0, 0), daheim: nil))
        XCTAssertFalse(Regen.schirm(v, hier: nil, daheim: nil))
    }
}

final class FahrtTests: XCTestCase {
    private let v = verbindung(fuss("23:08", "23:12"), fahrt("S7", "23:12", "23:22", ab: "Alexanderplatz", an: "Ostkreuz", gleis: "Gleis 3", plus: 2),
                               fuss("23:22", "23:25"), fahrt("S41", "23:27", "23:30", ab: "Ostkreuz", an: "Frankfurter Allee", gleis: "Gleis 11"), fuss("23:30", "23:36"))

    private func stand(_ uhr: String) -> Fahrtstand { Fahrt.stand(v, puffer: 2, begonnen: t("23:00"), jetzt: t(uhr)) }

    func testPhasen() {
        XCTAssertEqual(stand("23:01").phase, .losgehen)
        XCTAssertEqual(stand("23:01").bis, t("23:06"))
        XCTAssertEqual(stand("23:01").hinweis, "Alexanderplatz, Gleis 3")
        XCTAssertEqual(stand("23:01").verspaetung, 2)
        XCTAssertEqual(stand("23:07").phase, .zurHaltestelle)
        XCTAssertEqual(stand("23:07").bis, t("23:12"))
        XCTAssertEqual(stand("23:15").phase, .fahren)
        XCTAssertEqual(stand("23:15").hinweis, "Ausstieg Ostkreuz")
        XCTAssertEqual(stand("23:15").danach?.name, "S41")
        XCTAssertEqual(stand("23:23").phase, .umsteigen)
        XCTAssertEqual(stand("23:23").linie?.name, "S41")
        XCTAssertEqual(stand("23:28").ort, "Frankfurter Allee")
        XCTAssertNil(stand("23:28").danach)
        XCTAssertEqual(stand("23:32").phase, .heimgehen)
        XCTAssertEqual(stand("23:36").phase, .angekommen)
        for m in 0...59 {
            let s = stand(String(format: "23:%02d", m))
            XCTAssertLessThanOrEqual(s.von, s.bis, "Minute \(m)")
        }
    }

    func testWechsel() {
        var zeit = t("23:00"), alle: [String] = []
        while let n = Fahrt.naechsterWechsel(v, puffer: 2, jetzt: zeit) {
            alle.append(Zeit.uhr(n, berlin))
            zeit = n
        }
        XCTAssertEqual(alle, ["23:06", "23:12", "23:22", "23:27", "23:30", "23:36"])
    }

    func testMeldungen() {
        let m = Fahrt.meldungen(v, puffer: 2, jetzt: t("23:00"), zone: berlin)
        XCTAssertEqual(m.map { Zeit.uhr($0.zeit, berlin) }, ["23:06", "23:20", "23:29"])
        XCTAssertEqual(m[0].text, "S7 um 23:12 ab Alexanderplatz, Gleis 3")
        XCTAssertEqual(m[1].titel, "Gleich aussteigen: Ostkreuz")
        XCTAssertEqual(m[1].text, "Dann weiter mit S41 um 23:27, Gleis 11.")
        XCTAssertEqual(m[2].text, "Du bist um 23:36 zu Hause.")
        XCTAssertEqual(Fahrt.meldungen(v, puffer: 2, jetzt: t("23:21"), zone: berlin).count, 1)
    }

    func testNurZuFuss() {
        let w = verbindung(fuss("23:00", "23:15"))
        XCTAssertEqual(Fahrt.stand(w, puffer: 2, begonnen: t("23:00"), jetzt: t("23:05")).phase, .heimgehen)
        XCTAssertTrue(Fahrt.meldungen(w, puffer: 2, jetzt: t("23:00")).isEmpty)
    }

    /// Mehr als 4 KB nimmt iOS für den Sperrbildschirm nicht an.
    func testStandIstKlein() throws {
        XCTAssertLessThan(try JSONEncoder().encode(stand("23:15")).count, 1000)
    }
}

final class ModusTests: XCTestCase {
    private let a = Punkt(lat: 52.5, lon: 13.4), b = Punkt(lat: 52.52, lon: 13.45)

    private func rad(_ von: String, _ bis: String) -> Abschnitt {
        var r = fuss(von, bis)
        r.art = .rad
        return r
    }

    func testAdressenJeModus() {
        let rad = Fahrplan.naechste(von: a, nach: b, ab: t("23:00"), modus: .rad).absoluteString
        XCTAssertTrue(rad.contains("directModes=BIKE") && rad.contains("preTransitModes=BIKE") && rad.contains("cyclingSpeed=6.944"), rad)
        XCTAssertTrue(Fahrplan.naechste(von: a, nach: b, ab: t("23:00"), modus: .scooter).absoluteString.contains("cyclingSpeed=5.556"))
        let fuss = Fahrplan.naechste(von: a, nach: b, ab: t("23:00"), modus: .fuss).absoluteString
        XCTAssertTrue(fuss.contains("transitModes=&"), fuss)
        XCTAssertFalse(fuss.contains("cyclingSpeed"))
        XCTAssertFalse(Fahrplan.naechste(von: a, nach: b, ab: t("23:00")).absoluteString.contains("BIKE"))
        XCTAssertTrue(Fahrplan.auffrischen("x", modus: .rad).absoluteString.contains("preTransitModes=BIKE"))
    }

    func testScooterFaehrtImZugMit() throws {
        let a = Punkt(lat: 50.9916, lon: 7.1350), b = Punkt(lat: 50.9580, lon: 6.9700)
        for u in [Fahrplan.naechste(von: a, nach: b, ab: t("23:00"), modus: .scooter), Fahrplan.spaeteste(von: a, nach: b, bis: t("23:00"), modus: .scooter)].map(\.absoluteString) {
            XCTAssertTrue(u.contains("postTransitModes=BIKE") && u.contains("SUBURBAN"), u)
            XCTAssertFalse(u.contains("BUS") || u.contains("TRAM") || u.contains("SUBWAY"), u)
        }
        XCTAssertTrue(Fahrplan.auffrischen("x", modus: .scooter).absoluteString.contains("postTransitModes=BIKE"))
        XCTAssertFalse(Fahrplan.naechste(von: a, nach: b, ab: t("23:00"), modus: .rad).absoluteString.contains("postTransitModes"))
        XCTAssertFalse(Fahrplan.naechste(von: a, nach: b, ab: t("23:00"), modus: .scooter, tempo: Tempo(mitnehmen: false)).absoluteString.contains("ransitModes=HIGHSPEED"))
        // Einstellungen aus älteren Fassungen bleiben lesbar.
        XCTAssertEqual(try JSONDecoder().decode(Tempo.self, from: Data(#"{"rad":18,"scooter":15}"#.utf8)), Tempo(rad: 18, scooter: 15, mitnehmen: true))
    }

    func testRadWirdZumScooter() throws {
        let json = Data(#"{"itineraries":[],"direct":[{"id":"d","startTime":"2026-12-30T22:00:00Z","transfers":0,"legs":[{"mode":"BIKE","from":{"name":"START","lat":52.5,"lon":13.4},"to":{"name":"END","lat":52.52,"lon":13.45},"startTime":"2026-12-30T22:00:00Z","endTime":"2026-12-30T22:12:00Z","distance":4000}]}]}"#.utf8)
        let s = try XCTUnwrap(Fahrplan.lesen(json, modus: .scooter).direkt)
        XCTAssertEqual(s.abschnitte[0].art, .scooter)
        XCTAssertNil(s.ersteFahrt)
        XCTAssertNil(s.abschnitte[0].linie)
        XCTAssertEqual(try Fahrplan.lesen(json, modus: .rad).direkt?.abschnitte[0].art, .rad)
    }

    /// Mit dem Rad lohnt sich die Bahn erst, wenn sie samt Abstellen deutlich schneller ist.
    func testRadOderBahn() {
        let durch = verbindung(rad("23:00", "23:41")), bahn = verbindung(rad("23:03", "23:13"), fahrt("S11", "23:13", "23:33"), fuss("23:33", "23:37"))
        func rat(_ d: Verbindung) -> Rat { Auswahl.rat(Fahrplan.Antwort(verbindungen: [bahn], direkt: d), entfernung: 9000, modus: .rad, jetzt: t("23:00")) }
        XCTAssertEqual(rat(durch), .fahrt(bahn))
        let kurz = verbindung(rad("23:00", "23:39"))
        XCTAssertEqual(rat(kurz), .direkt(kurz))
        XCTAssertEqual(Auswahl.rat(Fahrplan.Antwort(verbindungen: [bahn], direkt: durch), entfernung: 9000, modus: .fuss, jetzt: t("23:00")), .direkt(durch))
    }

    func testUnterwegsMitDemRad() {
        let v = verbindung(rad("23:05", "23:20"))
        func s(_ uhr: String) -> Fahrtstand { Fahrt.stand(v, puffer: 2, begonnen: t("23:00"), ziel: "Ostkreuz", jetzt: t(uhr)) }
        XCTAssertEqual(s("23:01").titel, "Losfahren in")
        XCTAssertEqual(s("23:01").bis, t("23:05"))
        XCTAssertEqual(s("23:01").hinweis, "Ostkreuz")
        XCTAssertEqual(s("23:10").titel, "Am Ziel in")
        XCTAssertEqual(s("23:10").hinweis, "Mit dem Fahrrad")
        XCTAssertEqual(s("23:20").titel, "Du bist da")
        let m = Fahrt.meldungen(v, puffer: 2, ziel: "Ostkreuz", jetzt: t("23:00"), zone: berlin)
        XCTAssertEqual(m.map(\.titel), ["Jetzt losfahren"])
        XCTAssertEqual(m[0].zeit, t("23:05"))
        // Zum Bahnhof mit dem Rad, das letzte Stück zu Fuß.
        let g = verbindung(rad("23:03", "23:13"), fahrt("S11", "23:13", "23:33"), fuss("23:33", "23:37"))
        XCTAssertEqual(Fahrt.stand(g, puffer: 0, begonnen: t("23:00"), jetzt: t("23:01")).titel, "Losfahren in")
        XCTAssertEqual(Fahrt.stand(g, puffer: 0, begonnen: t("23:00"), jetzt: t("23:35")).hinweis, "Zu Fuß")
    }

    func testBahnhoefe() throws {
        let json = Data(#"[{"name":"Weit weg","lat":52.53,"lon":13.4,"modes":["SUBURBAN"]},{"name":"S Nah (Berlin)","lat":52.501,"lon":13.4,"modes":["SUBURBAN","BUS"]},{"name":"Berlin Nah","lat":52.5011,"lon":13.4,"modes":["REGIONAL_RAIL"]},{"name":"Bushalt","lat":52.5,"lon":13.4,"modes":["BUS"]}]"#.utf8)
        XCTAssertEqual(try Fahrplan.bahnhoefeLesen(json, um: a).map(\.name), ["S Nah", "Weit weg"])
        XCTAssertTrue(Fahrplan.bahnhoefe(um: a).absoluteString.contains("min=52.45000,13.3"))
    }
}

final class SchrankenTests: XCTestCase {
    /// Der Weg geht 2 km nach Osten, die Gleise kreuzen genau in der Mitte.
    private let weg = [Punkt(lat: 52, lon: 13), Punkt(lat: 52, lon: 13.0291)]
    private let mitte = Punkt(lat: 52, lon: 13.01455)
    private func schranke(_ bauart: Schranke.Bauart = .halb, _ p: Punkt? = nil) -> Schranke { Schranke(id: 1, ort: p ?? mitte, bauart: bauart) }
    /// Fährt vier Minuten von Süden nach Norden und ist nach zwei Minuten am Übergang.
    private func zug(_ uhr: String, _ name: String = "S8", echt: Bool = true) -> Zug {
        Zug(name: name, weg: [Punkt(lat: 51.98, lon: 13.01455), Punkt(lat: 52.02, lon: 13.01455)], ab: t(uhr).addingTimeInterval(-120), an: t(uhr).addingTimeInterval(120), echtzeit: echt)
    }
    private func rad(_ von: String, _ bis: String) -> Abschnitt {
        var r = fuss(von, bis)
        r.art = .rad
        return r
    }
    private func lage(_ zuege: [Zug]?, _ s: Schranke? = nil) -> Schranken.Lage { Schranken.Lage(weg: weg, schranken: [s ?? schranke()], zuege: zuege, bis: t("23:59")) }

    func testLesen() throws {
        let s = try Schranken.lesen(Data(#"{"version":0.6,"elements":[{"type":"node","id":1,"lat":52,"lon":13,"tags":{"railway":"level_crossing","crossing:barrier":"half"}},{"type":"node","id":2,"lat":52,"lon":13,"tags":{"railway":"level_crossing","crossing:barrier":"no"}},{"type":"node","id":3,"lat":52,"lon":13,"tags":{"railway":"level_crossing"}},{"type":"node","id":4,"lat":52,"lon":13,"tags":{"railway":"crossing"}},{"type":"node","id":5000000000,"lat":52,"lon":13,"tags":{"railway":"crossing","crossing:barrier":"full","railway:ref":"BÜ Dorfstraße","crossing:supervision":"camera"}}]}"#.utf8))
        XCTAssertEqual(s.map(\.name), [nil, nil, "Dorfstraße"])
        XCTAssertEqual(s.map(\.vorlauf), [60, 120, 180])
        XCTAssertEqual(s.map(\.id), [1, 3, 5_000_000_000])
        XCTAssertEqual(s.map(\.bauart), [.halb, .unbekannt, .voll])
    }

    func testZuegeLesen() throws {
        let z = try Schranken.zuegeLesen(Data(#"[{"trips":[{"tripId":"a","displayName":"RE7 (3742)"}],"mode":"REGIONAL_RAIL","distance":1,"departure":"2026-12-30T22:00:00Z","arrival":"2026-12-30T22:04:00Z","realTime":true,"polyline":"_p~iF~ps|U_ulLnnqC"},{"trips":[],"mode":"COACH","departure":"2026-12-30T22:00:00Z","arrival":"2026-12-30T22:04:00Z","polyline":""}]"#.utf8))
        XCTAssertEqual(z.map(\.name), ["RE7"])
        XCTAssertEqual(z[0].weg.count, 2)
    }

    /// Der Dienst soll den genauen Weg nicht erfahren.
    func testKastenIstGrob() throws {
        let k = try XCTUnwrap(Kasten(weg, rand: 0.002)).grob
        let u = Schranken.adresse(k).absoluteString.removingPercentEncoding ?? ""
        XCTAssertTrue(u.contains("(51.99,12.99,52.01,13.04)"), u)
        XCTAssertTrue(k.enthaelt(try XCTUnwrap(Kasten(weg, rand: 0.002))))
        XCTAssertNil(Kasten([], rand: 1))
    }

    func testAufWeg() {
        let q = Schranken.aufWeg(weg, [schranke()])
        XCTAssertEqual(q.count, 1)
        XCTAssertEqual(q[0].anteil, 0.5, accuracy: 0.01)
        // Zu weit weg
        XCTAssertTrue(Schranken.aufWeg(weg, [schranke(.halb, Punkt(lat: 52.0005, lon: 13.01455))]).isEmpty)
        // Zwei Gleise sind eine Schranke, und die langsamere Bauart zählt.
        let zwei = Schranken.aufWeg(weg, [schranke(), Schranke(id: 2, ort: Punkt(lat: 52, lon: 13.0147), bauart: .voll)])
        XCTAssertEqual(zwei.map(\.schranke.bauart), [.voll])
    }

    /// Wer vor den Gleisen abbiegt, muss nicht hinüber.
    func testAbbiegenVorDenGleisen() {
        let vorher = [Punkt(lat: 52, lon: 13), Punkt(lat: 52, lon: 13.0144), Punkt(lat: 52.01, lon: 13.0144)]
        XCTAssertEqual(Schranken.aufWeg(vorher, [schranke()]).count, 1)
        XCTAssertTrue(Schranken.aufWeg(vorher, [schranke()], zuege: [zug("23:10")]).isEmpty)
        XCTAssertEqual(Schranken.aufWeg(weg, [schranke()], zuege: [zug("23:10")]).count, 1)
    }

    func testSperren() {
        let s = Schranken.sperren(schranke(), [zug("23:10")])
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(s[0].von.timeIntervalSince(t("23:10")), -90, accuracy: 1)
        XCTAssertEqual(s[0].bis.timeIntervalSince(t("23:10")), 50, accuracy: 1)
        // Vollschranken schließen früher, ohne Echtzeit gibt es mehr Luft.
        XCTAssertEqual(Schranken.sperren(schranke(.voll), [zug("23:10", echt: false)])[0].von.timeIntervalSince(t("23:10")), -180, accuracy: 1)
        // Zwei Züge kurz hintereinander: Sie bleibt unten.
        let zwei = Schranken.sperren(schranke(), [zug("23:12", "RB40"), zug("23:10")])
        XCTAssertEqual(zwei.map(\.zug), ["S8, RB40"])
        // Ein Zug auf einer anderen Strecke zählt nicht.
        XCTAssertTrue(Schranken.sperren(schranke(.halb, Punkt(lat: 52, lon: 13.02)), [zug("23:10")]).isEmpty)
    }

    /// Zehn Minuten Fahrt, nach fünf am Übergang. Der Zug kommt um 23:05, also sperrt er von 23:03:30 bis 23:05:50.
    func testDirektWartetAufDieOffeneSchranke() throws {
        let v = verbindung(rad("23:00", "23:10"))
        let n = Schranken.direkt(v, lage([zug("23:05")]), jetzt: t("23:00"))
        XCTAssertEqual(n.start.timeIntervalSince(t("23:00")), 60, accuracy: 16)
        let s = try XCTUnwrap(n.schranken?.stellen.first)
        XCTAssertTrue(s.offen)
        XCTAssertGreaterThanOrEqual(s.ankunft, t("23:05").addingTimeInterval(49))
        // Fahrzeit plus die Minute für Stau
        XCTAssertEqual(n.dauer, 660, accuracy: 1)
        XCTAssertEqual(n.schranken?.warten, 0)
        // Auch die Minute Reserve muss noch vor dem nächsten Zug liegen.
        XCTAssertGreaterThan(Schranken.direkt(v, lage([zug("23:07")]), jetzt: t("23:00")).start, t("23:02"))
        XCTAssertEqual(Schranken.direkt(v, lage([zug("23:30")]), jetzt: t("23:00")).start, t("23:00"))
    }

    /// Die Losfahrzeit darf nicht mit der Uhr mitwandern.
    func testDirektBleibtStehen() {
        let v = verbindung(rad("23:00", "23:10")), l = lage([zug("23:05")])
        let erste = Schranken.direkt(v, l, jetzt: t("23:00")).start
        for s in stride(from: 0.0, to: erste.timeIntervalSince(t("23:00")), by: 5) {
            // Wird sie zwischen zwei Rasterpunkten frei, darf es ein paar Sekunden früher losgehen.
            XCTAssertEqual(Schranken.direkt(v, l, jetzt: t("23:00").addingTimeInterval(s)).start.timeIntervalSince(erste), 0, accuracy: 15, "\(s)")
        }
    }

    func testDirektOhneAusweg() throws {
        let alle = (0...30).map { zug(String(format: "23:%02d", $0)) }
        let n = Schranken.direkt(verbindung(rad("23:00", "23:10")), lage(alle), jetzt: t("23:00"))
        XCTAssertEqual(n.start, t("23:00"))
        XCTAssertGreaterThan(try XCTUnwrap(n.schranken?.warten), 600)
        XCTAssertEqual(n.schranken?.stellen.first?.offen, false)
    }

    func testOhneSchrankeAendertSichNichts() {
        let v = verbindung(rad("23:00", "23:10"))
        XCTAssertNil(Schranken.direkt(v, nil, jetzt: t("23:03")).schranken)
        XCTAssertEqual(Schranken.direkt(v, nil, jetzt: t("23:03")).ende, t("23:13"))
        let leer = Schranken.Lage(weg: weg, schranken: [], zuege: [], bis: nil)
        XCTAssertEqual(Schranken.direkt(v, leer, jetzt: t("23:03")).dauer, 600)
    }

    /// So steht der Übergang an der Daglfinger Straße in der Karte: je Gleis ein Punkt für die Straße und einer für den Gehweg.
    func testGehwegpunkteVerdeckenDieStrasseNicht() throws {
        let gehweg = Schranke(id: 1, ort: Punkt(lat: 52, lon: 13.01), bauart: .voll)
        let strasse = Schranke(id: 2, ort: Punkt(lat: 52, lon: 13.0101), bauart: .voll, name: "Daglfinger Str.", ueberwacht: true)
        let weg = [Punkt(lat: 52, lon: 13), Punkt(lat: 52, lon: 13.02)]
        for liste in [[gehweg, strasse], [strasse, gehweg]] {
            let q = Schranken.aufWeg(weg, liste)
            XCTAssertEqual(q.count, 1)
            XCTAssertEqual(q.first?.schranke.name, "Daglfinger Str.")
            XCTAssertEqual(q.first?.schranke.vorlauf, 180)
        }
    }

    func testAltesAnschlussgleisZaehltNicht() {
        XCTAssertTrue(lage([zug("23:05")], schranke(.unbekannt, Punkt(lat: 52, lon: 13.02))).punkte.isEmpty)
        XCTAssertEqual(lage([zug("23:05")], schranke(.unbekannt)).punkte.count, 1)
        XCTAssertEqual(lage(nil, schranke(.unbekannt)).punkte.count, 1)
    }

    func testOhneZugzeitenWirdWartenEingeplant() {
        let n = Schranken.direkt(verbindung(rad("23:00", "23:10")), lage(nil), jetzt: t("23:00"))
        XCTAssertEqual(n.dauer, 780)
        XCTAssertEqual(n.schranken?.geschaetzt, false)
        let b = Schranken.zurBahn(verbindung(rad("23:10", "23:20"), fahrt("S7", "23:20", "23:30")), lage(nil), puffer: 2)
        XCTAssertEqual(b.losgehen(puffer: 2), t("23:05"))
    }

    /// Normal ginge es um 23:08 los, mit der Minute Reserve um 23:07, dann wäre man um 23:12 an der Schranke.
    /// Die eigene Bahn um 23:13 schließt sie aber schon ab 23:11:30.
    func testZurBahnGehtFrueherLos() throws {
        let v = verbindung(rad("23:10", "23:20"), fahrt("S7", "23:20", "23:30"))
        let n = Schranken.zurBahn(v, lage([zug("23:13")]), puffer: 2)
        XCTAssertEqual(n.losgehen(puffer: 2).timeIntervalSince(t("23:05")), 25, accuracy: 16)
        XCTAssertEqual(n.spaetestens, t("23:10"))
        XCTAssertTrue(try XCTUnwrap(n.schranken?.stellen.first).offen)
        // Freie Strecke: nur die Minute Reserve.
        XCTAssertEqual(Schranken.zurBahn(v, lage([zug("23:50")]), puffer: 2).losgehen(puffer: 2), t("23:07"))
        // Zweimal planen darf nicht doppelt abziehen.
        XCTAssertEqual(Schranken.zurBahn(n, lage([zug("23:13")]), puffer: 2), n)
        XCTAssertEqual(Schranken.zurBahn(n, nil, puffer: 2).losgehen(puffer: 2), t("23:08"))
    }

    func testMeldungVersprichtNichts() {
        let n = Schranken.zurBahn(verbindung(rad("23:10", "23:20"), fahrt("S7", "23:20", "23:30")), lage([zug("23:13")]), puffer: 2)
        XCTAssertTrue(Fahrt.meldungen(n, puffer: 2, jetzt: t("23:00"), zone: berlin)[0].text.hasSuffix("voraussichtlich offen."))
    }
}
