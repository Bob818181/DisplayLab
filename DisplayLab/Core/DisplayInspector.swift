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

    /// The panel resolution. Built-in displays: the IOKit native flag.
    /// External displays: the largest 1× timing (current mode included) when it is larger than
    /// the flagged one, because AV receivers often flag 1080p while carrying 4K.
    static func nativeResolution(from modes: [DisplayModeInfo], current: DisplayModeInfo?,
                                 isBuiltin: Bool, mirrorsAnother: Bool) -> (PixelSize?, NativeSource, PixelSize?) {
        let byArea: (DisplayModeInfo, DisplayModeInfo) -> Bool = { $0.framebuffer.area < $1.framebuffer.area }
        let flagged = modes.filter { $0.isNativeFlag }.max(by: byArea)?.framebuffer
        var unscaled = modes.filter { abs($0.scale - 1) < 0.01 }
        if let current, !mirrorsAnother, abs(current.scale - 1) < 0.01 {
            unscaled.append(current)
        }
        let largest = unscaled.max(by: byArea)?.framebuffer

        if let flagged {
            if !isBuiltin, let largest, largest.area > flagged.area {
                return (largest, .largestTiming, flagged)
            }
            return (flagged, .flag, nil)
        }
        if let largest { return (largest, .largestUnscaled, nil) }
        return (nil, .unknown, nil)
    }

    /// The live CGDisplayMode matching a mode shown in the UI, only if the system lists it as usable.
    static func systemMode(matching mode: DisplayModeInfo, display id: CGDirectDisplayID) -> CGDisplayMode? {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        guard let raw = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] else { return nil }
        return raw.first { candidate in
            candidate.isUsableForDesktopGUI() && DisplayModeInfo(mode: candidate).dedupeKey == mode.dedupeKey
        }
    }

    static func inspect(_ id: CGDirectDisplayID, screens: [NSScreen]) -> DisplayInfo {
        let nsScreen = Self.screen(for: id, in: screens)
        let builtin = CGDisplayIsBuiltin(id) != 0
        var allModes = Self.modes(for: id)
        let currentMode = CGDisplayCopyDisplayMode(id).map(DisplayModeInfo.init(mode:))
        let mirrorsAnother = CGDisplayMirrorsDisplay(id) != 0
        let (native, source, edidPreferred) = Self.nativeResolution(from: allModes, current: currentMode,
                                                                    isBuiltin: builtin, mirrorsAnother: mirrorsAnother)
        if var current = currentMode, !mirrorsAnother,
           !allModes.contains(where: { $0.dedupeKey == current.dedupeKey }) {
            current.isListedBySystem = false
            allModes.insert(current, at: 0)
        }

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
            edidPreferred: edidPreferred,
            backingScale: Double(nsScreen?.backingScaleFactor ?? 1),
            maxFramesPerSecond: nsScreen?.maximumFramesPerSecond ?? 0,
            edrPotential: Double(nsScreen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1),
            colorSpaceName: nsScreen?.colorSpace?.localizedName ?? "—"
        )
    }
}
