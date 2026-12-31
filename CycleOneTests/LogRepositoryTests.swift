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

    private func entries() throws -> [CalendarDay: DayEntry] {
        try world.repository.entries()
    }

    func testAFullEntryComesBackTheSame() throws {
        let entry = DayEntry(
            day: day,
            flow: .spotting,
            pain: 4,
            mood: .calm,
            energy: .low,
            symptoms: ["cramps", "acne"],
            temperature: 36.55,
            ignoresTemperature: true,
            cervicalFluid: .eggWhite,
            ovulationTest: .positive,
            pregnancyTest: .negative,
            intimacy: .protected,
            birthControlDone: true,
            sleepHours: 7.5,
            notes: "Fine"
        )
        world.repository.save(entry)
        XCTAssertEqual(try entries(), [day: entry])
    }

    func testQuestionsCanStayUnanswered() throws {
        world.repository.save(DayEntry(day: day, flow: .light))
        XCTAssertNil(try entries()[day]?.mood)
        XCTAssertNil(try entries()[day]?.energy)
        XCTAssertNil(try entries()[day]?.pain)
    }

    /// "No flow" and "no pain" are answers. Not answering is something else.
    func testNoIsAnAnswer() throws {
        world.repository.save(DayEntry(day: day, saidNoFlow: true, pain: 0))
        XCTAssertEqual(try entries()[day]?.pain, 0)
        XCTAssertEqual(try entries()[day]?.answeredFlow, FlowLevel.none)
        world.repository.save(DayEntry(day: day - 1, notes: "x"))
        XCTAssertNil(try entries()[day - 1]?.answeredFlow)
    }

    func testChangingSymptomsLeavesNoOrphans() throws {
        world.repository.save(DayEntry(day: day, symptoms: ["cramps", "acne"]))
        world.repository.save(DayEntry(day: day, symptoms: ["acne", "nausea"]))
        XCTAssertEqual(try entries()[day]?.symptoms, ["acne", "nausea"])
        XCTAssertEqual(try count("Symptom"), 2)
    }

    func testClearingADayRemovesItAndItsSymptoms() throws {
        world.repository.save(DayEntry(day: day, flow: .heavy, symptoms: ["cramps"]))
        world.repository.save(DayEntry(day: day))
        XCTAssertTrue(try entries().isEmpty)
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
        XCTAssertEqual(try entries()[day]?.flow, .medium)
    }

    func testLongNotesAreCut() throws {
        world.repository.save(DayEntry(day: day, notes: String(repeating: "a", count: 600)))
        XCTAssertEqual(try entries()[day]?.notes.count, 500)
    }

    func testAnExcludedCycleStaysExcludedWhenItsStartMovesADay() throws {
        let first = CycleEngine.cycles(from: bleeding([100, 128, 156]))
        world.repository.syncCycles(first)
        world.repository.set(\.isExcluded, true, cycleStarting: CalendarDay(number: 128))

        world.repository.syncCycles(CycleEngine.cycles(from: bleeding([100, 127, 156])))
        XCTAssertEqual(try world.repository.starts(marked: \.isExcluded), [CalendarDay(number: 127)])

        world.repository.syncCycles(CycleEngine.cycles(from: bleeding([100, 156])))
        XCTAssertTrue(try world.repository.starts(marked: \.isExcluded).isEmpty)
        XCTAssertEqual(try count("Cycle"), 2)
    }

    func testCustomSymptoms() throws {
        let added = try XCTUnwrap(world.repository.addSymptom(named: "  Sore jaw ", category: .physical))
        XCTAssertEqual(added.title, "Sore jaw")
        XCTAssertTrue(added.isCustom)
        XCTAssertNil(world.repository.addSymptom(named: "   ", category: .other))

        world.repository.save(DayEntry(day: day, symptoms: [added.id]))
        world.repository.archiveSymptom(id: added.id)
        XCTAssertEqual(try world.repository.symptomTypes().first { $0.id == added.id }?.isArchived, true)
        XCTAssertEqual(try entries()[day]?.symptoms, [added.id])

        // The same name again brings the old one back instead of making a twin.
        XCTAssertEqual(world.repository.addSymptom(named: "sore JAW", category: .other)?.id, added.id)
        XCTAssertEqual(try count("CustomSymptom"), 1)
    }

    func testAnUnknownSymptomIsStoredUnderItsId() throws {
        world.repository.save(DayEntry(day: day, symptoms: ["from-the-future"]))
        XCTAssertEqual(try entries()[day]?.symptoms, ["from-the-future"])
    }

    func testMedicationsAndDoses() throws {
        var pill = MedicationItem(id: UUID(), name: "Pill", detail: "1", hour: 21, minute: 30)
        world.repository.saveMedication(pill)
        pill.isReminderOn = false
        world.repository.saveMedication(pill)
        XCTAssertEqual(try world.repository.medications(), [pill])

        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.setTaken(true, medicationID: pill.id, on: day)
        XCTAssertEqual(try world.repository.doses(), [day: [pill.id]])
        XCTAssertEqual(try count("MedicationDose"), 1)
        world.repository.setTaken(false, medicationID: pill.id, on: day)
        XCTAssertTrue(try world.repository.doses().isEmpty)

        world.repository.setTaken(true, medicationID: UUID(), on: day)
        XCTAssertTrue(try world.repository.doses().isEmpty)

        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.removeMedication(id: pill.id)
        XCTAssertEqual(try world.repository.medications().map(\.isArchived), [true])
        XCTAssertEqual(try world.repository.doses(), [day: [pill.id]])
        XCTAssertTrue(world.repository.removeMedication(id: UUID()))

        // Clearing a day takes what was ticked off with it.
        world.repository.deleteDay(day)
        XCTAssertEqual(try count("MedicationDose"), 0)
    }

    func testSituationsAndBirthControl() throws {
        let stages = [
            LifeStageItem(situation: .conceiving, start: day - 90), LifeStageItem(situation: .pregnant, start: day - 9),
        ]
        world.repository.saveStages(stages.reversed())
        XCTAssertEqual(try world.repository.stages(), stages)
        world.repository.saveStages([stages[1]])
        XCTAssertEqual(try world.repository.stages(), [stages[1]])

        var pill = BirthControlPlan(method: .pill, start: day - 400)
        pill.end = day - 100
        pill.rhythm = 24
        pill.minutes = 1290
        pill.isReminderOn = false
        var implant = BirthControlPlan(method: .implant, start: day - 99)
        implant.replaceOn = day + 900
        world.repository.saveBirthControl([implant, pill])
        XCTAssertEqual(try world.repository.birthControl(), [pill, implant])
    }

    /// A newer version may store kinds this one has never heard of.
    func testUnknownKindsDoNoHarm() throws {
        let context = world.persistence.context
        let method = Contraception(context: context)
        method.method = "smart_patch"
        let known = Contraception(context: context)
        known.method = "ring"
        known.startDay = 5
        let stage = LifeStage(context: context)
        stage.kind = "on_the_moon"
        XCTAssertEqual(try world.repository.birthControl().map(\.method), [.ring])
        XCTAssertEqual(try world.repository.stages().map(\.situation), [.tracking])
        let symptom = CustomSymptom(context: context)
        symptom.createdAt = Date()
        let medication = Medication(context: context)
        medication.createdAt = Date()
        XCTAssertEqual(try world.repository.symptomTypes().last?.name, "")
        XCTAssertEqual(try world.repository.medications().last?.name, "")
    }

    func testDeletingEverythingLeavesNothing() throws {
        world.repository.save(DayEntry(day: day, flow: .light, symptoms: ["acne"]))
        world.repository.syncCycles(CycleEngine.cycles(from: bleeding([10])))
        world.repository.addSymptom(named: "Mine", category: .other)
        let pill = MedicationItem(id: UUID(), name: "Pill")
        world.repository.saveMedication(pill)
        world.repository.setTaken(true, medicationID: pill.id, on: day)
        world.repository.saveStages([LifeStageItem(situation: .pregnant, start: day)])
        world.repository.saveBirthControl([BirthControlPlan(method: .pill, start: day)])
        world.repository.deleteEverything()
        for entity in world.persistence.container.managedObjectModel.entities.compactMap(\.name) {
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
        XCTAssertFalse(repository.save(DayEntry(day: day, flow: .heavy)))
        XCTAssertFalse(repository.context.hasChanges)
        XCTAssertEqual(try repository.entries()[day]?.flow, .light)
        XCTAssertNil(repository.addSymptom(named: "New", category: .other))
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
        XCTAssertFalse(store.save(DayEntry(day: day, flow: .heavy)))
        XCTAssertNotNil(store.trouble)
        XCTAssertEqual(store.entry(on: day).flow, .light)
    }

    /// An unreadable file used to look like an empty log, which then wiped the widgets and the reminders.
    func testAFileThatBreaksWhileTheAppIsOpenIsNotTakenForAnEmptyLog() throws {
        let url = try temporaryStore()
        let context = try reopenedContext(at: url, readOnly: false)
        let file = try FileHandle(forWritingTo: url)
        let size = try file.seekToEnd()
        // The first page stays, so the file still looks like a database.
        try file.seek(toOffset: 4096)
        try file.write(contentsOf: Data(repeating: 0xAA, count: Int(size) - 4096))
        try file.close()
        XCTAssertThrowsError(try LogRepository(context: context).load())
    }
}
