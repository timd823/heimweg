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

    func aufloesen(_ t: MKLocalSearchCompletion) async -> Zuhause? {
        guard let ort = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: t)).start().mapItems.first?.placemark.coordinate else { return nil }
        return Zuhause(name: "Zuhause", adresse: t.subtitle.isEmpty ? t.title : "\(t.title), \(t.subtitle)", ort: Punkt(lat: ort.latitude, lon: ort.longitude))
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { treffer = completer.results }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { treffer = [] }
    }
}

struct SucheView: View {
    @Environment(Modell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var suche = Adresssuche()
    @State private var fehler = false
    @State private var wartetAufOrt = false

    var body: some View {
        NavigationStack {
            List {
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
            .navigationTitle("Dein Zuhause")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $suche.text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Straße und Hausnummer")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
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
        guard let z = await suche.aufloesen(t) else { return fehler = true }
        modell.wohnen(z)
        schliessen()
    }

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
            modell.wohnen(Zuhause(name: "Zuhause", adresse: teile.isEmpty ? "Gespeicherter Standort" : teile.joined(separator: ", "), ort: p))
            schliessen()
        }
    }
}
