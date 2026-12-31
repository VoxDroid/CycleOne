//
//  BackupTests.swift
//  CycleOneTests
//

import CoreData
@testable import CycleOne
import XCTest

@MainActor
final class BackupServiceTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    private func open(_ data: Data, _ password: String = "secret-one") async throws -> Backup {
        try await BackupService.open(data, password: password)
    }

    private func error(opening data: Data, _ password: String = "secret-one") async -> BackupError? {
        do {
            _ = try await BackupService.open(data, password: password)
            return nil
        } catch {
            return error as? BackupError
        }
    }

    func testABackupBringsEverythingBackOnAnotherPhone() async throws {
        let made = try world.fillCompletely()
        let backup = world.store.makeBackup()
        let sealed = try await BackupService.seal(backup, password: "correct horse", iterations: 1000)
        let opened = try await open(sealed, "correct horse")
        XCTAssertEqual(opened.entries, backup.entries)

        let other = TestWorld()
        other.log(daysAgo: 5) { $0.notes = "only here" }
        other.log(daysAgo: 1) { $0.notes = "older version of this day" }
        XCTAssertTrue(other.store.restore(opened))

        for (day, entry) in world.store.entries {
            XCTAssertEqual(other.store.entries[day], entry)
        }
        XCTAssertEqual(other.store.entry(on: today - 5).notes, "only here")
        XCTAssertEqual(other.store.symptom(id: made.symptom.id), made.symptom)
        XCTAssertEqual(other.store.medications, [made.pill])
        XCTAssertEqual(other.store.medicationsTaken(on: today - 1).map(\.name).sorted(), ["Iron", "Old one"])
        XCTAssertEqual(other.store.cycles.map(\.isExcluded), [true, false, false, false])
        XCTAssertEqual(other.store.stages.map(\.situation), [.conceiving])
        XCTAssertEqual(other.store.birthControlHistory.map(\.method), [.pill, .copperIUD])
        XCTAssertEqual(other.store.birthControlHistory.first?.end, today - 51)
        XCTAssertEqual(other.store.birthControl?.replaceOn, today + 900)
        XCTAssertEqual(other.settings.cycleDefaults.cycleLength, 31)
        XCTAssertNil(other.store.undo)

        // Restoring the same file again changes nothing.
        XCTAssertTrue(other.store.restore(opened))
        XCTAssertEqual(other.store.symptomTypes.filter(\.isCustom).count, 1)
        XCTAssertEqual(other.store.medications.count, 1)
        XCTAssertEqual(other.store.birthControlHistory.count, 2)
    }

    func testRestoringOnlyWhatIsMissing() throws {
        _ = try world.fillCompletely()
        let backup = world.store.makeBackup()
        let other = TestWorld()
        other.log(daysAgo: 1) { $0.notes = "mine" }
        XCTAssertEqual(other.store.differingDays(in: backup), 1)
        XCTAssertTrue(other.store.restore(backup, keepsMine: true))
        XCTAssertEqual(other.store.entry(on: today - 1).notes, "mine")
        XCTAssertEqual(other.store.entries.count, world.store.entries.count)
        XCTAssertEqual(other.store.birthControl?.method, .copperIUD, "There was none here")
        XCTAssertEqual(other.settings.cycleDefaults.cycleLength, 28)
    }

    /// An old backup brought in for a few missing days used to put the old pill in the place of the new ring.
    func testWhatThereCanOnlyBeOneOfStaysWhenMissingDaysAreRestored() throws {
        let made = try world.fillCompletely()
        let backup = world.store.makeBackup()
        let other = TestWorld()
        var mine = made.pill
        mine.name = "Iron, new pack"
        other.store.saveMedication(mine)
        XCTAssertFalse(other.store.replacesSituation(with: backup))
        other.store.setSituation(.postpartum, from: today - 3)
        XCTAssertTrue(other.store.replacesSituation(with: backup))
        other.store.saveBirthControl(BirthControlPlan(method: .ring, start: today - 3))
        XCTAssertTrue(BackupModel.summary(of: backup, in: other.store).hasSuffix("method than this phone."))

        XCTAssertTrue(other.store.restore(backup, keepsMine: true))
        XCTAssertEqual(other.store.situation, .postpartum)
        XCTAssertEqual(other.store.birthControl?.method, .ring)
        XCTAssertEqual(other.store.medications.map(\.name), ["Iron, new pack"])
        XCTAssertTrue(other.store.restore(backup))
        XCTAssertEqual(other.store.birthControl?.method, .copperIUD)
    }

    func testABackupWithoutSituationsLeavesTheOnesHere() {
        world.store.setSituation(.pregnant, from: today - 20)
        XCTAssertTrue(world.store.restore(Backup(entries: [DayEntry(day: today, flow: .light)])))
        XCTAssertEqual(world.store.situation, .pregnant)
    }

    func testTheFileGivesNothingAwayWithoutThePassword() async throws {
        _ = try world.fillCompletely()
        let sealed = try await BackupService.seal(world.store.makeBackup(), password: "secret-one", iterations: 1000)
        let readable = String(bytes: sealed, encoding: .utf8) ?? ""
        XCTAssertFalse(readable.contains("Iron"))
        XCTAssertFalse(readable.contains("2026"))
        let failure = await error(opening: sealed, "secret-two")
        XCTAssertEqual(failure, .wrongPassword)
    }

    func testTheSamePasswordNeverMakesTheSameFile() async throws {
        let one = try await BackupService.seal(Backup(), password: "secret-one", iterations: 1000)
        let two = try await BackupService.seal(Backup(), password: "secret-one", iterations: 1000)
        XCTAssertNotEqual(one, two)
    }

    func testAnAccentTypedDifferentlyStillOpens() async throws {
        let sealed = try await BackupService.seal(Backup(), password: "caf\u{E9}-1234", iterations: 1000)
        let opened = try await open(sealed, "cafe\u{301}-1234")
        XCTAssertEqual(opened, Backup())
    }

    private func edited(_ change: (inout [String: Any]) -> Void) async throws -> Data {
        let sealed = try await BackupService.seal(Backup(), password: "secret-one", iterations: 1000)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: sealed) as? [String: Any])
        change(&fields)
        return try JSONSerialization.data(withJSONObject: fields)
    }

    func testFilesThatAreNotBackups() async throws {
        let files: [(Data, BackupError?)] = try await [
            (Data("hello".utf8), .notABackup),
            (edited { $0["format"] = "something-else" }, .notABackup),
            (edited { $0["iterations"] = 0 }, .notABackup),
            // A made-up file with a huge count would keep the phone busy for minutes.
            (edited { $0["iterations"] = 2_000_001 }, .notABackup),
            (edited { $0["version"] = 2 }, .newerVersion),
            (edited { $0["sealed"] = Data("short".utf8).base64EncodedString() }, .wrongPassword),
            (edited { _ in }, nil),
            // The right password on something that isn't a log.
            (BackupService.sealOffMain(Data("{}".utf8), password: "secret-one", iterations: 1000), .notABackup),
            (Data(count: BackupService.largestFile + 1), .notABackup),
        ]
        for (index, file) in files.enumerated() {
            let failure = await error(opening: file.0)
            XCTAssertEqual(failure, file.1, "file \(index)")
        }
    }

    /// A file from a newer version, or one that somebody edited, can hold values this app doesn't know.
    func testValuesThatMakeNoSenseAreLeftOut() async throws {
        let payload = """
        {"days":[
          {"date":"2026-06-01","flow":99,"noFlow":false,"pain":42,"mood":77,"symptoms":["acne"],"temperature":3.0,
           "ignoresTemperature":false,"birthControlDone":false,"sleepHours":99,"notes":"kept"},
          {"date":"not a day","flow":1,"noFlow":false,"symptoms":[],"ignoresTemperature":false,
           "birthControlDone":false,"notes":""}],
         "symptoms":[],
         "medications":[{"id":"6F1C7C8E-7A55-4B0C-9E6D-0A3B8C1D2E3F","name":"Iron","detail":"","hour":99,
           "minute":-4,"reminder":true,"archived":false}],
         "doses":[],"excludedCycles":["never"],"confirmedCycles":["2026-05-01"],
         "stages":[{"situation":"on_the_moon","start":"2026-06-01","isDateKnown":true},
           {"situation":"pregnant","start":"soon","isDateKnown":true},
           {"situation":"postpartum","start":"2026-05-01","isDateKnown":true}],
         "birthControl":[{"method":"magic","start":"2026-05-01","rhythm":1,"minutes":1,"reminder":true},
           {"method":"pill","start":"2026-05-01","rhythm":21,"minutes":5000,"reminder":true}],
         "settings":{"showsPredictions":true,"showsFertility":true,"cycleLength":500,"periodLength":0,
           "lutealLength":14,"sections":["pain","horoscope"],"temperatureUnit":"kelvin",
           "reminders":{"beforePeriod":true,"daysBeforePeriod":99,"beforeFertileWindow":false,"whenLate":false,
             "dailyLog":false,"backup":true,"isDiscreet":true,"minutes":9999,"dailyLogMinutes":-1}}}
        """
        let sealed = try await BackupService.sealOffMain(Data(payload.utf8), password: "secret-one", iterations: 1000)
        let backup = try await open(sealed)
        XCTAssertEqual(backup.entries.map(\.day.isoString), ["2026-06-01"])
        let entry = try XCTUnwrap(backup.entries.first)
        XCTAssertEqual(entry.flow, .none)
        XCTAssertNil(entry.mood)
        XCTAssertNil(entry.temperature)
        XCTAssertLessThanOrEqual(entry.pain ?? 0, 10)
        XCTAssertLessThanOrEqual(entry.sleepHours ?? 0, 24)
        XCTAssertEqual(entry.notes, "kept")
        XCTAssertEqual(backup.medications.map { [$0.hour, $0.minute] }, [[23, 0]])
        XCTAssertTrue(backup.excludedStarts.isEmpty)
        XCTAssertEqual(backup.stages.map(\.situation), [.postpartum])
        XCTAssertEqual(backup.birthControl.map(\.method), [.pill])

        XCTAssertTrue(world.store.restore(backup))
        XCTAssertEqual(world.settings.cycleDefaults, CycleDefaults(cycleLength: 60, periodLength: 1))
        XCTAssertEqual(world.settings.visibleSections, [.flow, .pain])
        XCTAssertEqual(world.settings.temperatureUnit, AppSettings.localTemperatureUnit(for: .current))
        let reminders = world.settings.reminders
        XCTAssertEqual([reminders.daysBeforePeriod, reminders.minutes, reminders.dailyLogMinutes], [1, 1439, 0])
        XCTAssertEqual(world.settings.backupAnchor, .today)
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
}

/// The backup page, without its buttons.
@MainActor
final class BackupModelTests: XCTestCase {
    private var world = TestWorld()
    private let model = BackupModel()

    override func setUp() async throws {
        world = TestWorld()
    }

    override func tearDown() async throws {
        TemporaryFiles.clear()
    }

    func testAPasswordHasToBeLongEnoughAndTypedTwice() {
        func state(_ password: String, _ repeated: String) -> (BackupModel.Mismatch?, Bool) {
            (model.password, model.repeated) = (password, repeated)
            return (model.mismatch, model.isPasswordReady)
        }
        XCTAssertTrue(state("", "") == (nil, false))
        XCTAssertTrue(state("1234567", "1234567") == (.tooShort, false))
        XCTAssertTrue(state("12345678", "") == (nil, false))
        XCTAssertTrue(state("12345678", "1234567") == (.different, false))
        XCTAssertTrue(state("12345678", "12345678") == (nil, true))
    }

    func testMakingAndRestoringAFile() async throws {
        _ = try world.fillCompletely()
        model.password = "12345678"
        await model.makeBackup(of: world.store)
        let url = try XCTUnwrap(model.shared?.urls.first)
        XCTAssertEqual(url.lastPathComponent, "CycleOne 2026-06-15.cycleone")
        // A share sheet that was closed again leaves no backup behind.
        model.finish(isSaved: false, in: world.store)
        XCTAssertNil(world.settings.lastBackup)
        model.finish(isSaved: true, in: world.store)
        XCTAssertEqual(world.settings.lastBackup, TestWorld.today)
        XCTAssertEqual(model.password, "")
        XCTAssertFalse(model.isWorking)

        let restoring = BackupModel()
        let other = TestWorld()
        restoring.receive(.success(url))
        XCTAssertEqual(restoring.pickedName, url.lastPathComponent)
        restoring.restorePassword = "87654321"
        await restoring.open(for: other.store)
        XCTAssertEqual(restoring.message, "The password doesn't match this file.")
        XCTAssertNil(restoring.opened)
        XCTAssertEqual(restoring.restorePassword, "")
        // Nothing is open, so there's nothing to restore.
        restoring.restore(into: other.store, keepsMine: false)
        XCTAssertTrue(other.store.entries.isEmpty)

        restoring.restorePassword = "12345678"
        await restoring.open(for: other.store)
        XCTAssertTrue(other.store.entries.isEmpty, "Opening a file must not change anything yet")
        restoring.restore(into: other.store, keepsMine: false)
        XCTAssertEqual(other.store.entries, world.store.entries)
        XCTAssertEqual(restoring.message, "\(world.store.entries.count) days restored.")
        XCTAssertNil(restoring.pickedFile)
    }

    func testCancellingTheFilePickerKeepsTheFilePickedBefore() async throws {
        let url = try TemporaryFiles.write(Data("not a backup".utf8), name: "CycleOneTests.txt")
        model.receive(.success(url))
        model.receive(.failure(CocoaError(.userCancelled)))
        XCTAssertEqual(model.pickedFile, Data("not a backup".utf8))
        await model.open(for: world.store)
        XCTAssertEqual(model.message, "That file isn't a CycleOne backup, or it's damaged.")
    }

    func testAFileTooLargeForABackupIsNotEvenRead() throws {
        let url = try TemporaryFiles.write(Data(), name: "CycleOneTests.mov")
        let file = try FileHandle(forWritingTo: url)
        try file.truncate(atOffset: UInt64(BackupService.largestFile) + 1)
        try file.close()
        model.receive(.success(url))
        XCTAssertNil(model.pickedFile)
        XCTAssertEqual(model.message, BackupError.notABackup.message)
    }

    /// With a log that couldn't be read, a backup would be empty and still look like one.
    func testThereIsNoBackupOfALogNobodyRead() async {
        let persistence = PersistenceController(url: nil)
        let coordinator = persistence.container.persistentStoreCoordinator
        coordinator.persistentStores.forEach { try? coordinator.remove($0) }
        let store = CycleStore(
            context: persistence.context,
            settings: world.settings,
            notifications: NotificationService(center: world.center),
            snapshots: world.snapshots
        )
        XCTAssertFalse(store.hasLoaded)
        XCTAssertEqual(store.trouble?.messageKey, "common.load_failed")
        model.password = "12345678"
        await model.makeBackup(of: store)
        XCTAssertNil(model.shared)
        XCTAssertEqual(model.message, L10n["common.load_failed"])
        // Neither the widget nor the reminders hear about the empty log.
        store.recalculate()
        XCTAssertNil(world.snapshots.read())
        XCTAssertNil(store.reminderTask)
        XCTAssertFalse(store.change(TestWorld.today) { $0.pain = 1 })
    }

    func testTheSummarySaysWhatWouldChange() {
        world.log(daysAgo: 1) { $0.flow = .light }
        world.log(daysAgo: 2) { $0.flow = .light }
        let backup = world.store.makeBackup()
        XCTAssertEqual(BackupModel.summary(of: backup, in: world.store), "The backup holds 2 days.")
        world.log(daysAgo: 1) { $0.flow = .heavy }
        XCTAssertEqual(
            BackupModel.summary(of: backup, in: world.store),
            "The backup holds 2 days. 1 of them is different on this phone."
        )
    }

    func testTroubleIsReported() async throws {
        world.log(daysAgo: 1) { $0.flow = .light }
        model.password = "12345678"
        await model.makeBackup(of: world.store)
        let url = try XCTUnwrap(model.shared?.urls.first)
        let broken = TestWorld(isBroken: true)
        let restoring = BackupModel()
        restoring.receive(.success(url))
        restoring.restorePassword = "12345678"
        await restoring.open(for: broken.store)
        restoring.restore(into: broken.store, keepsMine: false)
        XCTAssertEqual(restoring.message, L10n["common.save_failed"])
        XCTAssertNil(broken.store.trouble)
        XCTAssertNotNil(restoring.opened, "The file stays open, so another try needs no password")
    }

    func testNoRoomForTheFile() async throws {
        // A file where the folder should be stands in for a phone without space.
        TemporaryFiles.clear()
        try Data().write(to: URL(fileURLWithPath: TemporaryFiles.folder.path))
        model.password = "12345678"
        await model.makeBackup(of: world.store)
        XCTAssertEqual(model.message, L10n["common.save_failed"])
        XCTAssertNil(model.shared)
        XCTAssertNil(world.settings.lastBackup)
    }
}
