import SwiftUI

struct WillkommenView: View {
    @Environment(Modell.self) private var modell
    @State private var suche = Demo.szene == "suche"

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(systemName: "house.fill")
                .font(.system(size: 52, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 112, height: 112)
                .background(LinearGradient(colors: [.blue, .indigo], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(.bottom, 24)
                .accessibilityHidden(true)
            Text("Willkommen bei\nHeimweg").font(.largeTitle.bold()).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 22) {
                punkt("figure.walk", .orange, "Wann du losmusst", "Mit Fußweg, Verspätung und ein paar Minuten Reserve.")
                punkt("moon.stars.fill", .indigo, "Die letzte Bahn", "Damit du nachts nicht irgendwo strandest.")
                punkt("umbrella.fill", .blue, "Ob du nass wirst", "Mit dem Regenradar des Deutschen Wetterdienstes.")
            }
            .padding(.top, 40)
            .padding(.horizontal, 36)
            Spacer()
            Spacer()
            BreiterKnopf(titel: "Zuhause festlegen", symbol: "house.fill") { suche = true }
                .hauptknopf()
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(Color(.systemBackground))
        .sheet(isPresented: $suche) { SucheView().environment(modell) }
    }

    private func punkt(_ symbol: String, _ farbe: Color, _ titel: String, _ text: String) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: symbol).font(.title).foregroundStyle(farbe).frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
