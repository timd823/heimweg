import CoreLocation
import MapKit
import Observation
import SwiftUI

/// Vorschläge beim Tippen, direkt von Apple Karten.
@MainActor @Observable
final class Adresssuche: NSObject, MKLocalSearchCompleterDelegate {
    var text = "" { didSet { if text.isEmpty { treffer = [] } else { helfer.queryFragment = text } } }
    private(set) var treffer: [MKLocalSearchCompletion] = []
    @ObservationIgnored private let helfer = MKLocalSearchCompleter()

    override init() {
        super.init()
        helfer.delegate = self
        helfer.resultTypes = [.address, .pointOfInterest]
    }

    /// Vorschläge aus der Nähe zuerst.
    func umgebung(_ p: Punkt?) {
        if let p { helfer.region = MKCoordinateRegion(center: p.koordinate, latitudinalMeters: 60_000, longitudinalMeters: 60_000) }
    }

    func aufloesen(_ t: MKLocalSearchCompletion) async -> Ziel? {
        guard let fund = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: t)).start().mapItems.first else { return nil }
        let ort = fund.placemark.coordinate
        return Ziel(name: t.title, adresse: t.subtitle.isEmpty ? t.title : t.subtitle, ort: Punkt(lat: ort.latitude, lon: ort.longitude),
                    bahnhof: fund.pointOfInterestCategory == .publicTransport ? true : nil)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { treffer = completer.results }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { treffer = [] }
    }
}

/// Sucht das Zuhause oder ein Ziel für unterwegs.
struct SucheView: View {
    enum Zweck { case zuhause, ziel }
    var zweck = Zweck.zuhause
    @Environment(Modell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var suche = Adresssuche()
    @State private var fehler = false
    @State private var wartetAufOrt = false

    var body: some View {
        NavigationStack {
            List {
                if zweck == .ziel {
                    if suche.text.isEmpty { vorschlaege }
                } else {
                    Section {
                        Button { hier() } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text("Aktueller Standort").foregroundStyle(Color.primary)
                                    Text("Wenn du gerade zu Hause bist").font(.subheadline).foregroundStyle(Color.secondary)
                                }
                            } icon: {
                                if wartetAufOrt { ProgressView() } else { Image(systemName: "location.fill") }
                            }
                        }
                    }
                }
                Section {
                    ForEach(suche.treffer, id: \.self) { t in
                        Button { Task { await nehmen(t) } } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text(t.title).foregroundStyle(Color.primary)
                                    if !t.subtitle.isEmpty { Text(t.subtitle).font(.subheadline).foregroundStyle(Color.secondary) }
                                }
                            } icon: {
                                Image(systemName: "mappin.circle.fill")
                            }
                        }
                    }
                }
            }
            .navigationTitle(zweck == .ziel ? "Ziel" : "Dein Zuhause")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $suche.text, placement: .navigationBarDrawer(displayMode: .always), prompt: zweck == .ziel ? "Bahnhof, Adresse oder Ort" : "Straße und Hausnummer")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
            .task { if zweck == .ziel { await modell.bahnhoefeHolen() } }
            .alert("Adresse nicht gefunden", isPresented: $fehler) {} message: { Text("Prüfe deine Internetverbindung und versuch es noch einmal.") }
            .onAppear {
                suche.umgebung(modell.standort.ort)
                if Demo.szene == "suche" { suche.text = "Boxhagener Str" }
            }
            .onChange(of: modell.standort.ort) { if wartetAufOrt { hier() } }
            .onChange(of: modell.standort.abgelehnt) { _, nein in if nein { wartetAufOrt = false } }
        }
    }

    private func nehmen(_ t: MKLocalSearchCompletion) async {
        guard var z = await suche.aufloesen(t) else { return fehler = true }
        if zweck == .ziel { return waehlen(z) }
        z.adresse = z.adresse == z.name ? z.name : "\(z.name), \(z.adresse)"
        (z.name, z.bahnhof) = ("Zuhause", nil)
        modell.wohnen(z)
        schliessen()
    }

    private func waehlen(_ z: Ziel?) {
        modell.fahren(nach: z)
        schliessen()
    }

    @ViewBuilder private var vorschlaege: some View {
        if let z = modell.zuhause, !modell.daheim {
            Section { Button { waehlen(nil) } label: { zeile(z, symbol: "house.fill") } }
        }
        if !modell.zuletzt.isEmpty {
            Section("Zuletzt") { ForEach(modell.zuletzt, id: \.self) { z in Button { waehlen(z) } label: { zeile(z, symbol: "clock.arrow.circlepath") } } }
        }
        if !modell.bahnhoefe.isEmpty {
            Section("Bahnhöfe in der Nähe") { ForEach(modell.bahnhoefe, id: \.self) { z in Button { waehlen(z) } label: { zeile(z, symbol: nil) } } }
        }
    }

    private func zeile(_ z: Ziel, symbol: String?) -> some View { ZielZeile(ziel: z, symbol: symbol, hier: modell.standort.ort) }

    private func hier() {
        guard let p = modell.standort.ort else {
            wartetAufOrt = !modell.standort.abgelehnt
            modell.standort.fragen()
            modell.standort.an()
            return
        }
        wartetAufOrt = false
        Task {
            let ort = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: p.lat, longitude: p.lon)).first
            let strasse = [ort?.thoroughfare, ort?.subThoroughfare].compactMap { $0 }.joined(separator: " ")
            let teile = [strasse, ort?.locality ?? ""].filter { !$0.isEmpty }
            modell.wohnen(Ziel(name: "Zuhause", adresse: teile.isEmpty ? "Gespeicherter Standort" : teile.joined(separator: ", "), ort: p))
            schliessen()
        }
    }
}
