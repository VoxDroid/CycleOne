//
//  AppTestCase.swift
//  CycleOneUITests
//

import XCTest

/// Starts the app with a known log and gives tests short ways to find and press things.
@MainActor
class AppTestCase: XCTestCase {
    let app = XCUIApplication()
    /// Days are counted from the launch, so a test that runs past midnight still finds the day it means.
    private var launched = Date()

    override func setUp() async throws {
        continueAfterFailure = false
        launched = Date()
        // Permission questions can cover the app at any time.
        addUIInterruptionMonitor(withDescription: "System alert") { alert in
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
            return true
        }
    }

    func launch(_ options: String...) {
        app.launchArguments = ["-ui-testing"] + options
        launched = Date()
        app.launch()
    }

    // MARK: Finding

    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func text(containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    @discardableResult
    func see(
        _ element: XCUIElement,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(element) didn't appear", file: file, line: line)
        return element
    }

    /// Scrolls until the element can be pressed, and is clear of the bars at the edges.
    /// Rows that are off the screen may not exist yet, so it looks further down first and then all the way up.
    func scroll(to element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let height = app.windows.firstMatch.frame.height
        // A closing menu or keyboard can be in the way for a moment.
        if element.exists, !element.isHittable { sleep(1) }
        // A finger on the keyboard scrolls nothing.
        let low = app.keyboards.firstMatch.exists ? 0.5 : 0.65
        var last: CGFloat?
        for attempt in 0 ..< 24 {
            if element.exists, element.isHittable {
                let place = element.frame.midY
                // At the end of a page it can't get any higher.
                if place < height - 190 || place == last { return }
                last = place
            }
            let goesUp = element.exists && !element.frame.isEmpty ? element.frame.midY < 110 : attempt >= 9
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: goesUp ? low - 0.3 : low))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: goesUp ? low : low - 0.3))
            start.press(forDuration: 0.02, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) can't be reached", file: file, line: line)
    }

    func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = element(id)
        _ = found.waitForExistence(timeout: 4)
        scroll(to: found, file: file, line: line)
        found.tap()
    }

    // MARK: Controls

    /// Presses the switch itself, since pressing the middle of the row does nothing.
    func flip(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let toggle = app.switches.matching(identifier: id).firstMatch
        _ = toggle.waitForExistence(timeout: 4)
        scroll(to: toggle, file: file, line: line)
        let before = toggle.value as? String ?? ""
        let inner = toggle.switches.firstMatch
        // A sheet that is still closing swallows the first press.
        for _ in 0 ..< 2 where toggle.value as? String == before {
            if inner.exists { inner.tap() } else { toggle.tap() }
            _ = becomes(toggle, "value != '\(before)'", timeout: 4)
        }
        XCTAssertNotEqual(toggle.value as? String, before, file: file, line: line)
    }

    func step(_ id: String, up isUp: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["\(id)-\(isUp ? "Increment" : "Decrement")"].firstMatch
        _ = button.waitForExistence(timeout: 4)
        scroll(to: button, file: file, line: line)
        button.tap()
    }

    func pick(_ option: String, in id: String, file: StaticString = #filePath, line: UInt = #line) {
        press(id, file: file, line: line)
        let choice = app.buttons[option].firstMatch
        // A menu that is still closing swallows the press that should open the next one.
        if !choice.waitForExistence(timeout: 5) { press(id, file: file, line: line) }
        see(choice, file: file, line: line).tap()
        _ = choice.waitForNonExistence(timeout: 3)
    }

    func type(_ words: String, into id: String, file: StaticString = #filePath, line: UInt = #line) {
        press(id, file: file, line: line)
        element(id).typeText(words)
    }

    /// What VoiceOver reads for the dial after its name.
    var dial: String {
        see(element("CycleDial"), timeout: 30).value as? String ?? ""
    }

    func wait(for element: XCUIElement, toBe condition: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(becomes(element, condition, timeout: 8), condition, file: file, line: line)
    }

    private func becomes(_ element: XCUIElement, _ condition: String, timeout: TimeInterval) -> Bool {
        let isMet = XCTNSPredicateExpectation(predicate: NSPredicate(format: condition), object: element)
        return XCTWaiter().wait(for: [isMet], timeout: timeout) == .completed
    }

    /// Files leave through the share sheet of iOS, which looks a little different in every version.
    func closeShareSheet(file: StaticString = #filePath, line: UInt = #line) {
        let sheet = app.otherElements["ActivityListView"].firstMatch
        see(sheet, timeout: 30, file: file, line: line)
        let close = app.buttons.matching(
            NSPredicate(format: "identifier == 'header.closeButton' OR label == 'Close'")
        ).firstMatch
        // The sheet ignores presses until it has filled itself.
        for _ in 0 ..< 3 where sheet.exists {
            if close.waitForExistence(timeout: 3) {
                close.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
            }
            _ = sheet.waitForNonExistence(timeout: 5)
        }
        XCTAssertFalse(sheet.exists, "The share sheet stays open", file: file, line: line)
    }

    func allowNotifications() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    enum Tab: Int {
        case today, calendar, insights, settings
    }

    func open(_ tab: Tab) {
        let button = see(app.tabBars.buttons.element(boundBy: tab.rawValue))
        button.tap()
        // A page that is still closing swallows the press.
        if !becomes(button, "isSelected == true", timeout: 3) { button.tap() }
    }

    func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// `2026-12-31` for a day counted from today, the way the app names calendar days.
    func day(_ offset: Int) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let date = calendar.date(byAdding: .day, value: offset, to: launched) ?? launched
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// "Dec 31, 2026" for a day counted from today, the way the app writes dates in English.
    func dateText(_ offset: Int) -> String {
        let date = Calendar(identifier: .gregorian).date(byAdding: .day, value: offset, to: launched) ?? launched
        return date.formatted(.dateTime.year().month(.abbreviated).day().locale(Locale(identifier: "en")))
    }

    func isEnabled(_ id: String) -> Bool {
        see(app.buttons[id].firstMatch).isEnabled
    }

    func isSelected(_ id: String) -> Bool {
        element(id).isSelected
    }

    func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
