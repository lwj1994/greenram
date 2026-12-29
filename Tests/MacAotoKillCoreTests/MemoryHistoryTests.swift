import Foundation
import XCTest
@testable import MacAotoKillCore

final class MemoryHistoryTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testKeepsOnlySamplesWithinDuration() {
        var history = MemoryHistory()
        history.record(snapshot(at: 0))
        history.record(snapshot(at: 60))
        history.record(snapshot(at: MemoryHistory.duration + 30))

        XCTAssertEqual(offsets(history), [60, MemoryHistory.duration + 30])
    }

    func testDropsLaterSamplesWhenClockMovesBack() {
        var history = MemoryHistory()
        history.record(snapshot(at: 0))
        history.record(snapshot(at: 120))
        history.record(snapshot(at: 60))

        XCTAssertEqual(offsets(history), [0, 60])
    }

    private func offsets(_ history: MemoryHistory) -> [TimeInterval] {
        history.samples.map { $0.capturedAt.timeIntervalSince(start) }
    }

    private func snapshot(at offset: TimeInterval) -> SystemMemorySnapshot {
        SystemMemorySnapshot(
            capturedAt: start.addingTimeInterval(offset),
            totalPhysicalBytes: 1_000,
            usedPhysicalBytes: 500,
            freePhysicalBytes: 500,
            swapTotalBytes: 0,
            swapUsedBytes: 0,
            swapAvailableBytes: 0
        )
    }
}
