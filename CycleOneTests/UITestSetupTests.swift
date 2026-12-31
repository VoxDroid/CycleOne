//
//  UITestSetupTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

/// The state UI tests start from.
@MainActor
final class UITestSetupTests: XCTestCase {
    private var world = TestWorld()

    override func setUp() async throws {
        world = TestWorld()
    }

    private func prepare(_ arguments: String...) {
        UITestSetup.prepare(arguments: arguments, defaults: world.defaults, context: world.persistence.context)
    }

    func testNothingHappensOnAnOrdinaryLaunch() throws {
        world.repository.save(DayEntry(day: TestWorld.today, flow: .light))
        prepare("/path/to/app")
        XCTAssertEqual(try world.repository.entries().count, 1)
    }

    func testTheSampleLogIsRealistic() throws {
        prepare("-ui-testing", "-ui-testing-language", "ja", "-ui-testing-theme", "Dark", "-ui-testing-all-sections")
        let entries = try world.repository.entries()
        let cycles = CycleEngine.cycles(from: entries.values.map(\.observation))
        XCTAssertEqual(cycles.compactMap(\.length), [29, 28, 31, 27, 29, 30])
        XCTAssertEqual(cycles.last?.start, .today - 11)
        XCTAssertEqual(try world.repository.medications(), [UITestSetup.sampleMedication])
        XCTAssertEqual(world.defaults.string(forKey: AppLanguage.storageKey), "ja")
        XCTAssertEqual(world.defaults.string(forKey: ThemeManager.themeKey), "Dark")
        XCTAssertEqual(AppSettings(defaults: world.defaults).visibleSections, Set(LogSection.allCases))
        XCTAssertTrue(AppSettings(defaults: world.defaults).hasSeenOnboarding)
    }

    func testTheUnusualLogBringsUpEveryKindOfNoteButOne() throws {
        prepare("-ui-testing", "-ui-testing-unusual")
        let entries = try world.repository.entries()
        let cycles = CycleEngine.cycles(from: entries.values.map(\.observation))
        XCTAssertEqual(cycles.compactMap(\.length), [19, 38, 20, 40, 19, 37])
        let notes = HealthNote.notes(
            for: cycles, statistics: CycleEngine.statistics(for: cycles), entries: entries, today: .today
        )
        XCTAssertEqual(notes, [
            .shortCycles(count: 3), .longCycles(count: 3), .variableCycles(difference: 21),
            .longPeriods(count: 6), .bleedingBetweenPeriods(count: 6), .severePain(days: 3),
        ])
    }

    func testEmptyWelcomeAndLockedStarts() throws {
        prepare("-ui-testing", "-ui-testing-empty", "-ui-testing-locked", "-ui-testing-language")
        XCTAssertTrue(try world.repository.entries().isEmpty)
        XCTAssertTrue(AppSettings(defaults: world.defaults).usesAppLock)
        XCTAssertEqual(world.defaults.string(forKey: AppLanguage.storageKey), "en")
        prepare("-ui-testing", "-ui-testing-welcome")
        XCTAssertFalse(AppSettings(defaults: world.defaults).hasSeenOnboarding)
        XCTAssertTrue(try world.repository.medications().isEmpty)
    }

    func testStartingWithASituationOrAMethod() throws {
        prepare("-ui-testing", "-ui-testing-situation", "pregnant", "-ui-testing-method", "pill")
        XCTAssertEqual(try world.repository.stages().map(\.situation), [.pregnant])
        XCTAssertEqual(try world.repository.birthControl().map(\.method), [.pill])
        // The next launch can go on from there.
        prepare("-ui-testing", "-ui-testing-keep")
        XCTAssertEqual(try world.repository.stages().count, 1)
    }

    func testTheStorageCanBeTakenAway() {
        UITestSetup.finish(arguments: ["-ui-testing"], persistence: world.persistence)
        XCTAssertTrue(world.repository.save(DayEntry(day: TestWorld.today, pain: 1)))
        UITestSetup.finish(arguments: ["-ui-testing-broken"], persistence: world.persistence)
        XCTAssertFalse(world.repository.save(DayEntry(day: TestWorld.today, pain: 2)))
    }

    func testFilesThatAreAlreadyPicked() async throws {
        XCTAssertNil(UITestSetup.fileToImport(arguments: []))
        let importing = try XCTUnwrap(UITestSetup.fileToImport(arguments: ["-ui-testing-import"]))
        let log = try await ImportService.read(importing)
        XCTAssertEqual(log.entries.count, 2)
        XCTAssertEqual(log.skipped, ["sex: partner": 1])

        let nothing = await UITestSetup.fileToRestore(arguments: [])
        XCTAssertNil(nothing)
        let picked = await UITestSetup.fileToRestore(arguments: ["-ui-testing-restore"])
        let backup = try await BackupService.open(
            Data(contentsOf: XCTUnwrap(picked)),
            password: UITestSetup.backupPassword
        )
        XCTAssertEqual(backup.entries.map(\.day), [.today - 400, .today])
    }

    func testAnOldDatabaseCanBeLeftBehind() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("CycleOne.sqlite")
        UITestSetup.finish(arguments: ["-ui-testing-kept"], persistence: world.persistence, storeURL: url)
        XCTAssertEqual(PersistenceController.keptFolders(beside: url).count, 1)
    }
}
