//
//  LogRepositoryTests.swift
//  CycleOneTests
//

import CoreData
@testable import CycleOne
import XCTest

/// A store that opens and then fails at everything, to see what the app does when storage breaks.
private final class BrokenStore: NSIncompleteStore {
    static let type = "BrokenStore"
    private static let failure = CocoaError(.fileWriteOutOfSpace)

    override func loadMetadata() throws {
        metadata = [NSStoreUUIDKey: UUID().uuidString, NSStoreTypeKey: Self.type]
    }

    override func execute(_ request: NSPersistentStoreRequest, with context: NSManagedObjectContext?) throws -> Any {
        throw Self.failure
    }

    override func obtainPermanentIDs(for array: [NSManagedObject]) throws -> [NSManagedObjectID] {
        throw Self.failure
    }
}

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
        world.repository.save(pill)
        pill.isReminderOn = false
        world.repository.save(pill)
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
        world.repository.save(pill)
        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.deleteEverything()
        for entity in ["DayLog", "Symptom", "Cycle", "CustomSymptom", "Medication", "MedicationDose"] {
            XCTAssertEqual(try count(entity), 0, entity)
        }
    }

    func testAFailedSaveIsReportedAndUndone() throws {
        NSPersistentStoreCoordinator.registerStoreClass(BrokenStore.self, forStoreType: BrokenStore.type)
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: PersistenceController.model)
        try coordinator.addPersistentStore(ofType: BrokenStore.type, configurationName: nil, at: nil)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        let repository = LogRepository(context: context)
        var failures = 0
        repository.onFailure = { failures += 1 }

        repository.save(DayEntry(day: day, flow: .light))
        XCTAssertEqual(failures, 1)
        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(repository.entries().isEmpty)
        XCTAssertTrue(repository.medications().isEmpty)
    }
}
