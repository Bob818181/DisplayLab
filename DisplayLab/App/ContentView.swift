import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case displayManager
    case retinaLab
    case textLab
    case displayTest
    case motionTest

    var id: Self { self }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .displayManager: return "Display Manager"
        case .retinaLab: return "Retina Scaling Lab"
        case .textLab: return "Text Quality Lab"
        case .displayTest: return "Display Test"
        case .motionTest: return "Motion Test"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .displayManager: return "display.2"
        case .retinaLab: return "square.resize"
        case .textLab: return "textformat.size"
        case .displayTest: return "paintpalette"
        case .motionTest: return "arrow.up.and.down.and.arrow.left.and.right"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var service: DisplayService
    @State private var selection: SidebarItem? = .dashboard
    @State private var reportCopied = false

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Panoramica") {
                    row(.dashboard)
                    row(.displayManager)
                }
                Section("Laboratori") {
                    row(.retinaLab)
                    row(.textLab)
                }
                Section("Test") {
                    row(.displayTest)
                    row(.motionTest)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            detail
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            service.copyReportToPasteboard()
                            reportCopied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { reportCopied = false }
                        } label: {
                            Label(reportCopied ? "Copiato" : "Copia report",
                                  systemImage: reportCopied ? "checkmark" : "doc.on.clipboard")
                        }
                        .help("Copia negli appunti un report diagnostico di tutti i display")

                        Button {
                            service.refresh()
                        } label: {
                            Label("Aggiorna", systemImage: "arrow.clockwise")
                        }
                        .help("Rileggi i display (⌘R)")
                    }
                }
        }
    }

    private func row(_ item: SidebarItem) -> some View {
        Label(item.title, systemImage: item.symbol).tag(item)
    }

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .dashboard {
        case .dashboard:
            DashboardView()
        case .displayManager:
            DisplayManagerView()
        case .retinaLab:
            RetinaLabView()
        case .textLab:
            UpcomingLabView(title: "Text Quality Lab", symbol: "textformat.size", phase: "Fase 5", items: [
                "Testi CoreText da 6 a 18 pt in diversi pesi",
                "Linee sottili da 1 pixel fisico e da 1 punto",
                "Confronto diretto tra scaling 1,5× e 2×",
                "Test di crominanza 4:4:4 / 4:2:2 / 4:2:0 dell'adattatore HDMI",
                "Leggibilità del testo durante lo scrolling",
            ])
        case .displayTest:
            UpcomingLabView(title: "Display Test", symbol: "paintpalette", phase: "Fase 5", items: [
                "Pixel difettosi a schermo intero",
                "Colori primari RGB",
                "Scala di grigi e gradienti a 10 bit (Metal)",
                "Banding e livelli di nero",
                "Uniformità visiva",
            ])
        case .motionTest:
            UpcomingLabView(title: "Motion Test", symbol: "arrow.up.and.down.and.arrow.left.and.right", phase: "Fase 5", items: [
                "Scrolling verticale e orizzontale sincronizzato al refresh",
                "Velocità regolabile e test a diverse frequenze",
                "Ghosting e motion blur",
            ])
        }
    }
}
