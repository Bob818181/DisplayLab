import SwiftUI

/// Shown for sections that are not implemented yet. States so plainly: nothing here is simulated.
struct UpcomingLabView: View {
    let title: String
    let symbol: String
    let phase: String
    let items: [String]

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: symbol)
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.tint)
            Text(title).font(.largeTitle.weight(.semibold))
            TagBadge(text: "In sviluppo · \(phase)", color: .orange)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Label(item, systemImage: "circle.dashed")
                }
            }
            .frame(maxWidth: 420, alignment: .leading)
            .card()
            .frame(maxWidth: 460)
            Text("Questa sezione non è ancora attiva: nessun risultato viene simulato.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
    }
}
