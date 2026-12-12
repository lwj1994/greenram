import Dispatch
import XCTest
@testable import MacAotoKillCore

final class MemoryPressureWatcherTests: XCTestCase {
    func testCoalescedCriticalAndNormalHonorsRecovery() {
        // critical 后恢复 normal、两个标志被合并时，不能报告 critical 把 gate 粘住。
        let level = MemoryPressureWatcher.resolveLevel(
            eventData: [.critical, .normal],
            currentLevel: .normal
        )
        XCTAssertEqual(level, .normal)
    }

    func testCoalescedEventsReconcileWithCurrentCritical() {
        let level = MemoryPressureWatcher.resolveLevel(
            eventData: [.normal, .warning, .critical],
            currentLevel: .critical
        )
        XCTAssertEqual(level, .critical)
    }

    func testCoalescedEventsWithoutCurrentLevelPreferRecovery() {
        XCTAssertEqual(
            MemoryPressureWatcher.resolveLevel(eventData: [.critical, .normal], currentLevel: nil),
            .normal
        )
        XCTAssertEqual(
            MemoryPressureWatcher.resolveLevel(eventData: [.critical, .warning], currentLevel: nil),
            .warning
        )
    }

    func testSingleEventWithoutCurrentLevelReportsThatLevel() {
        XCTAssertEqual(
            MemoryPressureWatcher.resolveLevel(eventData: [.critical], currentLevel: nil),
            .critical
        )
        XCTAssertEqual(
            MemoryPressureWatcher.resolveLevel(eventData: [.warning], currentLevel: nil),
            .warning
        )
        XCTAssertEqual(
            MemoryPressureWatcher.resolveLevel(eventData: [.normal], currentLevel: nil),
            .normal
        )
    }

    func testEmptyEventWithoutCurrentLevelReportsNothing() {
        XCTAssertNil(
            MemoryPressureWatcher.resolveLevel(eventData: [], currentLevel: nil)
        )
    }
}
