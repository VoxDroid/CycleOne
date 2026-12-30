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

        lock.lock()
        XCTAssertTrue(lock.isLocked)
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
