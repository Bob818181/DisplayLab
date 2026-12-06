import SwiftUI

struct DisplayManagerView: View {
    @EnvironmentObject var service: DisplayService
    @EnvironmentObject var switcher: ModeSwitcher
    @State private var onlyHiDPI = false
    @State private var showNonGUI = false

    var body: some View {
        Group {
            if let display = service.selectedDisplay {
                content(display)
            } else {
                ContentUnavailableView("Nessun display rilevato", systemImage: "display")
            }
        }
        .navigationTitle("Display Manager")
    }

    private func content(_ d: DisplayInfo) -> some View {
        VSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    DisplayPicker()
                    HStack(alignment: .top, spacing: 16) {
                        identityCard(d)
                        renderingCard(d)
                    }
                    if let pipeline = d.currentPipeline {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Modalità attuale",
                                          subtitle: "Risoluzione logica, framebuffer e pannello fisico")
                            PipelineDiagram(pipeline: pipeline)
                        }
                        .card()
                    }
                }
                .padding(20)
            }
            .frame(minHeight: 260)

            modesTable(d)
                .frame(minHeight: 220)
        }
    }

    private func identityCard(_ d: DisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Identificazione")
            InfoRow(label: "Nome", value: d.name)
            InfoRow(label: "Tipo", value: d.kindLabel + (d.isMain ? " · principale" : ""))
            InfoRow(label: "ID CoreGraphics", value: "\(d.id)")
            InfoRow(label: "Vendor / Modello", value: String(format: "0x%04X / 0x%04X", d.vendorID, d.modelID))
            InfoRow(label: "Numero di serie", value: d.serialNumber == 0 ? "non dichiarato" : "\(d.serialNumber)")
            InfoRow(label: "Dimensioni dichiarate", value: physicalSizeText(d))
            InfoRow(label: "Densità (PPI)", value: d.ppi.map { String(format: "%.0f ppi", $0) } ?? "n/d")
        }
        .card()
    }

    private func renderingCard(_ d: DisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Rendering")
            InfoRow(label: "Risoluzione nativa", value: d.native?.description ?? "?")
            InfoRow(label: "Origine del dato", value: d.nativeSource.rawValue)
            if let preferred = d.edidPreferred {
                InfoRow(label: "Preferita dall'EDID", value: preferred.description)
            }
            InfoRow(label: "Backing scale (AppKit)", value: String(format: "%.1f×", d.backingScale))
            InfoRow(label: "Frequenza max", value: d.maxFramesPerSecond > 0 ? "\(d.maxFramesPerSecond) Hz" : "n/d")
            InfoRow(label: "Spazio colore", value: d.colorSpaceName)
            InfoRow(label: "EDR (HDR) potenziale", value: String(format: "%.1f×", d.edrPotential))
            InfoRow(label: "Mirroring", value: d.mirrorDescription)
            InfoRow(label: "Rotazione", value: String(format: "%.0f°", d.rotation))
        }
        .card()
    }

    private func modesTable(_ d: DisplayInfo) -> some View {
        let rows = d.modes.filter { mode in
            (!onlyHiDPI || mode.isHiDPI) && (showNonGUI || mode.isUsableForDesktopGUI)
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionHeader(title: "Modalità disponibili (\(rows.count))",
                              subtitle: "Da CGDisplayCopyAllDisplayModes, incluse le HiDPI nascoste di default")
                Spacer()
                Toggle("Solo HiDPI", isOn: $onlyHiDPI)
                Toggle("Mostra non utilizzabili per il desktop", isOn: $showNonGUI)
            }
            .toggleStyle(.checkbox)
            .padding(.horizontal, 20)
            .padding(.top, 12)

            Table(rows) {
                TableColumn("Risoluzione logica") { m in
                    Text(m.logical.description).monospacedDigit()
                }
                TableColumn("Framebuffer") { m in
                    Text(m.framebuffer.description).monospacedDigit()
                }
                TableColumn("Scala") { m in
                    Text(m.scaleLabel).monospacedDigit()
                }
                .width(60)
                TableColumn("Frequenza") { m in
                    Text(m.refreshLabel).monospacedDigit()
                }
                .width(90)
                TableColumn("Caratteristiche") { m in
                    HStack(spacing: 4) {
                        if d.isCurrent(m) { TagBadge(text: "ATTUALE", color: .blue) }
                        if m.isNativeFlag { TagBadge(text: "NATIVA", color: .green) }
                        if m.isDefaultFlag { TagBadge(text: "PREDEFINITA", color: .teal) }
                        if m.isHiDPI { TagBadge(text: "HiDPI", color: .purple) }
                        if !m.isUsableForDesktopGUI { TagBadge(text: "non-GUI", color: .gray) }
                        if !m.isListedBySystem { TagBadge(text: "fuori elenco", color: .orange) }
                    }
                }
                TableColumn("") { m in
                    if m.isUsableForDesktopGUI && m.isListedBySystem && !d.isCurrent(m) {
                        Button("Applica") { switcher.apply(m, to: d) }
                            .controlSize(.small)
                            .disabled(!switcher.canApply)
                    }
                }
                .width(70)
            }
        }
    }

    private func physicalSizeText(_ d: DisplayInfo) -> String {
        let w = Int(d.physicalSizeMM.width), h = Int(d.physicalSizeMM.height)
        guard w > 0, h > 0 else { return "non dichiarate" }
        let inches = d.diagonalInches.map { String(format: " (%.1f\")", $0) } ?? ""
        return "\(w) × \(h) mm\(inches)"
    }

}
