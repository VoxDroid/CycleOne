//
//  LogRepositoryTests.swift
//  CycleOneTests
//

import CoreData
@testable import CycleOne
import XCTest

@MainActor
final class LogRepositoryTests: XCTestCase {
    private var world = TestWorld()
    private let day = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    private func count(_ entity: String) throws -> Int {
        try world.persistence.context.count(for: NSFetchRequest<NSManagedObject>(entityName: entity))
    }

    func testAFullEntryComesBackTheSame() {
        let entry = DayEntry(
            day: day,
            flow: .spotting,
            pain: 4,
            mood: .calm,
            energy: .low,
            symptoms: ["cramps", "acne"],
            temperature: 36.55,
            cervicalFluid: .eggWhite,
            ovulationTest: .positive,
            intimacy: .protected,
            sleepHours: 7.5,
            notes: "Fine"
        )
        world.repository.save(entry)
        XCTAssertEqual(world.repository.entries(), [day: entry])
    }

    func testMoodAndEnergyCanStayUnanswered() {
        world.repository.save(DayEntry(day: day, flow: .light))
        XCTAssertNil(world.repository.entries()[day]?.mood)
        XCTAssertNil(world.repository.entries()[day]?.energy)
    }

    func testChangingSymptomsLeavesNoOrphans() throws {
        world.repository.save(DayEntry(day: day, symptoms: ["cramps", "acne"]))
        world.repository.save(DayEntry(day: day, symptoms: ["acne", "nausea"]))
        XCTAssertEqual(world.repository.entries()[day]?.symptoms, ["acne", "nausea"])
        XCTAssertEqual(try count("Symptom"), 2)
    }

    func testClearingADayRemovesItAndItsSymptoms() throws {
        world.repository.save(DayEntry(day: day, flow: .heavy, symptoms: ["cramps"]))
        world.repository.save(DayEntry(day: day))
        XCTAssertTrue(world.repository.entries().isEmpty)
        XCTAssertEqual(try count("Symptom"), 0)
    }

    func testDoubleLogsFromVersionOneMergeOnSave() throws {
        for flow in [FlowLevel.light, .heavy] {
            let log = DayLog(context: world.persistence.context)
            log.id = UUID()
            log.date = day.midnight()
            log.flowLevel = flow.rawValue
        }
        world.repository.numberLegacyDays()
        world.repository.save(DayEntry(day: day, flow: .medium))
        XCTAssertEqual(try count("DayLog"), 1)
        XCTAssertEqual(world.repository.entries()[day]?.flow, .medium)
    }

    func testLongNotesAreCut() {
        world.repository.save(DayEntry(day: day, notes: String(repeating: "a", count: 600)))
        XCTAssertEqual(world.repository.entries()[day]?.notes.count, 500)
    }

    func testAnExcludedCycleStaysExcludedWhenItsStartMovesADay() {
        let first = CycleEngine.cycles(from: bleeding([100, 128, 156]))
        world.repository.syncCycles(first)
        world.repository.setExcluded(true, cycleStarting: CalendarDay(number: 128))

        world.repository.syncCycles(CycleEngine.cycles(from: bleeding([100, 127, 156])))
        XCTAssertEqual(world.repository.excludedStarts(), [CalendarDay(number: 127)])

        world.repository.syncCycles(CycleEngine.cycles(from: bleeding([100, 156])))
        XCTAssertTrue(world.repository.excludedStarts().isEmpty)
        XCTAssertEqual(try count("Cycle"), 2)
    }

    func testCustomSymptoms() throws {
        let added = try XCTUnwrap(world.repository.addSymptom(named: "  Sore jaw ", category: .physical))
        XCTAssertEqual(added.title, "Sore jaw")
        XCTAssertTrue(added.isCustom)
        XCTAssertNil(world.repository.addSymptom(named: "   ", category: .other))

        world.repository.save(DayEntry(day: day, symptoms: [added.id]))
        world.repository.archiveSymptom(id: added.id)
        XCTAssertFalse(world.repository.symptomTypes().contains { $0.id == added.id })
        XCTAssertTrue(world.repository.symptomTypes(includingArchived: true).contains { $0.id == added.id })
        XCTAssertEqual(world.repository.entries()[day]?.symptoms, [added.id])

        // The same name again brings the old one back instead of making a twin.
        XCTAssertEqual(world.repository.addSymptom(named: "sore JAW", category: .other)?.id, added.id)
        XCTAssertEqual(try count("CustomSymptom"), 1)
    }

    func testAnUnknownSymptomIsStoredUnderItsId() {
        world.repository.save(DayEntry(day: day, symptoms: ["from-the-future"]))
        XCTAssertEqual(world.repository.entries()[day]?.symptoms, ["from-the-future"])
    }

    func testMedicationsAndDoses() throws {
        var pill = MedicationItem(id: UUID(), name: "Pill", detail: "1", hour: 21, minute: 30)
        world.repository.saveMedication(pill)
        pill.isReminderOn = false
        world.repository.saveMedication(pill)
        XCTAssertEqual(world.repository.medications(), [pill])

        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.setTaken(true, medicationID: pill.id, on: day)
        XCTAssertEqual(world.repository.doses(), [day: [pill.id]])
        XCTAssertEqual(try count("MedicationDose"), 1)
        world.repository.setTaken(false, medicationID: pill.id, on: day)
        XCTAssertTrue(world.repository.doses().isEmpty)

        world.repository.setTaken(true, medicationID: UUID(), on: day)
        XCTAssertTrue(world.repository.doses().isEmpty)

        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.deleteMedication(id: pill.id)
        XCTAssertTrue(world.repository.medications().isEmpty)
        XCTAssertEqual(try count("MedicationDose"), 0)
    }

    func testDeletingEverythingLeavesNothing() throws {
        world.repository.save(DayEntry(day: day, flow: .light, symptoms: ["acne"]))
        world.repository.syncCycles(CycleEngine.cycles(from: bleeding([10])))
        world.repository.addSymptom(named: "Mine", category: .other)
        let pill = MedicationItem(id: UUID(), name: "Pill")
        world.repository.saveMedication(pill)
        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.deleteEverything()
        for entity in ["DayLog", "Symptom", "Cycle", "CustomSymptom", "Medication", "MedicationDose"] {
            XCTAssertEqual(try count(entity), 0, entity)
        }
    }

    // MARK: Trouble

    private func temporaryStore() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder.appendingPathComponent("CycleOne.sqlite")
    }

    /// Saves some days, closes the file properly and opens it again.
    private func reopenedContext(at url: URL, readOnly: Bool) throws -> NSManagedObjectContext {
        let first = PersistenceController(url: url)
        LogRepository(context: first.context).saveDays((0 ..< 200).map {
            DayEntry(day: day - $0, flow: .light, notes: String(repeating: "note ", count: 60))
        })
        let coordinator = first.container.persistentStoreCoordinator
        try coordinator.persistentStores.forEach(coordinator.remove)

        let again = NSPersistentStoreCoordinator(managedObjectModel: PersistenceController.model)
        try again.addPersistentStore(
            ofType: NSSQLiteStoreType,
            configurationName: nil,
            at: url,
            options: [NSReadOnlyPersistentStoreOption: readOnly]
        )
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = again
        return context
    }

    func testAFailedSaveIsReportedAndUndone() throws {
        let repository = try LogRepository(context: reopenedContext(at: temporaryStore(), readOnly: true))
        var failures = 0
        repository.onFailure = { failures += 1 }

        repository.save(DayEntry(day: day, flow: .heavy))
        XCTAssertEqual(failures, 1)
        XCTAssertFalse(repository.context.hasChanges)
        XCTAssertEqual(repository.entries()[day]?.flow, .light)
    }

    func testTheAppHearsAboutAFailedSave() throws {
        let world = TestWorld()
        let store = try CycleStore(
            context: reopenedContext(at: temporaryStore(), readOnly: true),
            settings: world.settings,
            notifications: NotificationService(center: world.center),
            snapshots: world.snapshots,
            today: day
        )
        store.saveFailed = false
        store.save(DayEntry(day: day, flow: .heavy))
        XCTAssertTrue(store.saveFailed)
        XCTAssertEqual(store.entry(on: day).flow, .light)
    }

    func testAFileThatBreaksWhileTheAppIsOpenDoesNotCrashIt() throws {
        let url = try temporaryStore()
        let repository = try LogRepository(context: reopenedContext(at: url, readOnly: false))
        let file = try FileHandle(forWritingTo: url)
        let size = try file.seekToEnd()
        // The first page stays, so the file still looks like a database.
        try file.seek(toOffset: 4096)
        try file.write(contentsOf: Data(repeating: 0xAA, count: Int(size) - 4096))
        try file.close()
        XCTAssertTrue(repository.entries().isEmpty)
    }
}
