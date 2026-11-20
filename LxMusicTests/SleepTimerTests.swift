import XCTest
@testable import LxMusic

@MainActor
final class SleepTimerTests: XCTestCase {
  func testStartTracksRemainingTime() {
    let clock = Clock()
    let timer = SleepTimer(now: { clock.date })

    timer.start(minutes: 10)

    XCTAssertTrue(timer.isActive)
    XCTAssertEqual(timer.remaining ?? 0, 600, accuracy: 1)
    XCTAssertEqual(timer.remainingText, "10:00")
  }

  func testTickPausesAndClearsTimerWhenTimeArrives() {
    let clock = Clock()
    let timer = SleepTimer(now: { clock.date })
    var fired = 0
    timer.onFire = { fired += 1 }

    timer.start(minutes: 1)
    clock.date.addTimeInterval(59)
    timer.tick()
    XCTAssertEqual(fired, 0)
    XCTAssertEqual(timer.remaining ?? 0, 1, accuracy: 0.001)

    clock.date.addTimeInterval(1)
    timer.tick()
    XCTAssertEqual(fired, 1)
    XCTAssertFalse(timer.isActive)
    XCTAssertNil(timer.endDate)
  }

  func testCancelStopsTimer() {
    let clock = Clock()
    let timer = SleepTimer(now: { clock.date })
    var fired = 0
    timer.onFire = { fired += 1 }

    timer.start(minutes: 5)
    timer.cancel()
    clock.date.addTimeInterval(600)
    timer.tick()

    XCTAssertEqual(fired, 0)
    XCTAssertFalse(timer.isActive)
  }
}

private final class Clock {
  var date = Date(timeIntervalSince1970: 1_700_000_000)
}
