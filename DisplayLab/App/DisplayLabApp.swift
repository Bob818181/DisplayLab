import SwiftUI

@main
struct DisplayLabApp: App {
    @StateObject private var service = DisplayService()

    var body: some Scene {
        WindowGroup("DisplayLab") {
            ContentView()
                .environmentObject(service)
                .frame(minWidth: 980, minHeight: 640)
        }
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Aggiorna display") { service.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
