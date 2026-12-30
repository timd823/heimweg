import MapKit
import SwiftUI

/// Oben die Karte, unten das Blatt, wie in Apple Karten.
struct HauptView: View {
    @Environment(Modell.self) private var modell
    @State private var hoehe: PresentationDetent = Demo.gross ? .large : HauptView.halb

    /// Die Karte folgt dem Standort statt den ganzen Weg zu zeigen.
    @State private var folgen = false
    @Namespace private var raum

    static let halb = PresentationDetent.fraction(0.56)
    static let klein = PresentationDetent.height(112)

    var body: some View {
        GeometryReader { g in
            KarteView(verbindung: gezeigt, folgen: $folgen)
                .safeAreaPadding(.top, modell.heimweg == nil ? 62 : 0)
                .safeAreaPadding(.bottom, g.size.height * (hoehe == HauptView.klein ? 0.12 : 0.56))
        }
        .ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .top) { bedienung }
        .sheet(isPresented: .constant(true)) {
            BlattView()
                .environment(modell)
                .presentationDetents([HauptView.klein, HauptView.halb, .large], selection: $hoehe)
                .presentationDragIndicator(.visible)
                .presentationBackgroundInteraction(.enabled(upThrough: HauptView.halb))
                .blattgrund()
                .interactiveDismissDisabled()
        }
    }

    private var bedienung: some View {
        VStack(alignment: .trailing, spacing: 10) {
            if modell.heimweg == nil { Modusleiste().frame(maxWidth: .infinity) }
            Button { folgen.toggle() } label: {
                Image(systemName: folgen ? "location.fill" : "location").font(.body.weight(.semibold)).foregroundStyle(.blue)
                    .frame(width: 48, height: 48).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .schwebend(id: "ort", in: raum)
            .accessibilityLabel(folgen ? "Ganzen Weg zeigen" : "Meinen Standort zeigen")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var gezeigt: Verbindung? {
        if let h = modell.heimweg { return h.verbindung }
        switch modell.rat(.now) {
        case .fahrt(let v), .direkt(let v): return v
        default: return nil
        }
    }
}

struct KarteView: View {
    @Environment(Modell.self) private var modell
    let verbindung: Verbindung?
    @Binding var folgen: Bool
    @State private var ausschnitt: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $ausschnitt) {
            UserAnnotation()
            if let v = verbindung {
                ForEach(Array(v.abschnitte.enumerated()), id: \.offset) { _, a in
                    let linie = punkte(a)
                    if a.istFahrt {
                        MapPolyline(coordinates: linie).stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                        MapPolyline(coordinates: linie).stroke(a.linie?.flaeche ?? .blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    } else if a.art != .fuss {
                        MapPolyline(coordinates: linie).stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                        MapPolyline(coordinates: linie).stroke(.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    } else {
                        MapPolyline(coordinates: linie).stroke(.blue, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: [0.5, 9]))
                    }
                }
                ForEach(Array(v.fahrten.enumerated()), id: \.offset) { _, f in
                    Annotation(f.von.name, coordinate: f.von.ort.koordinate) { Haltepunkt(farbe: f.linie?.flaeche ?? .blue) }
                    Annotation(f.nach.name, coordinate: f.nach.ort.koordinate) { Haltepunkt(farbe: f.linie?.flaeche ?? .blue) }
                }
            }
            ForEach(Array((verbindung?.schranken?.stellen ?? []).enumerated()), id: \.offset) { _, s in
                Annotation(s.name ?? "Bahnübergang", coordinate: s.ort.koordinate) { Andreaskreuz(groesse: 22).shadow(radius: 2) }
            }
            if let z = modell.ziel {
                Marker(z.name, systemImage: modell.nachHause ? "house.fill" : z.symbol, coordinate: z.ort.koordinate).tint(modell.nachHause ? .green : .blue)
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .including([.publicTransport])))
        .mapControls { MapCompass() }
        .onAppear { if verbindung == nil { zeigen() } }
        .onChange(of: verbindung?.id) { zeigen() }
        .onChange(of: modell.ziel) { zeigen() }
        .onChange(of: folgen) { _, an in withAnimation(.smooth) { ausschnitt = an ? .userLocation(fallback: .automatic) : .automatic } }
    }

    private func zeigen() {
        folgen = false
        // Ohne Weg gibt es nur einen Punkt, da würde die Karte ganz nah heranfahren.
        let ort = verbindung == nil ? (modell.standort.ort ?? modell.ziel?.ort) : nil
        withAnimation(.smooth) {
            ausschnitt = ort.map { .region(MKCoordinateRegion(center: $0.koordinate, latitudinalMeters: 2500, longitudinalMeters: 2500)) } ?? .automatic
        }
    }

    private func punkte(_ a: Abschnitt) -> [CLLocationCoordinate2D] {
        a.weg.count > 1 ? a.weg.map(\.koordinate) : ([a.von] + a.zwischenhalte + [a.nach]).map(\.ort.koordinate)
    }
}

private struct Haltepunkt: View {
    let farbe: Color
    var body: some View {
        Circle().fill(.white).stroke(farbe, lineWidth: 3.5).frame(width: 13, height: 13)
    }
}

extension Punkt {
    var koordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}
