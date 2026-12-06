import SwiftUI

@main
struct DisplayLabApp: App {
    @StateObject private var service: DisplayService
    @StateObject private var switcher: ModeSwitcher

    init() {
        let service = DisplayService()
        _service = StateObject(wrappedValue: service)
        _switcher = StateObject(wrappedValue: ModeSwitcher(service: service))
    }

    var body: some Scene {
        WindowGroup("DisplayLab") {
            ContentView()
                .environmentObject(service)
                .environmentObject(switcher)
                .frame(minWidth: 980, minHeight: 640)
        }
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Aggiorna display") { service.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Ripristina configurazione originale") { switcher.restoreOriginal() }
                    .keyboardShortcut("0", modifiers: [.command, .option])
            }
        }
    }
}
