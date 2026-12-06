import SwiftUI

struct RetinaLabView: View {
    @EnvironmentObject var service: DisplayService
    @EnvironmentObject var switcher: ModeSwitcher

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
            Divider()
            Label("Sicurezza: si possono applicare solo modalità elencate da macOS. Ogni cambio vale solo per questa sessione e va confermato entro \(ModeSwitcher.confirmSeconds) secondi, altrimenti torna la configurazione originale. Il logout la ripristina sempre.",
                  systemImage: "lock.shield")
                .font(.callout)
            Toggle("Ripristina la configurazione originale quando chiudo DisplayLab", isOn: $switcher.restoreOnQuit)
        }
        .card()
    }
}

private struct PresetCard: View {
    @EnvironmentObject var switcher: ModeSwitcher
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
                    Button("Applica") { switcher.apply(mode, to: display) }
                        .disabled(!switcher.canApply || display.isCurrent(mode) || !mode.isListedBySystem)
                        .help(display.isCurrent(mode) ? "Già in uso" : "Applica per questa sessione, con conferma entro \(ModeSwitcher.confirmSeconds) secondi")
                }
            }
            if evaluation.status == .virtualDisplay, let planned = evaluation.plannedPipeline {
                PipelineDiagram(pipeline: planned)
                VirtualDisplayControls(display: display)
            }
        }
        .card()
    }
}

/// Start / stop controls for the experimental Retina 5K Simulation (virtual display, private API).
struct VirtualDisplayControls: View {
    @EnvironmentObject var switcher: ModeSwitcher
    let display: DisplayInfo

    var body: some View {
        HStack(spacing: 8) {
            TagBadge(text: "Sperimentale · API privata", color: .purple)
            if switcher.virtualDisplayActive && switcher.pendingChange == nil && !switcher.preparingVirtualDisplay {
                TagBadge(text: "Attiva ora", color: .blue)
            }
            Spacer()
            if switcher.preparingVirtualDisplay {
                ProgressView().controlSize(.small)
                Text("Preparazione…").font(.caption).foregroundStyle(.secondary)
            } else if switcher.virtualDisplayActive {
                Button("Disattiva") { switcher.restoreOriginal(reason: "Retina 5K Simulation disattivata: configurazione originale ripristinata.") }
            } else {
                Button("Avvia 5K Simulation") { switcher.startVirtual5K(on: display) }
                    .disabled(!switcher.canApply)
                    .help("Crea un display virtuale 5120 × 2880 HiDPI e lo duplica sulla TV, con conferma entro \(ModeSwitcher.confirmSeconds) secondi")
            }
        }
    }
}
