import SwiftUI

struct BlattView: View {
    @Environment(Modell.self) private var modell
    @State private var einstellungen = Demo.szene == "einstellungen"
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
                            RatView(jetzt: zeit.date)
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
    }

    private var kopf: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(modell.heimweg == nil ? "Nach Hause" : "Unterwegs").font(.title2.bold())
                Text(modell.zuhause?.adresse ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if modell.laedt { ProgressView().transition(.opacity) }
            Button { einstellungen = true } label: {
                Image(systemName: "gearshape.fill").font(.body.weight(.medium)).frame(width: 28, height: 28)
            }
            .nebenknopf()
            .buttonBorderShape(.circle)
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

    var body: some View {
        VStack(spacing: 14) { inhalt }
    }

    @ViewBuilder private var inhalt: some View {
        if modell.standort.ort == nil {
            ortFehlt
        } else if let rat = modell.rat(jetzt) {
            switch rat {
            case .zuHause:
                ContentUnavailableView("Du bist zu Hause", systemImage: "house.fill", description: Text("Sobald du unterwegs bist, steht hier dein Weg zurück."))
            case .zuFuss(let v):
                ZuFussKarte(verbindung: v, jetzt: jetzt)
                BreiterKnopf(titel: "Heimweg starten", symbol: "figure.walk") { modell.losgehen(v) }.hauptknopf()
                kacheln
                weitere(ohne: v)
            case .fahrt(let v):
                NavigationLink(value: v) { FahrtKarte(verbindung: v, puffer: modell.puffer, jetzt: jetzt) }.buttonStyle(.plain)
                BreiterKnopf(titel: "Heimweg starten", symbol: "location.fill") { modell.losgehen(v) }.hauptknopf()
                kacheln
                weitere(ohne: v)
            case .nichts:
                ContentUnavailableView("Gerade fährt nichts", systemImage: "moon.zzz.fill", description: Text("Für die nächste Zeit gibt es keine Verbindung nach Hause."))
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
                Text("Ohne Standort weiß die App nicht, wo dein Heimweg anfängt.")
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

    private var kacheln: some View {
        HStack(alignment: .top, spacing: 12) {
            LetzteKachel(jetzt: jetzt)
            if let regen = modell.regenHier, let aussicht = regen.aussicht(jetzt) {
                RegenKachel(aussicht: aussicht, schirm: schirm)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var schirm: Bool {
        switch modell.rat(jetzt) {
        case .fahrt(let v), .zuFuss(let v): return Regen.schirm(v, hier: modell.regenHier, daheim: modell.regenDaheim)
        default: return false
        }
    }

    @ViewBuilder private func weitere(ohne gezeigt: Verbindung) -> some View {
        let liste = Auswahl.erreichbar(modell.antwort?.verbindungen ?? [], jetzt: jetzt).filter { $0.id != gezeigt.id }.prefix(6)
        if !liste.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Weitere Verbindungen").font(.headline).padding(.leading, 4).padding(.top, 6)
                VStack(spacing: 0) {
                    ForEach(liste) { v in
                        NavigationLink(value: v) { Zeile(verbindung: v, puffer: modell.puffer, jetzt: jetzt) }.buttonStyle(.plain)
                        if v.id != liste.last?.id { Divider().padding(.leading, 16) }
                    }
                }
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        }
    }
}

// MARK: Karten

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
                    Text(eile == .jetzt ? "Es wird Zeit" : "Losgehen in").font(.headline).foregroundStyle(.secondary)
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
                Angabe(titel: "Zu Hause", wert: Zeit.uhr(verbindung.ende), unten: Zeit.dauer(verbindung.ende.timeIntervalSince(los)) + " unterwegs", rechts: true)
            }
        }
        .karte()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct ZuFussKarte: View {
    let verbindung: Verbindung
    let jetzt: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: -2) {
                Text("Am schnellsten zu Fuß").font(.headline).foregroundStyle(.secondary)
                Text(Zeit.dauer(verbindung.dauer)).font(.system(size: 54, weight: .bold, design: .rounded))
            }
            Label("Zu Hause um \(Zeit.uhr(jetzt.addingTimeInterval(verbindung.dauer)))", systemImage: "house.fill").foregroundStyle(.secondary)
        }
        .karte()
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
                        Image(systemName: "figure.walk")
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
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(Zeit.uhr(verbindung.ersteFahrt?.start ?? verbindung.start)) – \(Zeit.uhr(verbindung.ende))").font(.headline).monospacedDigit()
                Wegleiste(verbindung: verbindung)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Text("los in \(Zeit.dauer(Double(Auswahl.minuten(bis: verbindung.losgehen(puffer: puffer), jetzt: jetzt) * 60)))").font(.subheadline).foregroundStyle(.secondary)
                if let f = verbindung.ersteFahrt, f.echtzeit, f.verspaetung > 0 {
                    Text("+\(f.verspaetung) Min").font(.caption.weight(.semibold)).foregroundStyle(.red)
                }
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(16)
        .contentShape(.rect)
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
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct LetzteKachel: View {
    @Environment(Modell.self) private var modell
    let jetzt: Date

    var body: some View {
        if let v = modell.letzte, let f = v.ersteFahrt, v.losgehen() >= jetzt {
            let los = v.losgehen(puffer: modell.puffer)
            NavigationLink(value: v) {
                Kachel(titel: "Letzte bis 4 Uhr", symbol: "moon.stars.fill", wert: Zeit.uhr(f.start), farbe: los.timeIntervalSince(jetzt) < 1800 ? .orange : .primary) {
                    Text("\(f.linie?.name ?? "Bahn") ab \(f.von.name), losgehen um \(Zeit.uhr(los))")
                }
            }
            .buttonStyle(.plain)
        } else if modell.letzteBekannt {
            Kachel(titel: "Letzte bis 4 Uhr", symbol: "moon.stars.fill", wert: "Keine mehr", farbe: .red) { Text("Heute Nacht kommst du nicht mehr mit Bus oder Bahn heim.") }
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
