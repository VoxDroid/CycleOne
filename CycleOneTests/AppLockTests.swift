//
//  AppLockTests.swift
//  CycleOneTests
//

@testable import CycleOne
import LocalAuthentication
import XCTest

@MainActor
final class AppLockTests: XCTestCase {
    private final class FakeOwner: DeviceOwnerAuthenticating {
        var hasPasscode = true
        var answer: Result<Bool, Error> = .success(true)

        func canEvaluatePolicy(_ policy: LAPolicy, error: NSErrorPointer) -> Bool {
            hasPasscode
        }

        func evaluatePolicy(_ policy: LAPolicy, localizedReason: String) async throws -> Bool {
            try answer.get()
        }
    }

    func testOnlyTheOwnerGetsIn() async {
        let owner = FakeOwner()
        let lock = AppLock(isLocked: true) { owner }
        XCTAssertTrue(lock.isAvailable)

        owner.answer = .success(false)
        await lock.unlock()
        XCTAssertTrue(lock.isLocked)

        owner.answer = .failure(LAError(.userCancel))
        await lock.unlock()
        XCTAssertTrue(lock.isLocked)

        owner.answer = .success(true)
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)

        XCTAssertTrue(lock.wasOpened)

        lock.lock()
        XCTAssertTrue(lock.isLocked)
        XCTAssertTrue(lock.wasOpened, "What was on screen stays there, under the cover")
    }

    /// iOS refuses to ask in the background, and asking again after a cancel would trap someone who wants to leave.
    func testItAsksOncePerVisit() async {
        let owner = FakeOwner()
        let lock = AppLock(isLocked: true) { owner }
        XCTAssertFalse(lock.wasOpened)
        owner.answer = .failure(LAError(.userCancel))
        await lock.askOnce()
        owner.answer = .success(true)
        await lock.askOnce()
        XCTAssertTrue(lock.isLocked, "It must not ask a second time by itself")
        lock.lock()
        await lock.askOnce()
        XCTAssertFalse(lock.isLocked)
        await lock.askOnce()
        XCTAssertFalse(lock.isLocked)
    }

    func testNobodyIsLockedOutByRemovingThePasscode() async {
        let owner = FakeOwner()
        owner.hasPasscode = false
        let lock = AppLock(isLocked: true) { owner }
        XCTAssertFalse(lock.isAvailable)
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)
    }
}
