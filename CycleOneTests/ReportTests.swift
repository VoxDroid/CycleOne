//
//  ReportTests.swift
//  CycleOneTests
//

@testable import CycleOne
import PDFKit
import XCTest

@MainActor
final class ReportServiceTests: XCTestCase {
    private var world = TestWorld()

    override func setUp() async throws {
        world = TestWorld()
        world.logPeriods(startingDaysAgo: [94, 64, 36, 8])
        world.log(daysAgo: 64) { $0.pain = 8 }
        world.log(daysAgo: 63) { $0.symptoms = ["cramps"] }
        world.log(daysAgo: 35) { $0.symptoms = ["cramps"] }
        world.log(daysAgo: 7) { $0.notes = "Slept badly" }
        world.store.saveMedication(MedicationItem(id: UUID(), name: "Iron", detail: "65 mg"))
        world.store.saveMedication(MedicationItem(id: UUID(), name: "Zinc"))
    }

    func testContent() {
        let content = ReportContent(store: world.store, cycleCount: 3, includesNotes: false)
        XCTAssertEqual(content.subtitle, "Mar 13, 2026 to Jun 15, 2026")
        XCTAssertEqual(content.facts.map(\.value), ["29 days", "28 and 30 days", "5 days", "Jun 7, 2026", "8/10"])
        XCTAssertEqual(content.cycles.map(\.cells), [
            ["Jun 7, 2026", "In progress", "5 days", "–", "Not logged"],
            ["May 10, 2026", "28 days", "5 days", "–", "Not logged"],
            ["Apr 12, 2026", "28 days", "5 days", "–", "8/10"],
            ["Mar 13, 2026", "30 days", "5 days", "–", "Not logged"],
        ])
        XCTAssertEqual(content.symptoms.map(\.cells), [["Cramps", "2 days", "Logged: 2 days"]])
        XCTAssertEqual(content.medications, ["Iron, 65 mg", "Zinc"])
        XCTAssertTrue(content.notes.isEmpty)
    }

    /// The figures on top are about the cycles listed below them, and what was left out says so.
    func testWhatWasLeftOutIsMarked() throws {
        world.log(daysAgo: 50) { $0.flow = .light }
        try world.store.setExcluded(true, cycle: XCTUnwrap(world.store.cycles.first))
        world.store.setSituation(.perimenopause, from: TestWorld.today)
        world.store.saveBirthControl(BirthControlPlan(method: .copperIUD, start: TestWorld.today - 14))
        let content = ReportContent(store: world.store, cycleCount: 12, includesNotes: false)
        XCTAssertEqual(content.cycles.map { $0.cells[1] }, ["In progress", "28 days", "28 days", "30 days, left out"])
        XCTAssertEqual(content.cycles.map { $0.cells[3] }, ["–", "–", "1 day", "–"])
        XCTAssertEqual(content.facts[1].value, "28 and 28 days")
        XCTAssertEqual(content.facts.suffix(2).map(\.value), ["Perimenopause", "Copper IUD, since Jun 1, 2026"])
    }

    func testNotesGoInOnlyWhenAsked() {
        let content = ReportContent(store: world.store, cycleCount: 3, includesNotes: true)
        XCTAssertEqual(content.notes.map(\.cells), [["Jun 8, 2026", "Slept badly"]])
    }

    func testAnEmptyLogStillMakesAReport() {
        let content = ReportContent(store: TestWorld().store, cycleCount: 6, includesNotes: true)
        XCTAssertEqual(content.facts.map(\.label), ["Worst pain logged"])
        XCTAssertTrue(content.cycles.isEmpty)
    }

    private func keep(_ image: UIImage?, as name: String) {
        guard let image else { return }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testThePDFSaysWhatTheContentSays() throws {
        let content = ReportContent(store: world.store, cycleCount: 6, includesNotes: true)
        let document = try XCTUnwrap(PDFDocument(data: ReportRenderer().render(content)))
        let text = document.string ?? ""
        for expected in ["Report for a doctor", "In progress", "Cramps", "Iron, 65 mg", "Slept badly"] {
            XCTAssertTrue(text.contains(expected), expected)
        }
        XCTAssertEqual(document.pageCount, 1)
        keep(document.page(at: 0)?.thumbnail(of: CGSize(width: 1190, height: 1684), for: .mediaBox), as: "report")
    }

    func testALongReportRunsOverSeveralPages() throws {
        var content = ReportContent(store: world.store, cycleCount: 6, includesNotes: false)
        content.notes = (1 ... 60).map {
            ReportContent.Row(cells: ["Day \($0)", String(repeating: "A long note. ", count: 20) + "End \($0)."])
        }
        let document = try XCTUnwrap(PDFDocument(data: ReportRenderer().render(content)))
        XCTAssertGreaterThan(document.pageCount, 2)
        XCTAssertTrue(document.string?.contains("End 60.") == true)
    }

    func testTheFileIsReadyToShare() throws {
        let url = try ReportView.file(for: world.store, cycleCount: 3, includesNotes: true)
        XCTAssertEqual(url.lastPathComponent, "CycleOne 2026-06-15.pdf")
        XCTAssertNotNil(PDFDocument(url: url))
    }
}
