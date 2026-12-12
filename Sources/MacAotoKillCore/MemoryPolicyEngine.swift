import Darwin
import Foundation

/// App 属于哪组清理规则。
public enum CleanupRuleGroup: Equatable, Hashable {
    case autoQuit
    case ordinary
}

/// App 符合清理条件的原因。多个 gate 同时满足时按 App 级优先于系统级报告，
/// 因为 App 级上限是用户针对这个 App 单独配置的，更能解释为什么是它。
public enum CleanupTrigger: Equatable, Hashable {
    case autoQuitRule
    case appMemory(limitBytes: UInt64)
    case memoryPressure
    case systemMemory
}

/// App 不符合清理条件的原因。
public enum CleanupExclusion: Equatable, Hashable {
    case ownApplication
    case whitelisted
    case frontmost
    case backgroundTime(required: TimeInterval, actual: TimeInterval)
    case memoryGateNotReached
}

/// 一次清理判断的完整结果：规则组、非前台时长、触发原因或排除原因。
public struct CleanupDecision: Equatable, Hashable {
    public let ruleGroup: CleanupRuleGroup
    public let backgroundDuration: TimeInterval
    public let backgroundThreshold: TimeInterval
    public let trigger: CleanupTrigger?
    public let exclusion: CleanupExclusion?

    public var isEligible: Bool { exclusion == nil && trigger != nil }

    /// 界面展示用的粗粒度状态，与 decision 共用同一套判断，避免两处口径漂移。
    public var status: AppCleanupStatus {
        switch exclusion {
        case .ownApplication, .whitelisted:
            return .protected
        case .frontmost:
            return .foreground
        case .backgroundTime, .memoryGateNotReached:
            return .waiting
        case nil:
            return .cleanable
        }
    }
}

public struct MemoryPolicyConfiguration: Equatable {
    public var autoReleaseEnabled: Bool
    public var minimumBackgroundDuration: TimeInterval
    public var minimumBackgroundDurationsByBundleID: [String: TimeInterval]
    public var autoQuitBundleIDs: Set<String>
    public var memoryLimitsByBundleID: [String: UInt64]
    public var isMemoryLimitExceeded: Bool
    /// macOS 报告内存压力 critical。它与 RAM / Swap 阈值是两个独立的系统级 gate；
    /// warning 不开 gate，避免架空用户配置的阈值。
    public var isMemoryPressureCritical: Bool
    public var maxAppsPerSweep: Int
    public var forceTerminateImmediately: Bool

    public init(
        autoReleaseEnabled: Bool = true,
        minimumBackgroundDuration: TimeInterval = MemoryPolicyDefaults.minimumBackgroundDuration,
        minimumBackgroundDurationsByBundleID: [String: TimeInterval] = [:],
        autoQuitBundleIDs: Set<String> = [],
        memoryLimitsByBundleID: [String: UInt64] = [:],
        isMemoryLimitExceeded: Bool = false,
        isMemoryPressureCritical: Bool = false,
        maxAppsPerSweep: Int = 3,
        forceTerminateImmediately: Bool = true
    ) {
        self.autoReleaseEnabled = autoReleaseEnabled
        self.minimumBackgroundDuration = minimumBackgroundDuration
        self.minimumBackgroundDurationsByBundleID = minimumBackgroundDurationsByBundleID
        self.autoQuitBundleIDs = autoQuitBundleIDs
        self.memoryLimitsByBundleID = memoryLimitsByBundleID
        self.isMemoryLimitExceeded = isMemoryLimitExceeded
        self.isMemoryPressureCritical = isMemoryPressureCritical
        self.maxAppsPerSweep = maxAppsPerSweep
        self.forceTerminateImmediately = forceTerminateImmediately
    }

    public func customBackgroundDuration(for bundleID: String) -> TimeInterval? {
        minimumBackgroundDurationsByBundleID[bundleID]
    }

    public func backgroundDurationThreshold(for bundleID: String) -> TimeInterval {
        return customBackgroundDuration(for: bundleID) ?? minimumBackgroundDuration
    }

    public func isAutoQuitApp(_ bundleID: String) -> Bool {
        autoQuitBundleIDs.contains(bundleID)
    }

    public func memoryLimit(for bundleID: String) -> UInt64? {
        memoryLimitsByBundleID[bundleID]
    }

    public func isAppMemoryLimitExceeded(_ app: AppRuntimeState) -> Bool {
        guard let limit = memoryLimit(for: app.bundleID) else { return false }
        return app.memoryBytes >= limit
    }
}

/// App 在清理规则下的当前状态，用于界面展示。
public enum AppCleanupStatus: Hashable {
    /// 白名单 App 或 GreenRAM 自己，永不清理。
    case protected
    /// 当前前台 App。
    case foreground
    /// 已满足清理条件。
    case cleanable
    /// 尚未满足清理条件。
    case waiting
}

public final class MemoryPolicyEngine {
    public var configuration: MemoryPolicyConfiguration
    private weak var terminator: AppTerminating?
    private weak var logger: EventLogging?
    private struct QuitRequestRecord {
        let date: Date
        let succeeded: Bool
        let consecutiveFailures: Int
    }

    private var quitRequestRecordsByBundleID: [String: QuitRequestRecord] = [:]
    private let duplicateQuitCooldown: TimeInterval = 10 * 60
    private let initialFailureRetryDelay: TimeInterval = 60
    private let localizerProvider: () -> Localizer

    public init(
        configuration: MemoryPolicyConfiguration = MemoryPolicyConfiguration(),
        terminator: AppTerminating?,
        logger: EventLogging?,
        localizerProvider: @escaping () -> Localizer = { Localizer() }
    ) {
        self.configuration = configuration
        self.terminator = terminator
        self.logger = logger
        self.localizerProvider = localizerProvider
    }

    public func handleAutomaticRelease(
        states: [AppRuntimeState],
        now: Date = Date()
    ) {
        handleRelease(states: states, now: now, respectsAutoReleaseSetting: true)
    }

    public func handleManualRelease(
        states: [AppRuntimeState],
        now: Date = Date()
    ) {
        handleRelease(states: states, now: now, respectsAutoReleaseSetting: false)
    }

    private func handleRelease(
        states: [AppRuntimeState],
        now: Date,
        respectsAutoReleaseSetting: Bool
    ) {
        guard !respectsAutoReleaseSetting || configuration.autoReleaseEnabled else {
            logger?.append(localizerProvider().t("event.autoReleaseDisabledIgnored"))
            return
        }

        let targets = candidates(for: states, now: now)
            .filter { !isInQuitCooldown(for: $0.bundleID, now: now) }
            .prefix(configuration.maxAppsPerSweep)

        guard !targets.isEmpty else {
            logger?.append(localizerProvider().t("event.noEligibleApps"))
            return
        }

        for app in targets {
            let didSubmit: Bool
            if configuration.forceTerminateImmediately {
                didSubmit = terminator?.forceQuit(app) ?? false
            } else {
                didSubmit = terminator?.requestQuit(app, forceIfNeeded: false) ?? false
            }
            // 成功才进 10 分钟冷却；失败按 60 秒起指数退避重试，
            // 避免每轮 sweep 都重试同一个失败请求并刷事件日志。
            let failures = didSubmit
                ? 0
                : (quitRequestRecordsByBundleID[app.bundleID]?.consecutiveFailures ?? 0) + 1
            quitRequestRecordsByBundleID[app.bundleID] = QuitRequestRecord(
                date: now,
                succeeded: didSubmit,
                consecutiveFailures: failures
            )
        }
    }

    public func candidates(
        for states: [AppRuntimeState],
        now: Date = Date()
    ) -> [AppRuntimeState] {
        states
            .filter { shouldTerminate($0, now: now) }
            .sorted { lhs, rhs in
                let lhsDuration = lhs.backgroundDuration(now: now)
                let rhsDuration = rhs.backgroundDuration(now: now)
                if lhsDuration == rhsDuration {
                    return lhs.memoryBytes > rhs.memoryBytes
                }
                return lhsDuration > rhsDuration
            }
    }

    public func shouldTerminate(_ app: AppRuntimeState, now: Date = Date()) -> Bool {
        decision(for: app, now: now).isEligible
    }

    public func decision(for app: AppRuntimeState, now: Date = Date()) -> CleanupDecision {
        let isAutoQuitApp = configuration.isAutoQuitApp(app.bundleID)
        let group: CleanupRuleGroup = isAutoQuitApp ? .autoQuit : .ordinary
        let threshold = configuration.backgroundDurationThreshold(for: app.bundleID)
        let duration = app.backgroundDuration(now: now)

        func excluded(_ exclusion: CleanupExclusion) -> CleanupDecision {
            CleanupDecision(
                ruleGroup: group,
                backgroundDuration: duration,
                backgroundThreshold: threshold,
                trigger: nil,
                exclusion: exclusion
            )
        }

        guard app.pid != ProcessInfo.processInfo.processIdentifier,
              !AppIdentity.isOwnBundleIdentifier(app.bundleID) else {
            return excluded(.ownApplication)
        }
        guard !app.isWhitelisted else { return excluded(.whitelisted) }
        guard !app.isFrontmost else { return excluded(.frontmost) }
        guard duration >= threshold else {
            return excluded(.backgroundTime(required: threshold, actual: duration))
        }

        let trigger: CleanupTrigger
        if isAutoQuitApp {
            trigger = .autoQuitRule
        } else if configuration.isAppMemoryLimitExceeded(app),
                  let limit = configuration.memoryLimit(for: app.bundleID) {
            trigger = .appMemory(limitBytes: limit)
        } else if configuration.isMemoryPressureCritical {
            trigger = .memoryPressure
        } else if configuration.isMemoryLimitExceeded {
            trigger = .systemMemory
        } else {
            return excluded(.memoryGateNotReached)
        }

        return CleanupDecision(
            ruleGroup: group,
            backgroundDuration: duration,
            backgroundThreshold: threshold,
            trigger: trigger,
            exclusion: nil
        )
    }

    public func cleanupStatus(_ app: AppRuntimeState, now: Date = Date()) -> AppCleanupStatus {
        decision(for: app, now: now).status
    }

    public func score(_ app: AppRuntimeState, now: Date = Date()) -> Double {
        app.backgroundDuration(now: now)
    }

    private func isInQuitCooldown(for bundleID: String, now: Date) -> Bool {
        guard let record = quitRequestRecordsByBundleID[bundleID] else { return false }
        let cooldown: TimeInterval
        if record.succeeded {
            cooldown = duplicateQuitCooldown
        } else {
            // 60、120、240、480 秒……封顶在成功冷却的 10 分钟。
            let backoff = initialFailureRetryDelay * pow(2, Double(max(record.consecutiveFailures - 1, 0)))
            cooldown = min(backoff, duplicateQuitCooldown)
        }
        return now.timeIntervalSince(record.date) < cooldown
    }
}
