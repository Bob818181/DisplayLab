import AppKit
import CoreGraphics

/// Keeps the list of displays up to date. Read-only: it never changes a display mode.
final class DisplayService: ObservableObject {
    @Published private(set) var displays: [DisplayInfo] = []
    @Published var selectedDisplayID: CGDirectDisplayID?
    @Published private(set) var lastRefresh = Date()
    @Published private(set) var events: [DisplayEvent] = []

    let system = SystemInfo.current()
    /// Whether the private CGVirtualDisplay class exists on this macOS. Only checked, never used here.
    let virtualDisplayAPIPresent = DLVirtualDisplay.isSupported

    private var screenObserver: NSObjectProtocol?

    init() {
        refresh()
        CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback,
                                                 Unmanaged.passUnretained(self).toOpaque())
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback,
                                               Unmanaged.passUnretained(self).toOpaque())
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var selectedDisplay: DisplayInfo? {
        displays.first { $0.id == selectedDisplayID } ?? displays.first
    }

    var externalDisplays: [DisplayInfo] { displays.filter { !$0.isBuiltin && !$0.isVirtual } }
    var primaryExternal: DisplayInfo? { externalDisplays.first }

    func refresh() {
        displays = DisplayInspector.onlineDisplays()
        if selectedDisplayID == nil || !displays.contains(where: { $0.id == selectedDisplayID }) {
            selectedDisplayID = (displays.first { !$0.isBuiltin && !$0.isVirtual } ?? displays.first)?.id
        }
        lastRefresh = Date()
    }

    fileprivate func handleReconfiguration(display: CGDirectDisplayID, flags: CGDisplayChangeSummaryFlags) {
        var parts: [String] = []
        if flags.contains(.addFlag) { parts.append("collegato") }
        if flags.contains(.removeFlag) { parts.append("scollegato") }
        if flags.contains(.enabledFlag) { parts.append("attivato") }
        if flags.contains(.disabledFlag) { parts.append("disattivato") }
        if flags.contains(.setModeFlag) { parts.append("modalità cambiata") }
        if flags.contains(.setMainFlag) { parts.append("diventato principale") }
        if flags.contains(.mirrorFlag) { parts.append("mirroring attivato") }
        if flags.contains(.unMirrorFlag) { parts.append("mirroring disattivato") }
        if flags.contains(.movedFlag) { parts.append("spostato") }
        if flags.contains(.desktopShapeChangedFlag) { parts.append("area desktop cambiata") }
        let summary = parts.isEmpty ? "riconfigurato" : parts.joined(separator: ", ")

        events.insert(DisplayEvent(date: Date(), displayID: display, summary: summary), at: 0)
        if events.count > 50 { events.removeLast(events.count - 50) }
        refresh()
    }

    func copyReportToPasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(diagnosticReport(), forType: .string)
    }

    func diagnosticReport() -> String {
        var lines: [String] = []
        lines.append("DisplayLab – report diagnostico – \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("macOS \(system.macOSName) \(system.macOSVersion) (\(system.macOSBuild)) · \(system.chip) · \(system.modelIdentifier) · \(String(format: "%.0f", system.memoryGB)) GB")
        lines.append("CGVirtualDisplay (API privata) presente: \(virtualDisplayAPIPresent ? "sì" : "no")")
        for d in displays {
            lines.append("")
            lines.append("=== \(d.name) – ID \(d.id) – \(d.kindLabel)\(d.isMain ? " – principale" : "")")
            lines.append("Vendor \(String(format: "0x%04X", d.vendorID)) · Modello \(String(format: "0x%04X", d.modelID)) · Seriale \(d.serialNumber)")
            lines.append("Dimensioni fisiche: \(Int(d.physicalSizeMM.width))×\(Int(d.physicalSizeMM.height)) mm")
            lines.append("Nativa: \(d.native?.description ?? "?") (\(d.nativeSource.rawValue))")
            if let preferred = d.edidPreferred {
                lines.append("Risoluzione preferita dall'EDID: \(preferred)")
            }
            lines.append("Mirroring: \(d.mirrorDescription)")
            lines.append("Backing scale: \(d.backingScale) · Max FPS: \(d.maxFramesPerSecond) · EDR: \(d.edrPotential) · Colore: \(d.colorSpaceName)")
            if let c = d.current {
                lines.append("ATTUALE: logica \(c.logical) → framebuffer \(c.framebuffer) · \(c.refreshLabel)")
            }
            for evaluation in RetinaLab.evaluateAll(display: d, virtualDisplayAPIPresent: virtualDisplayAPIPresent) {
                var line = "[\(evaluation.preset.title)] \(evaluation.status.label)"
                if let m = evaluation.mode {
                    line += " – \(m.logical) → \(m.framebuffer) @ \(m.refreshLabel)"
                }
                lines.append(line)
            }
            lines.append("Modalità (\(d.modes.count)):")
            for m in d.modes {
                var tags: [String] = []
                if m.isNativeFlag { tags.append("NATIVA") }
                if m.isDefaultFlag { tags.append("predefinita") }
                if m.isHiDPI { tags.append("HiDPI") }
                if !m.isUsableForDesktopGUI { tags.append("non-GUI") }
                if d.isCurrent(m) { tags.append("ATTUALE") }
                if !m.isListedBySystem { tags.append("fuori-elenco") }
                lines.append("  \(m.logical) pt → \(m.framebuffer) px · \(m.scaleLabel) · \(m.refreshLabel) · \(tags.joined(separator: " "))")
            }
        }
        return lines.joined(separator: "\n")
    }
}

/// C callback for CGDisplayRegisterReconfigurationCallback. Hops to the main queue.
private func displayReconfigurationCallback(_ display: CGDirectDisplayID,
                                            _ flags: CGDisplayChangeSummaryFlags,
                                            _ userInfo: UnsafeMutableRawPointer?) {
    guard let userInfo, !flags.contains(.beginConfigurationFlag) else { return }
    let service = Unmanaged<DisplayService>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        service.handleReconfiguration(display: display, flags: flags)
    }
}
