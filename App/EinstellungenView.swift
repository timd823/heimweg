import SwiftUI

struct EinstellungenView: View {
    @Environment(Modell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var suche = false

    var body: some View {
        @Bindable var modell = modell
        NavigationStack {
            Form {
                Section("Zuhause") {
                    Button { suche = true } label: {
                        HStack {
                            Label { Text(modell.zuhause?.adresse ?? "Festlegen").foregroundStyle(Color.primary) } icon: { Image(systemName: "house.fill").foregroundStyle(.green) }
                            Spacer()
                            Text("Ändern")
                        }
                    }
                    .disabled(modell.heimweg != nil)
                }
                Section {
                    Stepper(value: $modell.puffer, in: 0...15) {
                        Label { Text(modell.puffer == 0 ? "Keine Reserve" : "\(modell.puffer) Min Reserve") } icon: { Image(systemName: "hourglass").foregroundStyle(.orange) }
                    }
                } footer: {
                    Text("So viel früher sagt dir die App, dass du losmusst.")
                }
                Section {
                    Stepper(value: $modell.tempo.rad, in: 10...45) {
                        Label { Text("Fahrrad: \(modell.tempo.rad) km/h") } icon: { Image(systemName: "bicycle").foregroundStyle(.blue) }
                    }
                    Stepper(value: $modell.tempo.scooter, in: 6...25) {
                        Label { Text("E-Scooter: \(modell.tempo.scooter) km/h") } icon: { Image(systemName: "scooter").foregroundStyle(.blue) }
                    }
                } header: {
                    Text("Tempo")
                } footer: {
                    Text("Dein Schnitt für die ganze Strecke, mit Ampeln und Kurven. Kommst du immer später an als angezeigt, stell ihn niedriger.")
                }
                .disabled(modell.heimweg != nil)
                Section {
                    Toggle(isOn: $modell.tempo.mitnehmen) {
                        Label { Text("E-Scooter im Zug mitnehmen") } icon: { Image(systemName: "train.side.front.car").foregroundStyle(.blue) }
                    }
                } footer: {
                    Text(modell.tempo.mitnehmen
                        ? "Mit dem Scooter zum Bahnhof, zusammengeklappt in den Zug und danach weiterfahren. Gesucht werden nur Züge und S-Bahnen, denn in U-Bahn, Tram und Bus ist er in vielen Städten verboten. Auch bei manchen S-Bahnen gelten eigene Regeln."
                        : "Der Scooter bleibt am Bahnhof stehen, danach geht es zu Fuß weiter.")
                }
                .disabled(modell.heimweg != nil)
                Section {
                    Toggle(isOn: $modell.melden) {
                        Label { Text("Mitteilungen") } icon: { Image(systemName: "bell.badge.fill").foregroundStyle(.red) }
                    }
                } footer: {
                    Text("Unterwegs meldet sich die App zum Losgehen, kurz vor dem Aussteigen und wenn ein Anschluss platzt.")
                }
                Section {
                    Link("Fahrplan: Transitous und seine Quellen", destination: URL(string: "https://transitous.org/sources/")!)
                    Link("Wege und Bahnübergänge: © OpenStreetMap-Mitwirkende", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                    Link("Regen: Deutscher Wetterdienst über Bright Sky", destination: URL(string: "https://brightsky.dev/")!)
                } header: {
                    Text("Daten")
                } footer: {
                    Text("Dein Standort geht nur an diese Dienste, und nur solange du die App benutzt. Deine Adresse bleibt auf dem iPhone, für die Suche wird ihre Position verschickt. Für Bahnübergänge fragt die App nur einen groben Kartenausschnitt ab.")
                }
                Section("App") {
                    LabeledContent("Version", value: Netz.version)
                    if let code = Netz.quellcode {
                        Link("Was ist neu", destination: code.appending(path: "releases"))
                        Link("Quellcode dieser App", destination: code)
                    }
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } } }
            .sheet(isPresented: $suche) { SucheView().environment(modell) }
        }
    }
}
