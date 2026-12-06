import Foundation

/// Information about the Mac DisplayLab is running on (read through sysctl, public API).
struct SystemInfo {
    let macOSMajor: Int
    let macOSVersion: String
    let macOSBuild: String
    let modelIdentifier: String
    let chip: String
    let memoryGB: Double

    static func current() -> SystemInfo {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return SystemInfo(
            macOSMajor: v.majorVersion,
            macOSVersion: "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)",
            macOSBuild: sysctlString("kern.osversion") ?? "?",
            modelIdentifier: sysctlString("hw.model") ?? "?",
            chip: sysctlString("machdep.cpu.brand_string") ?? "?",
            memoryGB: Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        )
    }

    var macOSName: String {
        switch macOSMajor {
        case 26: return "Tahoe"
        case 15: return "Sequoia"
        case 14: return "Sonoma"
        default: return "macOS \(macOSMajor)"
        }
    }

    var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    var isM1: Bool { chip.contains("M1") }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}
