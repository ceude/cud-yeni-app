import XCTest

/// Uses the app the way a person does: real taps on the simulator, over and over, on every kind of control.
final class Taps: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = true }

    private func start(_ more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_DE", "-welcomed", "YES", "-units", "cm", "-paper", "a4"] + more
        app.launch()
    }
    private func shoot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    private func tap(_ name: String, _ line: UInt = #line) {
        let b = app.buttons[name].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 15), "no button \(name)", line: line)
        b.tap()
    }
    private func chosen(_ name: String) -> Bool {
        let b = app.buttons[name].firstMatch, end = Date().addingTimeInterval(4)
        while Date() < end { if b.isSelected { return true }; usleep(150_000) }
        return b.isSelected
    }
    /// Taps through a row of choices in an order that visits each of them more than once.
    private func walk(_ names: [String], _ what: String, _ line: UInt = #line) {
        for (i, n) in names.enumerated() {
            tap(n, line)
            if !chosen(n) { shoot("\(what)-\(i)-stuck"); XCTFail("\(what): tap \(i + 1) on \(n) did nothing", line: line) }
        }
    }
    private func openTote() {
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tote bag'")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 40)); tile.tap()
        XCTAssertTrue(app.buttons["Details"].waitForExistence(timeout: 15))
    }

    func testSeamFromHome() {
        start(); openTote(); tap("Details")
        walk(["1.5 cm", "7 mm", "1 cm", "1.5 cm", "1 cm", "7 mm"], "seam")
        shoot("seam")
    }
    func testSeamOfSavedBag() {
        start(); openTote(); tap("Save"); tap("Details")
        walk(["7 mm", "1.5 cm", "1 cm", "7 mm"], "seam saved")
    }
    func testSeamInInches() {
        start(["-units", "inch"]); openTote(); tap("Details")
        walk(["1/4″", "1/2″", "3/8″", "1/4″"], "seam inch")
    }
    func testSeamWhileLookingInside() {
        start(); openTote(); tap("Look inside"); tap("Details")
        walk(["1.5 cm", "7 mm", "1 cm"], "seam inside")
        tap("Unfold")
        walk(["1.5 cm", "7 mm", "1 cm"], "seam unfolded")
    }
    func testSwitches() {
        start(); openTote(); tap("Details")
        for name in ["Inner pocket", "Webbing straps", "Lined"] {
            let s = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(s.waitForExistence(timeout: 5), name)
            for _ in 0..<4 {
                let old = s.value as? String
                s.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
                usleep(900_000)
                XCTAssertNotEqual(s.value as? String, old, "\(name) did not switch")
            }
        }
        walk(["7 mm", "1.5 cm", "1 cm"], "seam after switches")
    }
    func testFabricAndSheets() {
        start(); openTote(); tap("Fabric")
        walk(["Lining", "Outer fabric", "Lining", "Outer fabric"], "cloth")
        tap("Get the pattern")
        walk(["Fabric", "Sewing", "Pieces", "Fabric"], "sheets")
        walk(["110 cm", "150 cm", "140 cm", "110 cm"], "fabric width")
        tap("Print or save")
        walk(["Letter", "A3", "A4", "Letter"], "paper")
        shoot("paper")
    }
}
