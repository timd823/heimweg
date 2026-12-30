import SwiftUI

/// Liquid Glass ab iOS 26, davor die Knöpfe und Materialien von iOS 17.
extension View {
    @ViewBuilder func hauptknopf() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder func nebenknopf() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }

    /// Unter iOS 26 ist ein halb offenes Blatt von sich aus aus Glas, das darf man nicht überdecken.
    @ViewBuilder func blattgrund() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            presentationBackground(.regularMaterial)
        }
    }

    /// Lässt das Glas des Blatts durch die Navigation scheinen.
    @ViewBuilder func durchsichtig() -> some View {
        if #available(iOS 18.0, *) {
            containerBackground(.clear, for: .navigation)
        } else {
            self
        }
    }

    func karte() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kartengrund()
    }

    /// Eine feste Farbe statt `.fill`: Das wird auf dem Glas lebhaft gemischt und wirkt dann schmutzig grau.
    func kartengrund() -> some View {
        background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// Ein breiter Knopf mit Symbol, wie ihn Apple unten auf Karten setzt.
struct BreiterKnopf: View {
    let titel: String
    let symbol: String
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Label(titel, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}
