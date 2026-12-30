//
//  AppLock.swift
//  CycleOne
//

import Combine
import LocalAuthentication

/// The part of `LAContext` the lock uses.
protocol DeviceOwnerAuthenticating {
    func canEvaluatePolicy(_ policy: LAPolicy, error: NSErrorPointer) -> Bool
    func evaluatePolicy(_ policy: LAPolicy, localizedReason: String) async throws -> Bool
}

extension LAContext: DeviceOwnerAuthenticating {}

/// Asks for Face ID, Touch ID or the device passcode before showing any data.
final class AppLock: ObservableObject {
    @Published private(set) var isLocked: Bool
    private let makeContext: () -> DeviceOwnerAuthenticating

    init(isLocked: Bool, makeContext: @escaping () -> DeviceOwnerAuthenticating = { LAContext() }) {
        self.isLocked = isLocked
        self.makeContext = makeContext
    }

    /// False when the phone has no passcode, since there would be nothing to unlock with.
    var isAvailable: Bool {
        makeContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func lock() {
        isLocked = true
    }

    func unlock() async {
        // Someone who removes their passcode must still be able to reach their own data.
        guard isAvailable else {
            isLocked = false
            return
        }
        let isOwner = try? await makeContext().evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: L10n.string("lock.reason")
        )
        if isOwner == true {
            isLocked = false
        }
    }
}
