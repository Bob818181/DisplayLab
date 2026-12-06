import AppKit
import CoreGraphics

/// A mode change waiting for the user's confirmation.
struct PendingChange: Identifiable {
    let id = UUID()
    let displayID: CGDirectDisplayID
    let displayName: String
    let mode: DisplayModeInfo
    var secondsLeft: Int
}

/// Applies display modes safely.
///
/// Safety rules:
/// - only modes that macOS itself lists as usable for the desktop can be applied;
/// - changes use `kCGConfigureForSession`: never written to the permanent configuration,
///   so a logout always brings the original settings back;
/// - every change must be confirmed within `confirmSeconds`, otherwise it is undone;
/// - undoing uses `CGRestorePermanentDisplayConfiguration`, i.e. the configuration
///   saved by System Settings, which this app never modifies;
/// - an unconfirmed change interrupted by a crash is undone at the next launch;
/// - by default the original configuration is restored when DisplayLab quits.
final class ModeSwitcher: ObservableObject {
    static let confirmSeconds = 15
    private static let unconfirmedKey = "DisplayLab.unconfirmedChange"
    private static let sessionModifiedKey = "DisplayLab.sessionModified"
    private static let restoreOnQuitKey = "DisplayLab.restoreOnQuit"

    @Published var pendingChange: PendingChange?
    @Published private(set) var sessionModified: Bool
    @Published var notice: String?
    @Published var restoreOnQuit: Bool {
        didSet { UserDefaults.standard.set(restoreOnQuit, forKey: Self.restoreOnQuitKey) }
    }

    /// Fase 4b: the virtual display, alive only while this object holds it.
    @Published private(set) var virtualDisplayActive = false
    @Published private(set) var preparingVirtualDisplay = false

    private weak var service: DisplayService?
    private var virtualDisplay: DLVirtualDisplay?
    private var countdown: Timer?
    private var terminateObserver: NSObjectProtocol?

    init(service: DisplayService) {
        self.service = service
        let defaults = UserDefaults.standard
        restoreOnQuit = defaults.object(forKey: Self.restoreOnQuitKey) as? Bool ?? true
        sessionModified = defaults.bool(forKey: Self.sessionModifiedKey)

        if defaults.bool(forKey: Self.unconfirmedKey) {
            CGRestorePermanentDisplayConfiguration()
            defaults.set(false, forKey: Self.unconfirmedKey)
            defaults.set(false, forKey: Self.sessionModifiedKey)
            sessionModified = false
            notice = "DisplayLab era stata chiusa durante una modifica non confermata: la configurazione originale è stata ripristinata."
            service.refresh()
        }

        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleTermination()
        }
    }

    deinit {
        countdown?.invalidate()
        if let observer = terminateObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var canApply: Bool { pendingChange == nil && virtualDisplay == nil && !preparingVirtualDisplay }

    func apply(_ mode: DisplayModeInfo, to display: DisplayInfo) {
        guard canApply else { return }
        guard mode.isUsableForDesktopGUI, mode.isListedBySystem else {
            notice = "Modalità non applicabile: macOS non la elenca come utilizzabile per il desktop."
            return
        }
        guard let systemMode = DisplayInspector.systemMode(matching: mode, display: display.id) else {
            notice = "La modalità \(mode.logical) → \(mode.framebuffer) non è più disponibile. Premi Aggiorna."
            return
        }

        setUnconfirmed(true)

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            setUnconfirmed(false)
            notice = "macOS non ha permesso di iniziare la configurazione del display."
            return
        }
        let configureResult = CGConfigureDisplayWithDisplayMode(config, display.id, systemMode, nil)
        guard configureResult == .success else {
            CGCancelDisplayConfiguration(config)
            setUnconfirmed(false)
            notice = "macOS ha rifiutato la modalità (errore \(configureResult.rawValue)). Nessuna modifica applicata."
            return
        }
        let completeResult = CGCompleteDisplayConfiguration(config, .forSession)
        guard completeResult == .success else {
            setUnconfirmed(false)
            notice = "macOS non ha applicato la modalità (errore \(completeResult.rawValue))."
            return
        }

        setSessionModified(true)
        pendingChange = PendingChange(displayID: display.id, displayName: display.name,
                                      mode: mode, secondsLeft: Self.confirmSeconds)
        startCountdown()
        NSApp.activate(ignoringOtherApps: true)
        service?.refresh()
    }

    func confirmPending() {
        countdown?.invalidate()
        countdown = nil
        if let change = pendingChange, virtualDisplay != nil {
            notice = "Retina 5K Simulation attiva su \(change.displayName). Resta attiva finché DisplayLab è aperta: chiudendo l'app o premendo Ripristina originale torna la configurazione normale."
        } else if let change = pendingChange {
            notice = "Modalità \(change.mode.logical) → \(change.mode.framebuffer) mantenuta su \(change.displayName) fino al logout o al ripristino."
        }
        pendingChange = nil
        setUnconfirmed(false)
    }

    func restoreOriginal(reason: String = "Configurazione originale ripristinata.") {
        countdown?.invalidate()
        countdown = nil
        pendingChange = nil
        tearDownVirtualDisplay()
        CGRestorePermanentDisplayConfiguration()
        setUnconfirmed(false)
        setSessionModified(false)
        notice = reason
        service?.refresh()
    }

    // MARK: - Fase 4b: Retina 5K Simulation through a virtual display (private API)

    /// Creates a 5120 × 2880 HiDPI virtual display, checks that macOS offers
    /// 2560 × 1440 → 5120 × 2880 on it, then mirrors it onto the physical display.
    func startVirtual5K(on tv: DisplayInfo) {
        guard canApply else { return }
        guard DLVirtualDisplay.isSupported else {
            notice = "L'API privata CGVirtualDisplay non è disponibile su questo macOS."
            return
        }
        guard !tv.isBuiltin, !tv.isVirtual else { return }

        setUnconfirmed(true)
        let size = tv.physicalSizeMM.width > 0 ? tv.physicalSizeMM : CGSize(width: 597, height: 336)
        guard let display = DLVirtualDisplay(
            name: "DisplayLab 5K",
            maxPixelsWide: 5120, maxPixelsHigh: 2880,
            sizeInMillimeters: size,
            modeWidths: [5120, 3840, 2560].map { NSNumber(value: $0) },
            modeHeights: [2880, 2160, 1440].map { NSNumber(value: $0) },
            refreshRate: 60, hiDPI: true,
            vendorID: DisplayInfo.virtualVendorID, productID: DisplayInfo.virtualProductID
        ) else {
            setUnconfirmed(false)
            notice = "macOS non ha creato il display virtuale 5120 × 2880. Nessuna modifica applicata."
            return
        }
        virtualDisplay = display
        virtualDisplayActive = true
        preparingVirtualDisplay = true
        waitForVirtualMode(display, tv: tv, attempt: 0)
    }

    /// The virtual display's modes appear asynchronously: poll for up to ~5 s.
    private func waitForVirtualMode(_ display: DLVirtualDisplay, tv: DisplayInfo, attempt: Int) {
        guard virtualDisplay === display else { return }
        let virtualID = display.displayID
        let modes = DisplayInspector.modes(for: virtualID)
        if let target = modes.first(where: {
            $0.logical == RetinaLab.target5KLogical && $0.framebuffer == RetinaLab.target5KFramebuffer && $0.isUsableForDesktopGUI
        }) {
            preparingVirtualDisplay = false
            mirror(tv: tv, onto: virtualID, using: target)
        } else if attempt < 20 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.waitForVirtualMode(display, tv: tv, attempt: attempt + 1)
            }
        } else {
            let found = modes.prefix(8).map { "\($0.logical) → \($0.framebuffer)" }.joined(separator: ", ")
            failVirtual("Il display virtuale è stato creato, ma macOS non offre 2560 × 1440 → 5120 × 2880 (modalità trovate: \(found.isEmpty ? "nessuna" : found)). Nessuna modifica applicata.")
        }
    }

    private func mirror(tv: DisplayInfo, onto virtualID: CGDirectDisplayID, using target: DisplayModeInfo) {
        guard let systemMode = DisplayInspector.systemMode(matching: target, display: virtualID) else {
            failVirtual("La modalità 2560 × 1440 HiDPI del display virtuale non è utilizzabile.")
            return
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            failVirtual("macOS non ha permesso di iniziare la configurazione dei display.")
            return
        }
        var results: [CGError] = []
        results.append(CGConfigureDisplayWithDisplayMode(config, virtualID, systemMode, nil))
        results.append(CGConfigureDisplayMirrorOfDisplay(config, tv.id, virtualID))
        // The MacBook screen currently duplicating the TV keeps duplicating the same picture.
        if let builtin = service?.displays.first(where: { $0.isBuiltin }), builtin.isInMirrorSet {
            results.append(CGConfigureDisplayMirrorOfDisplay(config, builtin.id, virtualID))
        }
        if let failure = results.first(where: { $0 != .success }) {
            CGCancelDisplayConfiguration(config)
            failVirtual("macOS ha rifiutato la configurazione del mirroring (errore \(failure.rawValue)). Nessuna modifica applicata.")
            return
        }
        let complete = CGCompleteDisplayConfiguration(config, .forSession)
        guard complete == .success else {
            failVirtual("macOS non ha applicato il mirroring (errore \(complete.rawValue)).")
            return
        }

        setSessionModified(true)
        pendingChange = PendingChange(displayID: tv.id, displayName: "\(tv.name) tramite display virtuale",
                                      mode: target, secondsLeft: Self.confirmSeconds)
        startCountdown()
        NSApp.activate(ignoringOtherApps: true)
        service?.refresh()
    }

    private func failVirtual(_ message: String) {
        preparingVirtualDisplay = false
        tearDownVirtualDisplay()
        CGRestorePermanentDisplayConfiguration()
        setUnconfirmed(false)
        notice = message
        service?.refresh()
    }

    private func tearDownVirtualDisplay() {
        virtualDisplay?.invalidate()
        virtualDisplay = nil
        virtualDisplayActive = false
        preparingVirtualDisplay = false
    }

    private func startCountdown() {
        countdown?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        countdown = timer
    }

    private func tick() {
        guard var change = pendingChange else {
            countdown?.invalidate()
            countdown = nil
            return
        }
        change.secondsLeft -= 1
        if change.secondsLeft <= 0 {
            restoreOriginal(reason: "Nessuna conferma entro \(Self.confirmSeconds) secondi: configurazione originale ripristinata.")
        } else {
            pendingChange = change
        }
    }

    private func handleTermination() {
        // The virtual display disappears with the process anyway; restore explicitly so the
        // physical display does not stay configured as a mirror.
        if pendingChange != nil || virtualDisplay != nil || (sessionModified && restoreOnQuit) {
            tearDownVirtualDisplay()
            CGRestorePermanentDisplayConfiguration()
            setUnconfirmed(false)
            setSessionModified(false)
        }
    }

    private func setUnconfirmed(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: Self.unconfirmedKey)
        UserDefaults.standard.synchronize()
    }

    private func setSessionModified(_ value: Bool) {
        sessionModified = value
        UserDefaults.standard.set(value, forKey: Self.sessionModifiedKey)
    }
}
