//
//  BackupTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class BackupServiceTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    private func fill() throws -> (symptom: SymptomType, pill: MedicationItem) {
        world.logPeriods(startingDaysAgo: [98, 58, 30, 2])
        try world.store.setExcluded(true, cycle: XCTUnwrap(world.store.cycles.first))
        let symptom = try XCTUnwrap(world.store.addSymptom(named: "Itchy ears", category: .physical))
        world.log(daysAgo: 1) { entry in
            entry.symptoms = [symptom.id, "acne"]
            entry.mood = .calm
            entry.energy = .high
            entry.pain = 3
            entry.temperature = 36.7
            entry.cervicalFluid = .sticky
            entry.ovulationTest = .positive
            entry.intimacy = .unprotected
            entry.sleepHours = 8
            entry.notes = "日本語もOK"
        }
        let pill = MedicationItem(id: UUID(), name: "Iron", detail: "65 mg", hour: 6, minute: 5, isReminderOn: false)
        world.store.saveMedication(pill)
        world.store.toggleTaken(pill, on: today - 1)
        return (symptom, pill)
    }

    func testABackupBringsEverythingBackOnAnotherPhone() throws {
        let made = try fill()
        let backup = world.store.makeBackup()
        let sealed = try BackupService.seal(backup, password: "correct horse", iterations: 1000)

        let other = TestWorld()
        other.log(daysAgo: 5) { $0.notes = "only here" }
        other.log(daysAgo: 1) { $0.notes = "older version of this day" }
        try other.store.restore(BackupService.open(sealed, password: "correct horse"))

        for (day, entry) in world.store.entries {
            XCTAssertEqual(other.store.entries[day], entry)
        }
        XCTAssertEqual(other.store.entry(on: today - 5).notes, "only here")
        XCTAssertEqual(other.store.symptom(id: made.symptom.id), made.symptom)
        XCTAssertEqual(other.store.medications, [made.pill])
        XCTAssertEqual(other.store.doses, [today - 1: [made.pill.id]])
        XCTAssertEqual(other.store.cycles.map(\.isExcluded), [true, false, false, false])

        // Restoring the same file again changes nothing.
        try other.store.restore(BackupService.open(sealed, password: "correct horse"))
        XCTAssertEqual(other.store.symptomTypes.filter(\.isCustom).count, 1)
        XCTAssertEqual(other.store.medications.count, 1)
    }

    func testTheFileGivesNothingAwayWithoutThePassword() throws {
        _ = try fill()
        let sealed = try BackupService.seal(world.store.makeBackup(), password: "secret1", iterations: 1000)
        let readable = String(bytes: sealed, encoding: .utf8) ?? ""
        XCTAssertFalse(readable.contains("Iron"))
        XCTAssertFalse(readable.contains("2026"))
        XCTAssertThrowsError(try BackupService.open(sealed, password: "secret2")) {
            XCTAssertEqual($0 as? BackupError, .wrongPassword)
        }
    }

    func testTheSamePasswordNeverMakesTheSameFile() throws {
        let one = try BackupService.seal(Backup(), password: "secret1", iterations: 1000)
        let two = try BackupService.seal(Backup(), password: "secret1", iterations: 1000)
        XCTAssertNotEqual(one, two)
    }

    func testAnAccentTypedDifferentlyStillOpens() throws {
        let sealed = try BackupService.seal(Backup(), password: "caf\u{E9}12", iterations: 1000)
        XCTAssertEqual(try BackupService.open(sealed, password: "cafe\u{301}12"), Backup())
    }

    private func edited(_ change: (inout [String: Any]) -> Void) throws -> Data {
        let sealed = try BackupService.seal(Backup(), password: "secret1", iterations: 1000)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: sealed) as? [String: Any])
        change(&fields)
        return try JSONSerialization.data(withJSONObject: fields)
    }

    private func error(opening data: Data) -> BackupError? {
        do {
            _ = try BackupService.open(data, password: "secret1")
            return nil
        } catch {
            return error as? BackupError
        }
    }

    func testFilesThatAreNotBackups() throws {
        XCTAssertEqual(error(opening: Data("hello".utf8)), .notABackup)
        XCTAssertEqual(try error(opening: edited { $0["format"] = "something-else" }), .notABackup)
        XCTAssertEqual(try error(opening: edited { $0["iterations"] = 0 }), .notABackup)
        XCTAssertEqual(try error(opening: edited { $0["version"] = 2 }), .newerVersion)
        XCTAssertEqual(try error(opening: edited { $0["sealed"] = Data("short".utf8).base64EncodedString() }),
                       .wrongPassword)
        XCTAssertNil(try error(opening: edited { _ in }))
        // The right password on something that isn't a log.
        XCTAssertEqual(
            try error(opening: BackupService.sealData(Data("{}".utf8), password: "secret1", iterations: 1000)),
            .notABackup
        )
    }

    /// Two backups of the same log should hold the same things in the same order.
    func testABackupIsInOrder() {
        for name in ["Zinging", "Cold feet", "Itchy ears"] {
            world.store.addSymptom(named: name, category: .physical)
        }
        let pills = ["Iron", "Zinc"].map { MedicationItem(id: UUID(), name: $0) }
        for pill in pills {
            world.store.saveMedication(pill)
            world.store.toggleTaken(pill, on: today)
            world.store.toggleTaken(pill, on: today - 1)
        }
        let backup = world.store.makeBackup()
        XCTAssertEqual(backup.customSymptoms.map(\.name), ["Cold feet", "Itchy ears", "Zinging"])
        XCTAssertEqual(backup.doses.map(\.day), [today - 1, today - 1, today, today])
        let sortedPills = pills.map(\.id).sorted { $0.uuidString < $1.uuidString }
        XCTAssertEqual(backup.doses.map(\.medication), sortedPills + sortedPills)
    }

    func testEveryErrorHasItsOwnWords() {
        let messages = [BackupError.notABackup, .newerVersion, .wrongPassword].map(\.message)
        XCTAssertEqual(Set(messages).count, 3)
        XCTAssertFalse(messages.contains { $0.hasPrefix("backup.error") })
    }

    // MARK: The backup page

    func testMakingAFileNeedsTheSamePasswordTwice() throws {
        let model = BackupModel()
        model.password = "12345"
        model.repeated = "12345"
        XCTAssertFalse(model.isPasswordReady)
        model.password = "123456"
        XCTAssertFalse(model.isPasswordReady)
        model.repeated = "123456"
        XCTAssertTrue(model.isPasswordReady)

        _ = try fill()
        model.makeBackup(of: world.store)
        let url = try XCTUnwrap(model.backupURL)
        XCTAssertEqual(url.lastPathComponent, "CycleOne 2026-06-15.cycleone")

        let restoring = BackupModel()
        restoring.receive(.success(url))
        restoring.restorePassword = "654321"
        let other = TestWorld()
        restoring.restore(into: other.store)
        XCTAssertEqual(restoring.message, "The password doesn't match this file.")
        XCTAssertTrue(other.store.entries.isEmpty)
        XCTAssertEqual(restoring.restorePassword, "")

        restoring.restorePassword = "123456"
        restoring.restore(into: other.store)
        XCTAssertEqual(other.store.entries, world.store.entries)
        XCTAssertEqual(restoring.message, "\(world.store.entries.count) days restored.")

        // A changed password makes the shown file out of date.
        model.password = "1234567"
        XCTAssertNil(model.backupURL)
    }

    func testCancellingTheFilePickerKeepsTheFilePickedBefore() throws {
        let url = try ExportService.write("not a backup", name: "CycleOneTests.txt")
        let model = BackupModel()
        model.receive(.success(url))
        model.receive(.failure(CocoaError(.userCancelled)))
        XCTAssertEqual(model.pickedFile, Data("not a backup".utf8))
        model.restore(into: world.store)
        XCTAssertEqual(model.message, "That file isn't a CycleOne backup, or it's damaged.")
    }
}
