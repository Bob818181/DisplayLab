import Foundation

enum LabPreset: String, CaseIterable, Identifiable {
    case native
    case standardHiDPI
    case hiDPI2x
    case simulation5K
    case customHiDPI

    var id: String { rawValue }

    var title: String {
        switch self {
        case .native: return "Native Resolution"
        case .standardHiDPI: return "Standard HiDPI"
        case .hiDPI2x: return "HiDPI 2×"
        case .simulation5K: return "Retina 5K Simulation"
        case .customHiDPI: return "Custom HiDPI"
        }
    }

    var symbol: String {
        switch self {
        case .native: return "square.grid.4x3.fill"
        case .standardHiDPI: return "checkmark.seal"
        case .hiDPI2x: return "square.grid.2x2"
        case .simulation5K: return "sparkles.tv"
        case .customHiDPI: return "slider.horizontal.3"
        }
    }

    var summary: String {
        switch self {
        case .native:
            return "Ogni punto corrisponde a un pixel del pannello. Massimo spazio di lavoro, testo piccolo, nessun HiDPI."
        case .standardHiDPI:
            return "La modalità HiDPI che macOS sceglie come predefinita per questo display."
        case .hiDPI2x:
            return "Risoluzione logica pari a metà della nativa: il framebuffer coincide con il pannello, pixel per pixel."
        case .simulation5K:
            return "Logica 2560 × 1440, rendering a 5120 × 2880, poi ridotto alla nativa del pannello. È supersampling: non equivale a un pannello 5K."
        case .customHiDPI:
            return "Risoluzioni HiDPI arbitrarie. Su Apple Silicon richiedono un display virtuale (API privata CGVirtualDisplay)."
        }
    }
}

enum PresetStatus {
    case available
    case notOffered
    case needsVirtualDisplay
    case virtualDisplay
    case unknown

    var label: String {
        switch self {
        case .available: return "Offerta da macOS"
        case .notOffered: return "Non offerta da macOS"
        case .needsVirtualDisplay: return "Richiede API privata"
        case .virtualDisplay: return "Possibile con display virtuale"
        case .unknown: return "Non determinabile"
        }
    }

    var symbol: String {
        switch self {
        case .available: return "checkmark.circle.fill"
        case .notOffered: return "xmark.circle.fill"
        case .needsVirtualDisplay: return "exclamationmark.triangle.fill"
        case .virtualDisplay: return "flask.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }
}

struct PresetEvaluation: Identifiable {
    let preset: LabPreset
    let status: PresetStatus
    let mode: DisplayModeInfo?
    let note: String
    /// For presets obtained through a virtual display: the planned pipeline.
    var plannedPipeline: RenderPipeline? = nil

    var id: String { preset.id }
}

/// Decides which of the lab presets macOS really offers for a display.
/// Only modes returned by CGDisplayCopyAllDisplayModes and usable for the desktop GUI count.
enum RetinaLab {
    static let target5KLogical = PixelSize(width: 2560, height: 1440)
    static let target5KFramebuffer = PixelSize(width: 5120, height: 2880)

    static func evaluateAll(display: DisplayInfo, virtualDisplayAPIPresent: Bool) -> [PresetEvaluation] {
        LabPreset.allCases.map { evaluate($0, display: display, virtualDisplayAPIPresent: virtualDisplayAPIPresent) }
    }

    /// Among equivalent modes, the usable one with the highest refresh rate.
    static func best(_ modes: [DisplayModeInfo]) -> DisplayModeInfo? {
        modes.filter(\.isUsableForDesktopGUI).max { $0.refreshRate < $1.refreshRate }
    }

    static func evaluate(_ preset: LabPreset, display d: DisplayInfo, virtualDisplayAPIPresent: Bool) -> PresetEvaluation {
        switch preset {
        case .native:
            guard let n = d.native else {
                return PresetEvaluation(preset: preset, status: .unknown, mode: nil,
                                        note: "macOS non indica la risoluzione nativa di questo display.")
            }
            if let m = best(d.modes.filter { $0.framebuffer == n && abs($0.scale - 1) < 0.01 }) {
                return PresetEvaluation(preset: preset, status: .available, mode: m,
                                        note: "Spazio di lavoro \(n), 1 punto = 1 pixel fisico.")
            }
            return PresetEvaluation(preset: preset, status: .notOffered, mode: nil,
                                    note: "Nessuna modalità 1× a \(n) disponibile per il desktop.")

        case .standardHiDPI:
            if let m = best(d.modes.filter { $0.isDefaultFlag && $0.isHiDPI }) {
                return PresetEvaluation(preset: preset, status: .available, mode: m,
                                        note: "Predefinita di macOS: aspetto di \(m.logical).")
            }
            return PresetEvaluation(preset: preset, status: .notOffered, mode: nil,
                                    note: "macOS non segnala una modalità HiDPI predefinita per questo display.")

        case .hiDPI2x:
            guard let n = d.native else {
                return PresetEvaluation(preset: preset, status: .unknown, mode: nil,
                                        note: "Serve la risoluzione nativa per individuare il 2× esatto.")
            }
            let half = n.halved()
            if let m = best(d.modes.filter { $0.isHiDPI && $0.framebuffer == n && $0.logical == half }) {
                return PresetEvaluation(preset: preset, status: .available, mode: m,
                                        note: "Aspetto di \(half): ogni punto usa 2 × 2 pixel fisici, senza ridimensionamento.")
            }
            return PresetEvaluation(preset: preset, status: .notOffered, mode: nil,
                                    note: "macOS non offre \(half) HiDPI su questo display.")

        case .simulation5K:
            if let m = best(d.modes.filter { $0.logical == target5KLogical && $0.framebuffer == target5KFramebuffer }) {
                let ratio = d.native.map { String(format: "%.2f", Double($0.width) / 2560) } ?? "?"
                return PresetEvaluation(preset: preset, status: .available, mode: m,
                                        note: "Fattibile con API pubbliche. Densità reale: \(ratio) pixel fisici per punto (un vero pannello 5K ne avrebbe 2).")
            }
            if !d.isBuiltin && !d.isVirtual {
                var reason = "macOS non elenca 2560 × 1440 → 5120 × 2880 per questo display."
                if let preferred = d.edidPreferred {
                    reason = "Il collegamento porta \(d.native?.description ?? "il 4K"), ma l'EDID dichiara \(preferred) come risoluzione preferita, quindi macOS non genera 2560 × 1440 HiDPI."
                } else if let n = d.native, n.width < 3840 {
                    reason = "Su un pannello \(n) macOS non la offre."
                }
                guard virtualDisplayAPIPresent else {
                    return PresetEvaluation(preset: preset, status: .needsVirtualDisplay, mode: nil,
                                            note: reason + " L'API privata CGVirtualDisplay non è disponibile su questo macOS.")
                }
                var evaluation = PresetEvaluation(
                    preset: preset, status: .virtualDisplay, mode: nil,
                    note: reason + " Sperimentale: DisplayLab crea un display virtuale 5120 × 2880 HiDPI (API privata) e lo duplica sulla TV. Resta attivo solo finché DisplayLab è aperta.")
                evaluation.plannedPipeline = RenderPipeline(logical: target5KLogical, framebuffer: target5KFramebuffer,
                                                            physical: d.native, isHiDPI: true)
                return evaluation
            }
            return PresetEvaluation(preset: preset, status: .notOffered, mode: nil,
                                    note: "macOS non elenca 2560 × 1440 → 5120 × 2880 per questo display.")

        case .customHiDPI:
            let api = virtualDisplayAPIPresent ? "presente" : "assente"
            return PresetEvaluation(preset: preset, status: .needsVirtualDisplay, mode: nil,
                                    note: "Classe CGVirtualDisplay \(api) su questo macOS. Sarà valutata dopo i test sulle modalità di sistema.")
        }
    }
}
