//
//  ImportTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class ImportTests: XCTestCase {
    private func day(_ text: String) throws -> CalendarDay {
        try XCTUnwrap(CalendarDay(isoString: text))
    }

    private func read(_ text: String) throws -> ImportedLog {
        try ImportService.plain(Data(text.utf8))
    }

    // MARK: Clue

    func testClue() throws {
        let log = try read("""
        [{"date":"2026-03-01","type":"period","value":{"option":"heavy"}},
         {"date":"2026-03-01","type":"pain","value":[{"option":"period_cramps"},{"option":"headache"}]},
         {"date":"2026-03-01","type":"feelings","value":[{"option":"mood_swings"},{"option":"sad"}]},
         {"date":"2026-03-02","type":"period","value":{"option":"very_heavy"}},
         {"date":"2026-03-02","type":"spotting","value":{"option":"red"}},
         {"date":"2026-03-03","type":"period","value":{"option":"light"}},
         {"date":"2026-03-04","type":"period","value":{"option":"medium"}},
         {"date":"2026-03-05","type":"spotting","value":{"option":"brown"}},
         {"date":"2026-03-14","type":"bbt","value":{"celsius":36.61,"excluded":false}},
         {"date":"2026-03-15","type":"bbt","value":{"celsius":36.9,"excluded":true}},
         {"date":"2026-03-16","type":"bbt","value":{"celsius":12.0}},
         {"date":"2026-03-16","type":"collection_method","value":[{"option":"pad"},{"option":"pad"}]},
         {"date":"2026-03-16","type":"weight","value":{"kilograms":60}},
         {"date":"sometime","type":"period","value":{"option":"heavy"}},
         {"type":"period"}]
        """)
        XCTAssertEqual(log.source, .clue)
        XCTAssertEqual(log.source.title, "Clue")
        XCTAssertEqual(try log.entries[day("2026-03-01")], try DayEntry(
            day: day("2026-03-01"), flow: .heavy, mood: .sad, symptoms: ["cramps", "headache", "mood_swings"]
        ))
        XCTAssertEqual(try (1 ... 5).map { try log.entries[day("2026-03-0\($0)")]?.flow }, [
            .heavy, .heavy, .light, .medium, .spotting,
        ])
        XCTAssertEqual(try log.entries[day("2026-03-14")]?.temperature, 36.61)
        XCTAssertEqual(try log.entries[day("2026-03-15")]?.ignoresTemperature, true)
        XCTAssertNil(try log.entries[day("2026-03-16")])
        XCTAssertEqual(log.skipped, ["collection_method: pad": 2])
        XCTAssertEqual(log.days, try day("2026-03-01") ... day("2026-03-15"))
    }

    /// Every word the table knows ends up somewhere.
    func testEverythingClueCallsByNameIsUsed() throws {
        let words = [
            "period": ["spotting"], "pain": ["cramps", "lower_back", "breast_tenderness", "tender_breasts", "migraine",
                                             "leg", "joint"],
            "feelings": ["happy", "angry", "anxious", "indifferent"], "energy": ["energetic", "tired", "exhausted"],
            "sex_life": ["protected", "unprotected", "masturbation", "high_sex_drive"],
            "discharge": ["none", "sticky", "creamy", "egg_white"], "digestion": ["nauseous", "bloated"],
            "skin": ["acne"],
            "tests": ["ovulation_positive", "ovulation_negative", "pregnancy_positive", "pregnancy_negative"],
            "birth_control_pill": ["taken"],
        ]
        for (type, options) in words {
            for option in options {
                let log = try read(#"[{"date":"2026-03-01","type":"\#(type)","value":["\#(option)"]}]"#)
                XCTAssertEqual(log.entries.count, 1, "\(type).\(option)")
                XCTAssertTrue(log.skipped.isEmpty)
            }
        }
        let both = try read(#"[{"date":"2026-03-01","type":"sex_life","value":["protected","masturbation"]}]"#)
        XCTAssertEqual(both.entries.values.first?.intimacy, .protected)
    }

    func testTheOlderClueBackup() throws {
        let log = try read("""
        {"data":[{"day":"2020-01-05T00:00:00Z","period":"medium","pain":["cramps","headache"],"tags":["Party"]},
                 {"period":"heavy"}]}
        """)
        XCTAssertEqual(try log.entries, try [day("2020-01-05"): DayEntry(
            day: day("2020-01-05"), flow: .medium, symptoms: ["cramps", "headache"]
        )])
        XCTAssertEqual(log.skipped, ["tags: Party": 1])
    }

    // MARK: Flo

    func testFlo() throws {
        let log = try read("""
        {"operationalData":{
          "cycles":[{"period_start_date":"2026-01-10 00:00:00","period_end_date":"2026-01-13 00:00:00"},
                    {"period_start_date":"2026-02-07"},
                    {"period_start_date":"2026-03-01","period_end_date":"2026-12-01"},
                    {"period_end_date":"2026-05-01"}],
          "point_events_manual_v2":[
            {"date":"2026-01-22","category":"OvulationTest","subcategory":"Positive"},
            {"date":"2026-01-20","category":"OvulationTest","subcategory":"Negative"},
            {"date":"2026-01-21","category":"Mood","subcategory":"Happy"},
            {"date":"2026-01-21","category":"Water"},
            {"category":"Mood"}]}}
        """)
        XCTAssertEqual(log.source, .flo)
        XCTAssertEqual(log.entries.values.filter { $0.flow == .medium }.count, 4 + 1 + 15)
        XCTAssertEqual(try log.entries[day("2026-01-22")]?.ovulationTest, .positive)
        XCTAssertEqual(try log.entries[day("2026-01-20")]?.ovulationTest, .negative)
        XCTAssertEqual(log.skipped, ["Mood: Happy": 1, "Water": 1])
    }

    // MARK: drip

    func testDrip() throws {
        let header = "date,temperature.value,temperature.exclude,temperature.note,bleeding.value,bleeding.exclude,"
            + "mucus.texture,sex.solo,sex.partner,sex.none,pain.cramps,mood.happy,mood.energetic,mood.fatigue,"
            + "note.value,sex.condom"
        let rows = [
            "2026-04-01,36.45,false,,3,false,,,,,true,,,true,\"Bad, but \"\"fine\"\"\nlater\"",
            "2026-04-02,36.6,true,Late night,2,false,,,true,true,,true,true,,",
            "2026-04-03,,,,1,,1,,true,,,,,,",
            "2026-04-04,,,,0,,2,true,,,,,,,",
            "2026-04-05,,,,2,true,0,,,,,,,,",
            "2026-04-06,,,,9,,,,,,,,,,",
            "2026-04-07,,,,,,,,true,,,,,,,true",
            "never,36.5,,,,,,,,,,,,,",
        ]
        let log = try read("\u{FEFF}" + ([header] + rows).joined(separator: "\r\n") + "\r\n")
        XCTAssertEqual(log.source, .drip)
        func entry(_ number: Int) throws -> DayEntry? {
            try log.entries[day("2026-04-0\(number)")]
        }
        XCTAssertEqual(try entry(1), try DayEntry(
            day: day("2026-04-01"), flow: .heavy, symptoms: ["cramps", "fatigue"], temperature: 36.45,
            notes: "Bad, but \"fine\"\nlater"
        ))
        XCTAssertEqual(try entry(2), try DayEntry(
            day: day("2026-04-02"), flow: .medium, mood: .happy, energy: .high, temperature: 36.6,
            ignoresTemperature: true, intimacy: .unprotected, notes: "Late night"
        ))
        XCTAssertEqual(try entry(3), try DayEntry(
            day: day("2026-04-03"), flow: .light, cervicalFluid: .creamy
        ))
        XCTAssertEqual(try entry(4), try DayEntry(
            day: day("2026-04-04"), flow: .spotting, cervicalFluid: .eggWhite, intimacy: .solo
        ))
        XCTAssertEqual(try entry(5), try DayEntry(day: day("2026-04-05"), flow: .spotting, cervicalFluid: .dry))
        XCTAssertNil(try entry(6))
        XCTAssertEqual(try entry(7), try DayEntry(day: day("2026-04-07"), intimacy: .protected))
        XCTAssertEqual(log.entries.count, 6)
        // On the third nothing says whether there was protection, so nothing is claimed.
        XCTAssertEqual(log.skipped, ["sex: partner": 1])
    }

    func testSpreadsheetCells() {
        XCTAssertEqual(CSVReader.rows(in: "a,b\n\"c,\"\"d\"\"\",\n\n\"\",e"), [["a", "b"], ["c,\"d\"", ""], ["", "e"]])
        XCTAssertEqual(CSVReader.rows(in: ""), [])
    }

    // MARK: Apple Health

    private func health(_ records: [HealthRecord]) -> [DayEntry] {
        ImportService.appleHealth(records).entries.values.sorted { $0.day < $1.day }
    }

    private func record(_ type: String, _ value: String, day: Int = 1, unit: String = "") -> HealthRecord {
        HealthRecord(type: type, value: value, unit: unit, start: "2026-05-0\(day) 07:00:00 +0800")
    }

    func testAppleHealth() throws {
        func only(_ records: HealthRecord...) -> DayEntry? {
            health(records).first
        }
        let flow = "HKCategoryValueVaginalBleeding"
        XCTAssertEqual(only(record("MenstrualFlow", flow + "Light"))?.flow, .light)
        XCTAssertEqual(only(record("MenstrualFlow", flow + "Medium"))?.flow, .medium)
        XCTAssertEqual(only(record("MenstrualFlow", flow + "Unspecified"))?.flow, .medium)
        XCTAssertNil(only(record("MenstrualFlow", flow + "None")))
        // The heaviest reading of a day wins, whatever order they come in.
        for values in [["Light", "Heavy", "Light"], ["Heavy", "Light", "None"]] {
            XCTAssertEqual(health(values.map { record("MenstrualFlow", flow + $0) }).first?.flow, .heavy)
        }
        XCTAssertEqual(only(record("IntermenstrualBleeding", "HKCategoryValueNotApplicable"))?.flow, .spotting)
        XCTAssertEqual(
            only(record("MenstrualFlow", flow + "Light"), record("IntermenstrualBleeding", ""))?.flow,
            .light
        )
        XCTAssertEqual(only(record("BasalBodyTemperature", "36.55", unit: "degC"))?.temperature, 36.55)
        let converted = try XCTUnwrap(only(record("BasalBodyTemperature", "98.6", unit: "degF"))?.temperature)
        XCTAssertEqual(converted, 37, accuracy: 0.001)
        let test = "HKCategoryValueOvulationTestResult"
        let surge = test + "LuteinizingHormoneSurge"
        XCTAssertEqual(only(record("OvulationTestResult", surge))?.ovulationTest, .positive)
        XCTAssertEqual(only(record("OvulationTestResult", test + "Negative"))?.ovulationTest, .negative)
        XCTAssertNil(only(record("OvulationTestResult", test + "Indeterminate")))
        XCTAssertEqual(only(record("PregnancyTestResult", "XPositive"))?.pregnancyTest, .positive)
        XCTAssertEqual(only(record("PregnancyTestResult", "XNegative"))?.pregnancyTest, .negative)
        XCTAssertNil(only(record("PregnancyTestResult", "XIndeterminate")))
        XCTAssertEqual(only(record("CervicalMucusQuality", "XEggWhite"))?.cervicalFluid, .eggWhite)
        XCTAssertEqual(only(record("CervicalMucusQuality", "XWatery"))?.cervicalFluid, .watery)
        XCTAssertEqual(only(record("Acne", "HKCategoryValueSeverityMild"))?.symptoms, ["acne"])
        XCTAssertNil(only(record("Acne", "HKCategoryValueSeverityNotPresent")))
        XCTAssertTrue(health([HealthRecord(type: "Acne", value: "", unit: "", start: "?")]).isEmpty)

        var activity = record("SexualActivity", "HKCategoryValueNotApplicable")
        XCTAssertNil(only(activity))
        activity.isProtected = true
        XCTAssertEqual(only(activity)?.intimacy, .protected)
        activity.isProtected = false
        XCTAssertEqual(only(activity)?.intimacy, .unprotected)
    }

    /// Symptoms from Health have to be ones the app has.
    func testHealthSymptomsExistHere() {
        let known = Set(SymptomType.builtIn.map(\.id))
        XCTAssertTrue(known.isSuperset(of: HealthExportReader.symptoms.values))
    }
}

/// Reading files from disk, and the page that shows what's in them.
@MainActor
final class ImportFileTests: XCTestCase {
    private var world = TestWorld()

    override func setUp() async throws {
        world = TestWorld()
    }

    override func tearDown() async throws {
        TemporaryFiles.clear()
    }

    private func file(_ text: String, _ name: String = "export.txt") throws -> URL {
        try TemporaryFiles.write(Data(text.utf8), name: name)
    }

    private func error(reading url: URL) async -> ImportError? {
        do {
            _ = try await ImportService.read(url)
            return nil
        } catch {
            return error as? ImportError
        }
    }

    private let health = """
    <?xml version="1.0" encoding="UTF-8"?>
    <HealthData locale="en_PH">
     <Record type="HKQuantityTypeIdentifierStepCount" value="4000" unit="count" 
      startDate="2026-05-01 08:00:00 +0800">
      <MetadataEntry key="HKSexualActivityProtectionUsed" value="1"/>
     </Record>
     <Record type="HKCategoryTypeIdentifierMenstrualFlow" startDate="2026-05-01 08:00:00 +0800"
      value="HKCategoryValueVaginalBleedingHeavy"/>
     <Record type="HKCategoryTypeIdentifierSexualActivity" startDate="2026-05-12 23:00:00 +0800"
      value="HKCategoryValueNotApplicable">
      <MetadataEntry key="HKWasUserEntered" value="1"/>
      <MetadataEntry key="HKSexualActivityProtectionUsed" value="1"/>
     </Record>
     <Record type="HKQuantityTypeIdentifierBasalBodyTemperature" unit="degC" value="36.4"
      startDate="2026-05-12 06:00:00 +0800"/>
     <Record/>
     <Record type="HKCategoryTypeIdentifierNausea"/>
    </HealthData>
    """

    func testAHealthExport() async throws {
        let log = try await ImportService.read(file(health, "export.xml"))
        XCTAssertEqual(log.source, .appleHealth)
        let entries = log.entries.values.sorted { $0.day < $1.day }
        XCTAssertEqual(entries.map(\.flow), [.heavy, .none])
        XCTAssertEqual(entries[1].intimacy, .protected)
        XCTAssertEqual(entries[1].temperature, 36.4)
    }

    /// A file cut short, by a full disk for example, still has everything up to that point.
    func testACutHealthExportGivesWhatItHas() async throws {
        let cut = String(health.prefix(700))
        let log = try await ImportService.read(file(cut))
        XCTAssertEqual(log.entries.count, 2)
    }

    func testFilesThatCannotBeUsed() async throws {
        let cases: [(String, ImportError)] = [
            ("PK\u{3}\u{4}zip", .zipped),
            ("<html", .unknownFormat),
            ("hello", .unknownFormat),
            ("{\"other\":1}", .unknownFormat),
            ("[1,2]", .unknownFormat),
            ("[]", .empty),
            ("date,bleeding.value\n", .empty),
            ("", .unknownFormat),
        ]
        for (text, expected) in cases {
            let failure = try await error(reading: file(text))
            XCTAssertEqual(failure, expected, text)
        }
        let huge = TemporaryFiles.folder.appendingPathComponent("huge")
        _ = try file("", "huge")
        let handle = try FileHandle(forWritingTo: huge)
        try handle.truncate(atOffset: 50_000_001)
        try handle.close()
        let failure = await error(reading: huge)
        XCTAssertEqual(failure, .unknownFormat)
        XCTAssertEqual(Set([ImportError.zipped, .unknownFormat, .empty].map(\.message)).count, 3)
    }

    // MARK: The page

    private let clue = """
    [{"date":"2026-05-01","type":"period","value":{"option":"heavy"}},
     {"date":"2026-05-02","type":"period","value":{"option":"light"}},
     {"date":"2026-05-02","type":"music","value":{"option":"jazz"}},
     {"date":"2026-05-02","type":"music","value":{"option":"rock"}},
     {"date":"2026-05-01","type":"music","value":{"option":"rock"}}]
    """

    func testNothingIsAddedBeforeItWasShown() async throws {
        let model = ImportModel()
        await model.receive(.failure(CocoaError(.userCancelled)))
        XCTAssertNil(model.message)
        model.add(to: world.store)
        XCTAssertTrue(world.store.entries.isEmpty)

        try await model.receive(.success(file(clue)))
        let log = try XCTUnwrap(model.log)
        XCTAssertTrue(world.store.entries.isEmpty)
        XCTAssertFalse(model.isReading)
        XCTAssertEqual(ImportView.span(of: log), "May 1, 2026 to May 2, 2026")
        XCTAssertEqual(ImportView.span(of: ImportedLog(source: .flo)), "")
        XCTAssertEqual(ImportView.skipped(in: log), "music: rock (2), music: jazz (1)")

        // A day that's logged here already keeps what it says and only gains what it lacks.
        let first = try XCTUnwrap(CalendarDay(isoString: "2026-05-01"))
        world.store.save(DayEntry(day: first, saidNoFlow: true, notes: "mine"))
        model.add(to: world.store)
        XCTAssertEqual(model.message, "2 days added.")
        XCTAssertTrue(model.isDone)
        XCTAssertNil(model.log)
        XCTAssertTrue(world.store.entry(on: first).saidNoFlow)
        XCTAssertEqual(world.store.entry(on: first).notes, "mine")
        XCTAssertEqual(world.store.entry(on: first + 1).flow, .light)

        world.store.takeBack()
        XCTAssertEqual(world.store.entries.count, 1)
    }

    func testAPickedFileIsReadOnItsOwn() async throws {
        let model = ImportModel()
        try model.start(.success(file(clue)))
        let isRead = expectation(for: NSPredicate { _, _ in model.log != nil }, evaluatedWith: nil)
        await fulfillment(of: [isRead], timeout: 10)
        XCTAssertThrowsError(try ImportService.plain(Data("hello".utf8)))
    }

    func testTroubleIsReported() async throws {
        let model = ImportModel()
        try await model.receive(.success(file("nothing")))
        XCTAssertEqual(model.message, ImportError.unknownFormat.message)
        await model.receive(.success(URL(fileURLWithPath: "/nowhere")))
        XCTAssertEqual(model.message, ImportError.unknownFormat.message)

        let broken = TestWorld(isBroken: true)
        try await model.receive(.success(file(clue)))
        XCTAssertNil(model.message)
        model.add(to: broken.store)
        XCTAssertEqual(model.message, L10n["common.save_failed"])
        XCTAssertFalse(model.isDone)
        XCTAssertNil(broken.store.trouble)
    }
}
