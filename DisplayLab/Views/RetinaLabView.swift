import SwiftUI

struct RetinaLabView: View {
    @EnvironmentObject var service: DisplayService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                DisplayPicker()
                explanationCard
                if let d = service.selectedDisplay {
                    ForEach(RetinaLab.evaluateAll(display: d, virtualDisplayAPIPresent: service.virtualDisplayAPIPresent)) { evaluation in
                        PresetCard(evaluation: evaluation, display: d)
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("Retina Scaling Lab")
    }

    private var explanationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Tre risoluzioni diverse")
            Label("**Risoluzione logica**: quanto spazio vedi sul desktop, in punti. Decide la grandezza di testo e finestre.",
                  systemImage: "rectangle.dashed")
            Label("**Framebuffer**: quanti pixel la GPU disegna davvero. In HiDPI è il doppio della logica in ogni direzione.",
                  systemImage: "cpu")
            Label("**Pannello fisico**: i pixel reali della TV. Se il framebuffer è diverso, l'immagine viene ridimensionata.",
                  systemImage: "tv")
            Text("Il cambio di modalità (con conferma, timeout e ripristino automatico) arriva nella Fase 4. Per ora questa pagina verifica soltanto cosa macOS offre davvero.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct PresetCard: View {
    let evaluation: PresetEvaluation
    let display: DisplayInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: evaluation.preset.symbol)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(evaluation.preset.title).font(.title3.weight(.semibold))
                    Text(evaluation.preset.summary).foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(status: evaluation.status)
            }
            Text(evaluation.note).font(.callout)
            if let mode = evaluation.mode {
                PipelineDiagram(pipeline: RenderPipeline(mode: mode, native: display.native))
                HStack(spacing: 8) {
                    TagBadge(text: mode.refreshLabel, color: mode.refreshRate >= 59 ? .green : .orange)
                    if display.isCurrent(mode) {
                        TagBadge(text: "In uso ora", color: .blue)
                    }
                    Spacer()
                    Button("Applica") {}
                        .disabled(true)
                        .help("Disponibile nella Fase 4, con conferma e ripristino automatico")
                }
            }
        }
        .card()
    }
}
