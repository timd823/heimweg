import MapKit
import SwiftUI

/// Oben die Karte, unten das Blatt, wie in Apple Karten.
struct HauptView: View {
    @Environment(Modell.self) private var modell
    @State private var hoehe: PresentationDetent = Demo.gross ? .large : HauptView.halb

    static let halb = PresentationDetent.fraction(0.56)
    static let klein = PresentationDetent.height(112)

    var body: some View {
        GeometryReader { g in
            KarteView(verbindung: gezeigt)
                .safeAreaPadding(.bottom, g.size.height * (hoehe == HauptView.klein ? 0.12 : 0.56))
        }
        .ignoresSafeArea(edges: .bottom)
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

    private var gezeigt: Verbindung? {
        if let h = modell.heimweg { return h.verbindung }
        switch modell.rat(.now) {
        case .fahrt(let v), .zuFuss(let v): return v
        default: return nil
        }
    }
}

struct KarteView: View {
    @Environment(Modell.self) private var modell
    let verbindung: Verbindung?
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
                    } else {
                        MapPolyline(coordinates: linie).stroke(.blue, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: [0.5, 9]))
                    }
                }
                ForEach(Array(v.fahrten.enumerated()), id: \.offset) { _, f in
                    Annotation(f.von.name, coordinate: f.von.ort.koordinate) { Haltepunkt(farbe: f.linie?.flaeche ?? .blue) }
                    Annotation(f.nach.name, coordinate: f.nach.ort.koordinate) { Haltepunkt(farbe: f.linie?.flaeche ?? .blue) }
                }
            }
            if let z = modell.zuhause {
                Marker(z.name, systemImage: "house.fill", coordinate: z.ort.koordinate).tint(.green)
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .including([.publicTransport])))
        .mapControls { MapCompass() }
        .onChange(of: verbindung?.id) { withAnimation(.smooth) { ausschnitt = .automatic } }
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
