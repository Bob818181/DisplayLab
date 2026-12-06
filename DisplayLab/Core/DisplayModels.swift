import CoreGraphics
import Foundation

/// IOKit display-mode flags (IOGraphicsTypes.h). Read-only use.
enum IOModeFlag {
    static let native: UInt32 = 0x0200_0000       // kDisplayModeNativeFlag
    static let defaultMode: UInt32 = 0x0000_0004  // kDisplayModeDefaultFlag
}

struct PixelSize: Hashable, CustomStringConvertible {
    var width: Int
    var height: Int

    var description: String { "\(width) × \(height)" }
    var area: Int { width * height }
    var aspect: Double { Double(width) / Double(max(height, 1)) }

    func halved() -> PixelSize { PixelSize(width: width / 2, height: height / 2) }
}

/// One display mode as reported by CoreGraphics (public API).
struct DisplayModeInfo: Identifiable, Hashable {
    /// Logical resolution, in points (what the desktop "looks like").
    let logical: PixelSize
    /// Framebuffer resolution, in pixels (what the GPU actually renders).
    let framebuffer: PixelSize
    let refreshRate: Double
    let ioModeID: Int32
    let ioFlags: UInt32
    let isUsableForDesktopGUI: Bool
    /// False for the current mode when CGDisplayCopyAllDisplayModes does not list it.
    var isListedBySystem = true

    init(mode: CGDisplayMode) {
        logical = PixelSize(width: mode.width, height: mode.height)
        framebuffer = PixelSize(width: mode.pixelWidth, height: mode.pixelHeight)
        refreshRate = mode.refreshRate
        ioModeID = mode.ioDisplayModeID
        ioFlags = mode.ioFlags
        isUsableForDesktopGUI = mode.isUsableForDesktopGUI()
    }

    /// Modes with the same geometry and refresh rate are shown once.
    var dedupeKey: String {
        "\(logical.width)x\(logical.height)@\(framebuffer.width)x\(framebuffer.height)@\(Int((refreshRate * 100).rounded()))"
    }

    var id: String { dedupeKey }

    var scale: Double { Double(framebuffer.width) / Double(max(logical.width, 1)) }
    var isHiDPI: Bool { scale >= 1.5 }
    var isNativeFlag: Bool { ioFlags & IOModeFlag.native != 0 }
    var isDefaultFlag: Bool { ioFlags & IOModeFlag.defaultMode != 0 }

    var refreshLabel: String {
        refreshRate > 0 ? String(format: "%.2f Hz", refreshRate) : "n/d"
    }

    var scaleLabel: String { String(format: "%.1f×", scale) }

    /// Larger logical size first, then higher refresh rate; usable modes win ties.
    static func preferredOrder(_ a: DisplayModeInfo, _ b: DisplayModeInfo) -> Bool {
        if a.logical.width != b.logical.width { return a.logical.width > b.logical.width }
        if a.logical.height != b.logical.height { return a.logical.height > b.logical.height }
        if a.framebuffer.width != b.framebuffer.width { return a.framebuffer.width > b.framebuffer.width }
        if a.refreshRate != b.refreshRate { return a.refreshRate > b.refreshRate }
        return a.isUsableForDesktopGUI && !b.isUsableForDesktopGUI
    }
}

enum NativeSource: String {
    case flag = "flag nativo IOKit"
    case largestTiming = "modalità 1× più grande (il flag EDID indica un'altra risoluzione)"
    case largestUnscaled = "stima: modalità 1× più grande"
    case unknown = "non determinabile"
}

struct DisplayInfo: Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let isBuiltin: Bool
    let isMain: Bool
    let vendorID: UInt32
    let modelID: UInt32
    let serialNumber: UInt32
    let physicalSizeMM: CGSize
    let bounds: CGRect
    let rotation: Double
    let isInMirrorSet: Bool
    let mirrorsDisplay: CGDirectDisplayID
    let current: DisplayModeInfo?
    let modes: [DisplayModeInfo]
    let native: PixelSize?
    let nativeSource: NativeSource
    /// Resolution flagged as native by the EDID, when it differs from the detected panel
    /// (e.g. an AV receiver that declares 1080p as preferred while passing 4K).
    let edidPreferred: PixelSize?
    let backingScale: Double
    let maxFramesPerSecond: Int
    let edrPotential: Double
    let colorSpaceName: String

    /// Identity used for the virtual display DisplayLab creates (Fase 4b).
    static let virtualVendorID: UInt32 = 0xD15B
    static let virtualProductID: UInt32 = 0x5120

    var isVirtual: Bool { vendorID == Self.virtualVendorID && modelID == Self.virtualProductID }

    var kindLabel: String { isVirtual ? "Virtuale (DisplayLab)" : (isBuiltin ? "Integrato" : "Esterno") }

    var mirrorDescription: String {
        if mirrorsDisplay != 0 { return "duplica il display \(mirrorsDisplay)" }
        return isInMirrorSet ? "sorgente di un mirroring" : "no"
    }

    var diagonalInches: Double? {
        let w = Double(physicalSizeMM.width), h = Double(physicalSizeMM.height)
        guard w > 0, h > 0 else { return nil }
        return (w * w + h * h).squareRoot() / 25.4
    }

    var ppi: Double? {
        guard let n = native, physicalSizeMM.width > 0 else { return nil }
        return Double(n.width) / (Double(physicalSizeMM.width) / 25.4)
    }

    var currentPipeline: RenderPipeline? {
        current.map { RenderPipeline(mode: $0, native: native) }
    }

    func isCurrent(_ mode: DisplayModeInfo) -> Bool {
        current?.dedupeKey == mode.dedupeKey
    }
}

/// Logical → framebuffer → physical panel, for one mode on one display.
struct RenderPipeline {
    let logical: PixelSize
    let framebuffer: PixelSize
    let physical: PixelSize?
    let isHiDPI: Bool

    init(mode: DisplayModeInfo, native: PixelSize?) {
        self.init(logical: mode.logical, framebuffer: mode.framebuffer, physical: native, isHiDPI: mode.isHiDPI)
    }

    init(logical: PixelSize, framebuffer: PixelSize, physical: PixelSize?, isHiDPI: Bool) {
        self.logical = logical
        self.framebuffer = framebuffer
        self.physical = physical
        self.isHiDPI = isHiDPI
    }

    var renderScale: Double { Double(framebuffer.width) / Double(max(logical.width, 1)) }

    var outputScale: Double? {
        physical.map { Double($0.width) / Double(max(framebuffer.width, 1)) }
    }

    var physicalPixelsPerPoint: Double? {
        physical.map { Double($0.width) / Double(max(logical.width, 1)) }
    }

    var isPixelExact: Bool { physical == framebuffer }

    /// Who resizes the framebuffer to the panel. Based on how macOS on Apple Silicon
    /// is known to behave; it is not reported by any public API, so it is labelled as such.
    var scalerDescription: String {
        guard let p = physical else { return "Risoluzione del pannello sconosciuta" }
        if framebuffer == p { return "Nessun ridimensionamento: 1 pixel del framebuffer = 1 pixel del pannello" }
        if isHiDPI {
            return "Il Mac ridimensiona il framebuffer a \(p) prima di inviarlo (comportamento atteso su Apple Silicon)"
        }
        return "Segnale probabilmente inviato a \(framebuffer): è la TV a ridimensionarlo a \(p)"
    }
}

struct DisplayEvent: Identifiable {
    let id = UUID()
    let date: Date
    let displayID: CGDirectDisplayID
    let summary: String
}
