import Darwin
import Foundation
import MacAotoKillCore

/// 概览顶部展示的机器信息。
enum MachineInfo {
    /// 例如「M4 Pro」「Intel Core i7-9750H」。
    static let chip: String? = {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else { return nil }
        let name = String(cString: buffer)
            .replacingOccurrences(of: #"^Apple |\((R|TM)\)| CPU.*$"#, with: "", options: .regularExpression)
        return name.isEmpty ? nil : name
    }()

    static let osVersion: String = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion > 0 ? ".\(version.patchVersion)" : ""
        return "macOS \(version.majorVersion).\(version.minorVersion)\(patch)"
    }()

    /// 开机至今的时长，含睡眠时间。
    static func uptime(now: Date, localizer: Localizer) -> String? {
        var bootTime = timeval()
        var size = MemoryLayout<timeval>.stride
        guard sysctlbyname("kern.boottime", &bootTime, &size, nil, 0) == 0, bootTime.tv_sec > 0 else { return nil }

        var calendar = Calendar.current
        calendar.locale = Locale(identifier: localizer.language.localeIdentifier)
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter.string(from: now.timeIntervalSince1970 - TimeInterval(bootTime.tv_sec))
    }
}
