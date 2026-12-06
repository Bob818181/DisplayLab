import AppKit
import CoreGraphics

/// Reads display information with public CoreGraphics / AppKit APIs only.
/// Nothing in this file changes any system setting.
enum DisplayInspector {
    static func onlineDisplays() -> [DisplayInfo] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        let screens = NSScreen.screens
        return ids.prefix(Int(count))
            .map { inspect($0, screens: screens) }
            .sorted { a, b in
                if a.isBuiltin != b.isBuiltin { return !a.isBuiltin }
                return a.id < b.id
            }
    }

    static func screen(for id: CGDirectDisplayID, in screens: [NSScreen]) -> NSScreen? {
        screens.first { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            return number?.uint32Value == id
        }
    }

    /// All modes, including the HiDPI ones macOS hides by default
    /// (kCGDisplayShowDuplicateLowResolutionModes).
    static func modes(for id: CGDirectDisplayID) -> [DisplayModeInfo] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        guard let raw = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] else { return [] }
        var seen = Set<String>()
        var result: [DisplayModeInfo] = []
        for mode in raw.map(DisplayModeInfo.init(mode:)).sorted(by: DisplayModeInfo.preferredOrder) {
            if seen.insert(mode.dedupeKey).inserted {
                result.append(mode)
            }
        }
        return result
    }

    static func nativeResolution(from modes: [DisplayModeInfo]) -> (PixelSize?, NativeSource) {
        let byArea: (DisplayModeInfo, DisplayModeInfo) -> Bool = { $0.framebuffer.area < $1.framebuffer.area }
        if let flagged = modes.filter({ $0.isNativeFlag }).max(by: byArea) {
            return (flagged.framebuffer, .flag)
        }
        if let largest = modes.filter({ abs($0.scale - 1) < 0.01 }).max(by: byArea) {
            return (largest.framebuffer, .largestUnscaled)
        }
        return (nil, .unknown)
    }

    static func inspect(_ id: CGDirectDisplayID, screens: [NSScreen]) -> DisplayInfo {
        let nsScreen = Self.screen(for: id, in: screens)
        let builtin = CGDisplayIsBuiltin(id) != 0
        let allModes = Self.modes(for: id)
        let currentMode = CGDisplayCopyDisplayMode(id).map(DisplayModeInfo.init(mode:))
        let (native, source) = Self.nativeResolution(from: allModes)

        return DisplayInfo(
            id: id,
            name: nsScreen?.localizedName ?? (builtin ? "Display integrato" : "Display esterno \(id)"),
            isBuiltin: builtin,
            isMain: CGDisplayIsMain(id) != 0,
            vendorID: CGDisplayVendorNumber(id),
            modelID: CGDisplayModelNumber(id),
            serialNumber: CGDisplaySerialNumber(id),
            physicalSizeMM: CGDisplayScreenSize(id),
            bounds: CGDisplayBounds(id),
            rotation: CGDisplayRotation(id),
            isInMirrorSet: CGDisplayIsInMirrorSet(id) != 0,
            mirrorsDisplay: CGDisplayMirrorsDisplay(id),
            current: currentMode,
            modes: allModes,
            native: native,
            nativeSource: source,
            backingScale: Double(nsScreen?.backingScaleFactor ?? 1),
            maxFramesPerSecond: nsScreen?.maximumFramesPerSecond ?? 0,
            edrPotential: Double(nsScreen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1),
            colorSpaceName: nsScreen?.colorSpace?.localizedName ?? "—"
        )
    }
}
