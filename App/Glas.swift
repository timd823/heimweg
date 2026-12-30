import SwiftUI

/// Liquid Glass ab iOS 26, davor die Knöpfe und Materialien von iOS 17.
extension View {
    @ViewBuilder func hauptknopf() -> some View {
        if #available(iOS 26.0, *), !Demo.ohneGlas {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder func nebenknopf() -> some View {
        if #available(iOS 26.0, *), !Demo.ohneGlas {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }

    /// Unter iOS 26 ist ein halb offenes Blatt von sich aus aus Glas, das darf man nicht überdecken.
    @ViewBuilder func blattgrund() -> some View {
        if #available(iOS 26.0, *), !Demo.ohneGlas {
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

extension View {
    /// Schwebt über der Karte: Glas ab iOS 26, davor Material mit Schatten. Nur für Bedienelemente, nie auf dem Glasblatt.
    @ViewBuilder func schwebend(gewaehlt: Bool = false, id: String, in raum: Namespace.ID) -> some View {
        if #available(iOS 26.0, *), !Demo.ohneGlas {
            glassEffect(gewaehlt ? .regular.tint(.blue).interactive() : .regular.interactive(), in: .capsule).glassEffectID(id, in: raum)
        } else {
            background(gewaehlt ? AnyShapeStyle(.blue) : AnyShapeStyle(.regularMaterial), in: .capsule)
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        }
    }

    /// Ein runder Knopf auf dem Blatt. Das Blatt ist schon aus Glas, darauf kommt kein zweites.
    func rund() -> some View {
        font(.body.weight(.medium)).frame(width: 44, height: 44).background(Color(.tertiarySystemFill), in: .circle).contentShape(.circle)
    }
}

/// Hält Glasflächen zusammen, damit sie beim Umschalten ineinanderfließen.
struct Glasgruppe<Inhalt: View>: View {
    var abstand: CGFloat = 8
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        if #available(iOS 26.0, *), !Demo.ohneGlas {
            GlassEffectContainer(spacing: abstand) { inhalt }
        } else {
            inhalt
        }
    }
}

/// Bus und Bahn, Fahrrad, E-Scooter oder zu Fuß. Der gewählte Modus zeigt seinen Namen.
struct Modusleiste: View {
    @Environment(Modell.self) private var modell
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @Namespace private var raum

    var body: some View {
        Glasgruppe(abstand: 14) {
            HStack(spacing: 8) {
                ForEach(Modus.allCases) { m in
                    let an = modell.modus == m
                    Button {
                        withAnimation(ruhig ? nil : .bouncy(duration: 0.45)) { modell.modus = m }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: m.symbol).font(.body.weight(.semibold))
                            if an { Text(m.name).font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize() }
                        }
                        .foregroundStyle(an ? Color.white : Color.primary)
                        .padding(.horizontal, an ? 16 : 0)
                        .frame(minWidth: 48, minHeight: 48)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .schwebend(gewaehlt: an, id: m.id, in: raum)
                    .accessibilityLabel(m.name)
                    .accessibilityAddTraits(an ? .isSelected : [])
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: modell.modus)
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
