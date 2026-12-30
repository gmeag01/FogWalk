import XCTest

@testable import UnlockReplay

final class ReplayTests: XCTestCase {
  private func fix(_ t: Int, _ x: Double, acc: Double = 8, mock: Bool = false) -> Event {
    .loc(Fix(t: t, lat: 37.5 + 50 / Cell.north, lng: 127 + x / Cell.east, acc: acc, mock: mock))
  }

  private func approach() -> Replay {
    var r = Replay()
    r.add(fix(0, 20))
    r.add(fix(5000, 25))
    r.add(fix(10000, 30))
    r.add(.step(14900, 7))
    r.add(fix(15000, 35))
    return r
  }

  func testDelayAndDeduplication() {
    var r = approach()
    XCTAssertEqual(r.pendingCount, 1)
    r.tick(74999)
    XCTAssertEqual(r.summary.unlocked, 0)
    r.tick(75000)
    XCTAssertEqual(r.summary.unlocked, 1)
    r.add(.step(79900, 6))
    r.add(fix(80000, 40))
    r.add(fix(85000, 45))
    XCTAssertEqual(r.finish().unlocked, 1)
  }

  func testVehicleCancelsPendingAndBlocksSlowRide() {
    for kind in [Activity.vehicle, .bike] {
      var r = approach()
      r.add(.act(16000, kind))
      XCTAssertEqual(r.pendingCount, 0)
      for i in 1...20 { r.add(fix(16000 + i * 5000, 35 + Double(i) * 5)) }
      XCTAssertEqual(r.finish(), Summary(unlocked: 0, passed: 1, modes: [.walking, .vehicle]))
    }
  }

  func testWalkAfterVehicleNeedsFreshEvidence() {
    var r = approach()
    r.add(.act(16000, .vehicle))
    r.add(.step(17000, 19))
    XCTAssertEqual(r.summary.modes.last, .vehicle)
    r.add(.step(18000, 1))
    XCTAssertEqual(r.summary.modes.last, .unknown)
    r.add(fix(25000, 50))
    r.add(fix(30000, 55))
    XCTAssertEqual(
      r.finish(), Summary(unlocked: 1, passed: 1, modes: [.walking, .vehicle, .unknown, .walking]))
  }

  func testNoStepsMockAndBadAccuracy() {
    for scenario in 0...2 {
      var r = Replay()
      for i in 0...30 {
        if scenario != 0 { r.add(.step(i * 5000, 7)) }
        r.add(fix(i * 5000, Double(i) * 5, acc: scenario == 1 ? 31 : 8, mock: scenario == 2))
      }
      XCTAssertEqual(r.finish().unlocked, 0)
    }
  }

  func testFastRideWithoutActivity() {
    var r = Replay()
    for i in 0...25 { r.add(fix(5000 * i, Double(i) * 50)) }
    XCTAssertEqual(r.summary.modes, [.vehicle])
    XCTAssertGreaterThan(r.summary.passed, 1)
    XCTAssertEqual(r.finish().unlocked, 0)
  }

  func testClockRestartDropsPending() {
    var r = approach()
    r.add(fix(0, 1000))
    r.tick(90000)
    XCTAssertEqual(r.finish().unlocked, 0)
  }

  func testReleaseDoesNotBridgeLastRide() {
    var r = Replay()
    r.add(.act(0, .vehicle))
    for i in 0...2 { r.add(fix(5000 * i, 50)) }
    r.add(.act(39000, .foot))
    r.add(.step(39400, 55))
    r.add(fix(39500, 110))
    XCTAssertEqual(r.summary.modes.last, .walking)
    XCTAssertEqual(r.finish().unlocked, 1)
  }

  func testStillAndJump() {
    var r = Replay()
    for i in 0...15 { r.add(fix(i * 5000, 30)) }
    XCTAssertEqual(r.summary.modes.last, .still)
    r.add(fix(76000, 3000))
    r.add(fix(77000, 3002))
    XCTAssertEqual(r.summary.modes.last, .still)
    r.add(fix(78000, 3004))
    XCTAssertEqual(r.summary.modes.last, .unknown)
    XCTAssertEqual(r.finish().unlocked, 0)
  }

  func testInvalidInputs() {
    for bad in ["", "{}", #"{"type":"step","t":0,"n":-1}"#, #"{"type":"act","t":0,"kind":"CAR"}"#] {
      XCTAssertThrowsError(try Event.read(bad))
    }
  }

  private func compare(_ file: URL) throws {
    let expected = file.deletingPathExtension().appendingPathExtension("expected.json")
    let answer = try JSONDecoder().decode(Summary.self, from: Data(contentsOf: expected))
    let events = try Event.read(String(contentsOf: file, encoding: .utf8))
    func run() -> Summary {
      var r = Replay()
      for event in events { r.add(event) }
      return r.finish()
    }
    let actual = run()
    XCTAssertEqual(actual, answer, file.lastPathComponent)
    XCTAssertEqual(run(), actual, file.lastPathComponent)
  }

  func testLocalFixture() throws {
    try compare(
      URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../Fixtures/walk.jsonl").standardizedFileURL)
  }

  func testSharedGoldens() throws {
    let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../app/test/unlock/traces").standardizedFileURL
    let files = try FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil
    )
    .filter { $0.pathExtension == "jsonl" }
    if files.isEmpty { throw XCTSkip("공통 JSONL 기록 미등록") }
    for file in files { try compare(file) }
  }
}
