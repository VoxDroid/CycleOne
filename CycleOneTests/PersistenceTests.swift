//
//  PersistenceTests.swift
//  CycleOneTests
//

import CoreData
@testable import CycleOne
import XCTest

@MainActor
final class PersistenceTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private var storeURL: URL {
        folder.appendingPathComponent("CycleOne.sqlite")
    }

    /// Writes a store the way CycleOne 1.0 did, using the first version of the model.
    private func makeFirstVersionStore() throws {
        let bundle = Bundle(for: PersistenceController.self)
        let modelURL = try XCTUnwrap(
            bundle.url(forResource: "CycleOne", withExtension: "mom", subdirectory: "CycleOne.momd")
        )
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: modelURL))
        XCTAssertNil(model.entitiesByName["Medication"])
        // Plain objects, so Core Data doesn't see two models that both claim the app's classes.
        model.entities.forEach { $0.managedObjectClassName = "NSManagedObject" }

        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: storeURL)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator

        for offset in 0 ..< 3 {
            let log = NSEntityDescription.insertNewObject(forEntityName: "DayLog", into: context)
            log.setValue(UUID(), forKey: "id")
            log.setValue(CalendarDay(year: 2026, month: 3, day: 1 + offset).midnight(), forKey: "date")
            log.setValue(Int16(3 - offset), forKey: "flowLevel")
            log.setValue(Int16(0), forKey: "mood")
            log.setValue(Int16(2), forKey: "energyLevel")
            log.setValue(Int16(6), forKey: "painLevel")
            log.setValue("Day \(offset)", forKey: "notes")
            let symptom = NSEntityDescription.insertNewObject(forEntityName: "Symptom", into: context)
            symptom.setValue("cramps", forKey: "id")
            symptom.setValue("Cramps", forKey: "name")
            symptom.setValue("Physical", forKey: "category")
            symptom.setValue(log, forKey: "dayLog")
        }
        let cycle = NSEntityDescription.insertNewObject(forEntityName: "Cycle", into: context)
        cycle.setValue(UUID(), forKey: "id")
        cycle.setValue(CalendarDay(year: 2026, month: 3, day: 1).midnight(), forKey: "startDate")
        cycle.setValue(Date(), forKey: "createdAt")
        try context.save()
        try coordinator.remove(store)
    }

    func testEverythingFromVersionOneSurvivesTheUpdate() throws {
        try makeFirstVersionStore()

        let controller = PersistenceController(url: storeURL)
        XCTAssertEqual(controller.state, .ready)
        let repository = LogRepository(context: controller.context)
        repository.numberLegacyDays()

        let entries = try repository.entries()
        XCTAssertEqual(entries.count, 3)
        let first = try XCTUnwrap(entries[CalendarDay(year: 2026, month: 3, day: 1)])
        XCTAssertEqual(first.flow, .heavy)
        XCTAssertEqual(first.mood, .happy)
        XCTAssertEqual(first.energy, .high)
        XCTAssertEqual(first.pain, 6)
        XCTAssertEqual(first.notes, "Day 0")
        XCTAssertEqual(first.symptoms, ["cramps"])
        XCTAssertNil(first.temperature)
        XCTAssertNil(first.cervicalFluid)

        let logs = try controller.context.fetch(NSFetchRequest<DayLog>(entityName: "DayLog"))
        XCTAssertTrue(logs.allSatisfy { $0.dayNumber > 0 })
    }

    func testEntriesAreThereAfterReopening() throws {
        let day = CalendarDay(year: 2026, month: 4, day: 2)
        let entry = DayEntry(day: day, flow: .light, notes: "kept")
        LogRepository(context: PersistenceController(url: storeURL).context).save(entry)
        XCTAssertEqual(try LogRepository(context: PersistenceController(url: storeURL).context).entries()[day], entry)
    }

    func testADamagedStoreIsKeptAndANewOneOpens() throws {
        let damaged = Data("this is not a database, but it is somebody's data".utf8)
        try damaged.write(to: storeURL)
        try Data("log".utf8).write(to: URL(fileURLWithPath: storeURL.path + "-wal"))

        let controller = PersistenceController(url: storeURL)
        guard case let .startedFresh(kept) = controller.state else {
            return XCTFail("Expected a fresh store, got \(controller.state)")
        }
        XCTAssertEqual(try Data(contentsOf: kept.appendingPathComponent("CycleOne.sqlite")), damaged)
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.appendingPathComponent("CycleOne.sqlite-wal").path))

        let repository = LogRepository(context: controller.context)
        repository.save(DayEntry(day: .today, flow: .light))
        XCTAssertEqual(try repository.entries().count, 1)
    }

    func testAStoreThatMayOpenLaterIsLeftAlone() throws {
        // A folder where the database should be can't be opened, and isn't a damaged database either.
        try FileManager.default.createDirectory(at: storeURL, withIntermediateDirectories: true)
        let controller = PersistenceController(url: storeURL)
        guard case .unavailable = controller.state else {
            return XCTFail("Expected unavailable, got \(controller.state)")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeURL.path))
    }

    func testOnlyHopelessErrorsCountAsUnreadable() {
        func error(_ code: Int, _ info: [String: Any] = [:]) -> NSError {
            NSError(domain: NSCocoaErrorDomain, code: code, userInfo: info)
        }
        XCTAssertTrue(PersistenceController.isUnreadable(error(NSMigrationMissingSourceModelError)))
        XCTAssertTrue(PersistenceController.isUnreadable(error(NSPersistentStoreIncompatibleVersionHashError)))
        XCTAssertTrue(PersistenceController.isUnreadable(error(256, [NSSQLiteErrorDomain: 26])))
        XCTAssertFalse(PersistenceController.isUnreadable(error(NSFileWriteOutOfSpaceError)))
        XCTAssertFalse(PersistenceController.isUnreadable(error(NSFileReadNoPermissionError)))
        // What SQLite says decides, however deep it sits. A full disk passes, a damaged file doesn't.
        let sqlite = { NSError(domain: NSSQLiteErrorDomain, code: $0) }
        let migration = NSError(domain: NSCocoaErrorDomain, code: 134_110, userInfo: [NSUnderlyingErrorKey: sqlite(13)])
        XCTAssertFalse(PersistenceController.isUnreadable(migration))
        XCTAssertTrue(PersistenceController.isUnreadable(error(134_110, [NSUnderlyingErrorKey: sqlite(11)])))
        XCTAssertFalse(PersistenceController.isUnreadable(error(NSInferredMappingModelError, [
            NSUnderlyingErrorKey: error(0, [NSUnderlyingErrorKey: sqlite(5)]),
        ])))
    }

    func testMovingAsideReportsWhenThereIsNothingToMove() {
        XCTAssertNil(PersistenceController.moveAside(folder.appendingPathComponent("missing.sqlite")))
    }

    func testKeptDatabasesCanBeFoundSharedAndRemoved() throws {
        for (second, text) in [(1000, "older"), (2000, "newer")] {
            for suffix in ["", "-wal", "-shm"] {
                try Data(text.utf8).write(to: URL(fileURLWithPath: storeURL.path + suffix))
            }
            XCTAssertNotNil(PersistenceController.moveAside(storeURL, now: Date(timeIntervalSince1970: Double(second))))
        }
        try Data().write(to: folder.appendingPathComponent("something-else"))

        let kept = PersistenceController.keptFolders(beside: storeURL)
        XCTAssertEqual(kept.map(\.lastPathComponent), ["CycleOne-kept-2000", "CycleOne-kept-1000"])
        let files = PersistenceController.files(in: kept[0])
        XCTAssertEqual(
            files.map(\.lastPathComponent),
            ["CycleOne.sqlite", "CycleOne.sqlite-shm", "CycleOne.sqlite-wal"]
        )
        XCTAssertEqual(try Data(contentsOf: files[0]), Data("newer".utf8))

        PersistenceController.moveBack(from: kept[0], to: storeURL)
        XCTAssertEqual(try Data(contentsOf: storeURL), Data("newer".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: kept[0].path))

        // Only folders this app made for old databases are ever deleted.
        PersistenceController.removeKept([kept[1], folder])
        XCTAssertTrue(PersistenceController.keptFolders(beside: storeURL).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeURL.path))
        XCTAssertTrue(PersistenceController.files(in: kept[1]).isEmpty)
        XCTAssertTrue(PersistenceController.keptFolders(beside: URL(fileURLWithPath: "/no/such/place")).isEmpty)
    }

    /// When a file can't go back, the folder holds the only copy and must stay.
    func testMovingBackNeverThrowsAwayTheOnlyCopy() throws {
        try Data("log".utf8).write(to: storeURL)
        let kept = try XCTUnwrap(PersistenceController.moveAside(storeURL))
        PersistenceController.moveBack(from: kept, to: folder.appendingPathComponent("gone/CycleOne.sqlite"))
        XCTAssertEqual(PersistenceController.files(in: kept).map(\.lastPathComponent), ["CycleOne.sqlite"])
    }

    func testDefaultStoreKeepsTheNameVersionOneUsed() {
        XCTAssertEqual(PersistenceController.defaultStoreURL.lastPathComponent, "CycleOne.sqlite")
        // These tests run inside the app, maybe on somebody's phone, so they have a folder of their own.
        let own = PersistenceController.defaultStoreURL.deletingLastPathComponent()
        XCTAssertEqual(own.lastPathComponent, "Testing")
        XCTAssertEqual(
            PersistenceController.storeURL(isTesting: false).path,
            own.deletingLastPathComponent().appendingPathComponent("CycleOne.sqlite").path
        )
        XCTAssertTrue(UserDefaults.settings(isTesting: false) === UserDefaults.standard)
        XCTAssertFalse(UserDefaults.app === UserDefaults.standard)
    }

    /// If a new store doesn't open either, the old one isn't to blame and stays where it is.
    func testAHealthyLogIsPutBackWhenNothingOpens() throws {
        try Data("log".utf8).write(to: storeURL)
        var timesTried = 0
        let controller = PersistenceController(url: storeURL) { _ in
            timesTried += 1
            return NSError(domain: NSCocoaErrorDomain, code: NSFileReadCorruptFileError)
        }
        XCTAssertEqual(timesTried, 2)
        guard case .unavailable = controller.state else { return XCTFail("\(controller.state)") }
        XCTAssertEqual(try Data(contentsOf: storeURL), Data("log".utf8))
        XCTAssertTrue(PersistenceController.keptFolders(beside: storeURL).isEmpty)
    }
}
