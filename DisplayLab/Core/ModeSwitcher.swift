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

    private weak var service: DisplayService?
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

    var canApply: Bool { pendingChange == nil }

    func apply(_ mode: DisplayModeInfo, to display: DisplayInfo) {
        guard pendingChange == nil else { return }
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
        if let change = pendingChange {
            notice = "Modalità \(change.mode.logical) → \(change.mode.framebuffer) mantenuta su \(change.displayName) fino al logout o al ripristino."
        }
        pendingChange = nil
        setUnconfirmed(false)
    }

    func restoreOriginal(reason: String = "Configurazione originale ripristinata.") {
        countdown?.invalidate()
        countdown = nil
        pendingChange = nil
        CGRestorePermanentDisplayConfiguration()
        setUnconfirmed(false)
        setSessionModified(false)
        notice = reason
        service?.refresh()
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
        if pendingChange != nil || (sessionModified && restoreOnQuit) {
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
