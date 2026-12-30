import SwiftUI

struct BlattView: View {
    @Environment(Modell.self) private var modell
    @State private var einstellungen = Demo.szene == "einstellungen"
    @State private var zielwahl = Demo.szene == "ziel"
    @State private var pfad: [Verbindung] = Demo.pfad

    var body: some View {
        NavigationStack(path: $pfad) {
            ScrollView {
                VStack(spacing: 14) {
                    kopf
                    if modell.heimweg != nil {
                        UnterwegsView()
                    } else {
                        // Die Minuten sollen von selbst weiterlaufen.
                        TimelineView(.periodic(from: .now, by: 5)) { zeit in
                            RatView(jetzt: zeit.date) { zielwahl = true }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .refreshable { await modell.aktualisieren(sofort: true) }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Verbindung.self) { VerbindungView(verbindung: $0) { pfad = [] } }
            .durchsichtig()
        }
        .sheet(isPresented: $einstellungen) { EinstellungenView().environment(modell) }
        .sheet(isPresented: $zielwahl) { SucheView(zweck: .ziel).environment(modell) }
    }

    private var titel: String {
        if let z = modell.anderes { return "Nach \(z.name)" }
        if modell.heimweg != nil { return "Unterwegs" }
        return modell.daheim ? "Zu Hause" : "Nach Hause"
    }

    private var kopf: some View {
        HStack(spacing: 12) {
            Button { zielwahl = true } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(titel).font(.title2.bold()).lineLimit(1)
                        if modell.heimweg == nil { Image(systemName: "chevron.down.circle.fill").font(.body).foregroundStyle(.tertiary) }
                    }
                    Text(modell.ziel?.adresse ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Nicht "disabled", das würde die Überschrift ausgrauen.
            .allowsHitTesting(modell.heimweg == nil)
            .accessibilityHint(modell.heimweg == nil ? "Ziel ändern" : "")
            Spacer(minLength: 0)
            if modell.laedt { ProgressView().transition(.opacity) }
            Button { einstellungen = true } label: {
                Image(systemName: "gearshape.fill").rund()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
        }
        .padding(.top, 22)
        .animation(.smooth, value: modell.laedt)
    }
}

private struct RatView: View {
    @Environment(Modell.self) private var modell
    @Environment(\.openURL) private var oeffnen
    let jetzt: Date
    let zielwahl: () -> Void

    var body: some View {
        VStack(spacing: 14) { inhalt }
    }

    @ViewBuilder private var inhalt: some View {
        if modell.standort.ort == nil {
            ortFehlt
        } else if let rat = modell.rat(jetzt) {
            switch rat {
            case .da:
                if modell.nachHause {
                    DaheimView(suchen: zielwahl)
                } else {
                    ContentUnavailableView("Du bist da", systemImage: "checkmark.circle.fill", description: Text(modell.ziel?.name ?? ""))
                    if !modell.daheim { BreiterKnopf(titel: "Nach Hause", symbol: "house.fill") { modell.fahren(nach: nil) }.hauptknopf() }
                }
            case .direkt(let v):
                NavigationLink(value: v) { DirektKarte(verbindung: v, modus: modell.modus, jetzt: jetzt) }.buttonStyle(.plain)
                starten(v)
                schranken(v)
                kacheln
                weitere(ohne: v)
            case .fahrt(let v):
                NavigationLink(value: v) { FahrtKarte(verbindung: v, puffer: modell.puffer, jetzt: jetzt) }.buttonStyle(.plain)
                starten(v)
                schranken(v)
                kacheln
                weitere(ohne: v)
            case .nichts:
                ContentUnavailableView("Gerade fährt nichts", systemImage: "moon.zzz.fill", description: Text(modell.modus == .fuss ? "Zu Fuß ist es zu weit." : "Für die nächste Zeit gibt es keine Verbindung."))
                kacheln
            }
            if modell.ohneNetz {
                Label("Kein Netz. Die Zeiten sind nicht mehr aktuell.", systemImage: "wifi.slash").font(.footnote).foregroundStyle(.secondary)
            }
        } else if modell.ohneNetz {
            ContentUnavailableView {
                Label("Keine Verbindung", systemImage: "wifi.slash")
            } description: {
                Text("Der Fahrplan ist gerade nicht erreichbar.")
            } actions: {
                Button("Nochmal versuchen") { Task { await modell.aktualisieren(sofort: true) } }.nebenknopf()
            }
        } else {
            ProgressView("Suche deinen Weg …").controlSize(.large).padding(.vertical, 60)
        }
    }

    @ViewBuilder private var ortFehlt: some View {
        let standort = modell.standort
        if standort.abgelehnt {
            ContentUnavailableView {
                Label("Standort ist aus", systemImage: "location.slash.fill")
            } description: {
                Text("Ohne Standort weiß die App nicht, wo dein Weg anfängt.")
            } actions: {
                Button("Einstellungen öffnen") { oeffnen(URL(string: UIApplication.openSettingsURLString)!) }.nebenknopf()
            }
        } else if standort.erlaubt {
            ProgressView("Suche deinen Standort …").controlSize(.large).padding(.vertical, 60)
        } else {
            ContentUnavailableView {
                Label("Wo bist du?", systemImage: "location.fill")
            } description: {
                Text("Mit deinem Standort findet die App den Weg nach Hause. Er geht nur an den Fahrplandienst und das Regenradar.")
            } actions: {
                Button("Standort erlauben") { standort.fragen() }.hauptknopf()
            }
        }
    }

    private func starten(_ v: Verbindung) -> some View {
        BreiterKnopf(titel: modell.nachHause ? "Heimweg starten" : "Route starten", symbol: "location.fill") { modell.losgehen(v) }.hauptknopf()
    }

    @ViewBuilder private func schranken(_ v: Verbindung) -> some View {
        if v.mitScooter { MitnahmeHinweis() }
        if let s = v.schranken {
            SchrankenKarte(plan: s)
        } else if modell.schrankenUnklar {
            Label("Ob Bahnübergänge auf dem Weg liegen, ließ sich gerade nicht prüfen.", systemImage: "questionmark.circle")
                .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var kacheln: some View {
        HStack(alignment: .top, spacing: 12) {
            // Wer selbst bis nach Hause fahren kann, strandet nicht.
            if modell.modus == .bahn || modell.letzte != nil && modell.modus != .fuss { LetzteKachel(jetzt: jetzt) }
            if let regen = modell.regenHier, let aussicht = regen.aussicht(jetzt) {
                RegenKachel(aussicht: aussicht, schirm: schirm)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var schirm: Bool {
        switch modell.rat(jetzt) {
        case .fahrt(let v), .direkt(let v): return Regen.schirm(v, hier: modell.regenHier, daheim: modell.regenDaheim)
        default: return false
        }
    }

    @ViewBuilder private func weitere(ohne gezeigt: Verbindung) -> some View {
        // Den ganzen Weg selbst zu fahren steht bei Rad und Scooter immer mit zur Wahl.
        let selbst = modell.modus.faehrt ? [modell.direkt(jetzt)].compactMap { $0 } : []
        let bahnen = modell.modus == .fuss ? [] : Auswahl.erreichbar(modell.antwort?.verbindungen ?? [], jetzt: jetzt)
        let liste = (selbst + bahnen).filter { $0.id != gezeigt.id }.prefix(6)
        if !liste.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Weitere Verbindungen").font(.headline).padding(.leading, 4).padding(.top, 6)
                VStack(spacing: 0) {
                    ForEach(liste) { v in
                        NavigationLink(value: v) { Zeile(verbindung: v, puffer: modell.puffer, jetzt: jetzt) }.buttonStyle(.plain)
                        if v.id != liste.last?.id { Divider().padding(.leading, 16) }
                    }
                }
                .kartengrund()
            }
        }
    }
}

// MARK: Karten

struct MitnahmeHinweis: View {
    var body: some View {
        Label("Scooter im Zug zusammenklappen. Ob er mitdarf, regelt der Betreiber.", systemImage: "scooter")
            .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FahrtKarte: View {
    let verbindung: Verbindung
    let puffer: Int
    let jetzt: Date

    var body: some View {
        let los = verbindung.losgehen(puffer: puffer)
        let eile = Auswahl.eile(bis: los, jetzt: jetzt)
        let minuten = Auswahl.minuten(bis: los, jetzt: jetzt)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(eile == .jetzt ? "Es wird Zeit" : verbindung.abschnitte.first.map { $0.art == .rad || $0.art == .scooter } ?? false ? "Losfahren in" : "Losgehen in").font(.headline).foregroundStyle(.secondary)
                    Text(eile == .jetzt ? "Jetzt los" : Zeit.dauer(Double(minuten * 60)))
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .foregroundStyle(eile == .ruhig ? Color.primary : eile == .bald ? .orange : .red)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.smooth, value: minuten)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                Spacer(minLength: 0)
                if let f = verbindung.ersteFahrt { Puenktlichkeit(fahrt: f) }
            }
            Wegleiste(verbindung: verbindung)
            HStack(alignment: .top) {
                if let f = verbindung.ersteFahrt {
                    Angabe(titel: "Abfahrt", wert: Zeit.uhr(f.start), unten: f.von.name + (f.von.gleis.map { " · \($0)" } ?? ""))
                }
                Spacer(minLength: 12)
                Angabe(titel: "Ankunft", wert: Zeit.uhr(verbindung.ende), unten: Zeit.dauer(verbindung.ende.timeIntervalSince(los)) + " unterwegs", rechts: true)
            }
        }
        .karte()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Der ganze Weg zu Fuß, mit dem Rad oder dem Scooter.
private struct DirektKarte: View {
    let verbindung: Verbindung
    let modus: Modus
    let jetzt: Date

    var body: some View {
        // Nur wenn eine Schranke zu ist, lohnt es sich zu warten.
        let minuten = Int((verbindung.start.timeIntervalSince(jetzt) / 60).rounded(.up)), warten = verbindung.start.timeIntervalSince(jetzt) > 20
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(warten ? (modus.faehrt ? "Losfahren in" : "Losgehen in") : modus == .bahn ? "Am schnellsten zu Fuß" : modus.faehrt ? "Mit dem \(modus.name)" : modus.name)
                        .font(.headline).foregroundStyle(.secondary)
                    Text(Zeit.dauer(warten ? Double(minuten * 60) : verbindung.dauer))
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .foregroundStyle(warten ? Color.orange : .primary)
                        .contentTransition(.numericText(countsDown: true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                Spacer(minLength: 0)
                Image(systemName: modus.weg.symbol).font(.title2.weight(.semibold)).foregroundStyle(.blue)
                    .frame(width: 48, height: 48).background(.blue.opacity(0.14), in: .circle)
            }
            HStack(alignment: .top) {
                Angabe(titel: warten ? "Los um" : "Los", wert: warten ? Zeit.uhr(verbindung.start) : "Jetzt", unten: verbindung.abschnitte.compactMap(\.meter).first.map { Strecke.laenge($0) } ?? "")
                Spacer(minLength: 12)
                Angabe(titel: "Ankunft", wert: Zeit.uhr(verbindung.ende), unten: Zeit.dauer(verbindung.dauer) + " unterwegs", rechts: true)
            }
        }
        .karte()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct Angabe: View {
    let titel: String, wert: String, unten: String
    var rechts = false

    var body: some View {
        VStack(alignment: rechts ? .trailing : .leading, spacing: 1) {
            Text(titel).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(wert).font(.title3.weight(.semibold)).fontDesign(.rounded).monospacedDigit()
            Text(unten).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(rechts ? .trailing : .leading)
        }
    }
}

/// Grün heißt, die Bahn meldet sich live. Grau heißt, es gibt nur den Fahrplan.
struct Puenktlichkeit: View {
    let fahrt: Abschnitt

    var body: some View {
        let spaet = fahrt.verspaetung
        let farbe: Color = !fahrt.echtzeit ? .secondary : spaet > 0 ? .red : .green
        Label(!fahrt.echtzeit ? "Fahrplan" : spaet > 0 ? "+\(spaet) Min" : "Pünktlich",
              systemImage: fahrt.echtzeit ? "dot.radiowaves.up.forward" : "calendar")
            .font(.caption.weight(.semibold))
            .foregroundStyle(farbe)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(farbe.opacity(0.15), in: .capsule)
    }
}

/// Fußweg, Bahn, Bahn, Fußweg in einer Zeile.
struct Wegleiste: View {
    let verbindung: Verbindung

    var body: some View {
        // Bei vielen Umstiegen reicht der Platz nicht, dann fallen die Minuten weg.
        ViewThatFits(in: .horizontal) {
            leiste(minuten: true)
            leiste(minuten: false)
            ScrollView(.horizontal) { leiste(minuten: false) }.scrollIndicators(.hidden)
        }
    }

    private func leiste(minuten: Bool) -> some View {
        let teile = verbindung.abschnitte.filter { $0.istFahrt || $0.dauer >= 60 }
        return HStack(spacing: 6) {
            ForEach(Array(teile.enumerated()), id: \.offset) { i, a in
                if i > 0 { Image(systemName: "chevron.compact.right").foregroundStyle(.tertiary) }
                if let linie = a.linie {
                    LinienSchild(linie: linie)
                } else {
                    HStack(spacing: 2) {
                        Image(systemName: a.art.symbol)
                        if minuten { Text("\(max(1, Int((a.dauer / 60).rounded())))").monospacedDigit() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize()
    }
}

private struct Zeile: View {
    let verbindung: Verbindung
    let puffer: Int
    let jetzt: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(Zeit.uhr(verbindung.ersteFahrt?.start ?? verbindung.start)) – \(Zeit.uhr(verbindung.ende))").font(.headline).monospacedDigit()
                if let f = verbindung.ersteFahrt, f.echtzeit, f.verspaetung > 0 {
                    Text("+\(f.verspaetung)").font(.subheadline.weight(.semibold)).foregroundStyle(.red).accessibilityLabel("\(f.verspaetung) Minuten später")
                }
                Spacer(minLength: 0)
                Text("los in \(Zeit.dauer(Double(Auswahl.minuten(bis: verbindung.losgehen(puffer: puffer), jetzt: jetzt) * 60)))").font(.subheadline).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            Wegleiste(verbindung: verbindung)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .contentShape(.rect)
    }
}

// MARK: Schranken

/// Bahnübergänge auf dem Weg. Es bleibt eine Schätzung, und das steht auch da.
struct SchrankenKarte: View {
    let plan: Schrankenplan

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(plan.stellen.prefix(4).enumerated()), id: \.offset) { _, s in
                HStack(spacing: 12) {
                    Andreaskreuz(groesse: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(s.name ?? "Bahnübergang") um \(Zeit.uhr(s.ankunft))").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(zeile(s)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Text(!plan.geschaetzt ? "Unklar" : s.offen ? "Wohl offen" : "Wohl zu").lineLimit(1).fixedSize()
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(farbe(s))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(farbe(s).opacity(0.15), in: .capsule)
                }
                .accessibilityElement(children: .combine)
            }
            if plan.stellen.count > 4 { Text("und \(plan.stellen.count - 4) weitere").font(.caption).foregroundStyle(.secondary) }
            Text(fuss).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .karte()
    }

    private func farbe(_ s: Schrankenplan.Stelle) -> Color { !plan.geschaetzt ? .secondary : s.offen ? .green : .red }

    private func zeile(_ s: Schrankenplan.Stelle) -> String {
        if !plan.geschaetzt { return "Keine Zugzeiten bekannt" }
        guard let von = s.zuVon, let bis = s.zuBis else { return "Kein Zug im Fahrplan" }
        return s.offen ? "Wieder zu ab etwa \(Zeit.uhr(von))" + (s.zug.map { " (\($0))" } ?? "") : "Zu bis etwa \(Zeit.uhr(bis))" + (s.zug.map { " (\($0))" } ?? "")
    }

    private var fuss: String {
        let anfang = !plan.geschaetzt ? "3 Min fürs Warten sind eingeplant." : plan.warten > 0 ? "\(Zeit.dauer(max(60, plan.warten))) Warten und 1 Min Reserve sind eingeplant."
            : plan.frueher > Schranken.reserve + 20 ? "Du gehst \(Zeit.dauer(plan.frueher)) früher los, damit sie offen ist." : "1 Min Reserve ist eingeplant."
        return anfang + " Geschätzt aus dem Fahrplan, Güterzüge fehlen. Rotes Licht gilt immer."
    }
}

// MARK: Zu Hause

/// Wer schon zu Hause ist, will vielleicht los.
private struct DaheimView: View {
    @Environment(Modell.self) private var modell
    let suchen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: suchen) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.body.weight(.semibold))
                    Text("Wohin willst du?")
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(Color(.tertiarySystemFill), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            if !modell.zuletzt.isEmpty { gruppe("Zuletzt", Array(modell.zuletzt.prefix(3)), symbol: "clock.arrow.circlepath") }
            if !modell.bahnhoefe.isEmpty { gruppe("Bahnhöfe in der Nähe", modell.bahnhoefe, symbol: nil) }
        }
    }

    private func gruppe(_ titel: String, _ ziele: [Ziel], symbol: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel).font(.headline).padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(ziele, id: \.self) { z in
                    Button { modell.fahren(nach: z) } label: { ZielZeile(ziel: z, symbol: symbol, hier: modell.standort.ort).padding(.horizontal, 16).padding(.vertical, 12) }.buttonStyle(.plain)
                    if z != ziele.last { Divider().padding(.leading, 60) }
                }
            }
            .kartengrund()
        }
    }
}

struct ZielZeile: View {
    let ziel: Ziel
    var symbol: String?
    let hier: Punkt?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol ?? ziel.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 32, height: 32).background(symbol == nil ? Color.blue : Color.gray, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(ziel.name).font(.body.weight(.medium)).foregroundStyle(Color.primary).lineLimit(1)
                if ziel.bahnhof != true { Text(ziel.adresse).font(.subheadline).foregroundStyle(Color.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if let hier { Text(Strecke.laenge(hier.meter(bis: ziel.ort))).font(.subheadline).foregroundStyle(Color.secondary) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Kacheln

private struct Kachel<Unten: View>: View {
    let titel: String, symbol: String, wert: String
    var farbe: Color = .primary
    @ViewBuilder var unten: Unten

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(titel, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Text(wert).font(.title2.weight(.semibold)).fontDesign(.rounded).foregroundStyle(farbe).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            unten.font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .kartengrund()
        .accessibilityElement(children: .combine)
    }
}

private struct LetzteKachel: View {
    @Environment(Modell.self) private var modell
    let jetzt: Date

    var body: some View {
        if let v = modell.letzte, let f = v.ersteFahrt, v.spaetestens >= jetzt {
            let los = v.losgehen(puffer: modell.puffer)
            NavigationLink(value: v) {
                Kachel(titel: "Letzte bis 4 Uhr", symbol: "moon.stars.fill", wert: Zeit.uhr(f.start), farbe: los.timeIntervalSince(jetzt) < 1800 ? .orange : .primary) {
                    Text("\(f.linie?.name ?? "Bahn") ab \(f.von.name), \(modell.modus.faehrt ? "losfahren" : "losgehen") um \(Zeit.uhr(los))")
                }
            }
            .buttonStyle(.plain)
        } else if modell.letzteBekannt {
            Kachel(titel: "Letzte bis 4 Uhr", symbol: "moon.stars.fill", wert: "Keine mehr", farbe: .red) { Text("Heute Nacht fährt kein Bus und keine Bahn mehr dorthin.") }
        } else {
            Kachel(titel: "Letzte bis 4 Uhr", symbol: "moon.stars.fill", wert: "–:–") { Text("Wird gesucht") }
        }
    }
}

private struct RegenKachel: View {
    let aussicht: Regen.Aussicht
    let schirm: Bool

    var body: some View {
        switch aussicht {
        case .trocken: kachel("sun.max.fill", "Trocken", "Die nächsten zwei Stunden")
        case .kommt(let z): kachel("cloud.rain.fill", "Ab \(Zeit.uhr(z))", "Regen im Anmarsch")
        case .endet(let z): kachel("cloud.rain.fill", "Bis \(Zeit.uhr(z))", "Es regnet gerade")
        case .bleibt: kachel("cloud.heavyrain.fill", "Es regnet", "Länger als zwei Stunden")
        }
    }

    private func kachel(_ symbol: String, _ wert: String, _ text: String) -> some View {
        Kachel(titel: "Regen", symbol: symbol, wert: wert, farbe: schirm ? .blue : .primary) {
            if schirm {
                Label("Schirm mitnehmen", systemImage: "umbrella.fill").foregroundStyle(.blue)
            } else {
                Text(text)
            }
        }
    }
}
