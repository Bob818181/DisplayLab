import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var service: DisplayService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                systemCard
                if let tv = service.primaryExternal {
                    simulationCard(tv)
                } else {
                    noExternalCard
                }
                SectionHeader(title: "Display collegati",
                              subtitle: "Aggiornati automaticamente quando colleghi, scolleghi o cambi risoluzione")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16)], spacing: 16) {
                    ForEach(service.displays) { display in
                        DisplaySummaryCard(display: display)
                    }
                }
                eventsCard
            }
            .padding(24)
        }
        .navigationTitle("Dashboard")
    }

    private var systemCard: some View {
        let s = service.system
        return HStack(spacing: 16) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(s.chip) · \(s.modelIdentifier)").font(.title3.weight(.semibold))
                Text("macOS \(s.macOSName) \(s.macOSVersion) (\(s.macOSBuild)) · \(String(format: "%.0f", s.memoryGB)) GB di memoria")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !s.isM1 {
                TagBadge(text: "Testato solo su M1", color: .orange)
            }
        }
        .card()
    }

    private var noExternalCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "tv.slash")
                .font(.system(size: 30))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Nessun display esterno rilevato").font(.headline)
                Text("Collega la TV tramite l'adattatore USB-C → HDMI: DisplayLab la rileva automaticamente.")
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func simulationCard(_ tv: DisplayInfo) -> some View {
        let evaluation = RetinaLab.evaluate(.simulation5K, display: tv,
                                            virtualDisplayAPIPresent: service.virtualDisplayAPIPresent)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Retina 5K Simulation – verifica di fattibilità").font(.title3.weight(.semibold))
                    Text("Su \(tv.name) · pannello \(tv.native?.description ?? "sconosciuto")")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(status: evaluation.status)
            }
            Text(evaluation.note)
            if let mode = evaluation.mode {
                PipelineDiagram(pipeline: RenderPipeline(mode: mode, native: tv.native))
                HStack(spacing: 8) {
                    TagBadge(text: "Frequenza: \(mode.refreshLabel)",
                             color: mode.refreshRate >= 59 ? .green : .orange)
                    if tv.isCurrent(mode) {
                        TagBadge(text: "Modalità attualmente in uso", color: .blue)
                    }
                }
                if mode.refreshRate > 0 && mode.refreshRate < 59 {
                    Text("Frequenza sotto i 60 Hz: probabilmente un limite dell'adattatore USB-C → HDMI (HDMI 1.4).")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            if evaluation.status == .virtualDisplay, let planned = evaluation.plannedPipeline {
                PipelineDiagram(pipeline: planned)
                VirtualDisplayControls(display: tv)
            }
            Text("Il riquadro si basa sulle modalità dichiarate da macOS. Le modifiche si applicano solo con i pulsanti, sempre con conferma e ripristino automatico.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    private var eventsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Eventi display", subtitle: "Dal callback CoreGraphics di riconfigurazione")
            if service.events.isEmpty {
                Text("Nessun evento da quando DisplayLab è aperta.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            } else {
                ForEach(service.events.prefix(8)) { event in
                    HStack {
                        Text(event.date, style: .time).monospacedDigit().foregroundStyle(.secondary)
                        Text("Display \(event.displayID): \(event.summary)")
                    }
                    .font(.callout)
                }
            }
        }
        .card()
    }
}

struct DisplaySummaryCard: View {
    let display: DisplayInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: display.isBuiltin ? "laptopcomputer" : "tv")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(display.name).font(.headline)
                    Text("\(display.kindLabel) · ID \(display.id)\(display.isMain ? " · principale" : "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let current = display.current, current.isHiDPI {
                    TagBadge(text: "HiDPI", color: .purple)
                }
            }
            Divider()
            InfoRow(label: "Pannello (nativa)", value: display.native?.description ?? "?")
            if let c = display.current {
                InfoRow(label: "Risoluzione logica", value: c.logical.description)
                InfoRow(label: "Framebuffer", value: c.framebuffer.description)
                InfoRow(label: "Frequenza", value: c.refreshLabel)
                InfoRow(label: "Scala di rendering", value: c.scaleLabel)
            }
            InfoRow(label: "Modalità disponibili", value: "\(display.modes.count) (\(display.modes.filter(\.isHiDPI).count) HiDPI)")
        }
        .card()
    }
}
