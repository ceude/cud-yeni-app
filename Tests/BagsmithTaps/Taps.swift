import XCTest

/// Uses the app the way a person does: real taps on the simulator, over and over, on every kind of control.
final class Taps: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = true }

    private func start(_ more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_DE", "-welcomed", "YES", "-units", "cm", "-paper", "a4", "-calm", "YES"] + more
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
    private func walk(_ names: [String], _ what: String, words: Bool = false, _ line: UInt = #line) {
        for (i, n) in names.enumerated() {
            tap(n, line)
            if !chosen(n) { shoot("\(what)-\(i)-stuck"); XCTFail("\(what): tap \(i + 1) on \(n) did nothing", line: line) }
            if let seen = marked(Array(Set(names)), words), seen != n { shoot("\(what)-\(i)-pill"); XCTFail("\(what): tap \(i + 1) on \(n), but the mark is at \(seen)", line: line) }
        }
    }
    /// Which choice the white pill really lies under, or which word has the line, read from the picture itself.
    private func marked(_ names: [String], _ words: Bool) -> String? {
        usleep(700_000)
        let shot = app.screenshot().image, all = app.frame
        guard let cg = shot.cgImage, all.width > 0 else { return nil }
        let k: CGFloat = CGFloat(cg.width) / all.width
        var best: (String, Int)?
        for n in names {
            let f = app.buttons[n].firstMatch.frame
            // the line is thin: a tall narrow piece below the word is squeezed into one dot
            let x = Int((words ? f.midX : f.minX + f.width * 0.1) * k), y = Int((words ? f.midY + 11 : f.midY) * k)
            guard let dot = cg.cropping(to: CGRect(x: x, y: y, width: 1, height: words ? Int(9 * k) : 1)) else { continue }
            var px: [UInt8] = [0, 0, 0, 0]
            guard let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            c.draw(dot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let light = Int(px[0]) + Int(px[1]) + Int(px[2]), mark = words ? 766 - light : light
            if mark > (best?.1 ?? 0) { best = (n, mark) }
        }
        return best?.0
    }
    /// The part of the screen between two heights, looked at in small squares: how many are pure black, and how many are not background.
    private func look(_ from: CGFloat, _ to: CGFloat) -> (black: Int, seen: Int) {
        guard let cg = app.screenshot().image.cgImage else { return (0, 0) }
        let h = CGFloat(cg.height), n = 60
        guard let part = cg.cropping(to: CGRect(x: 0, y: h * from, width: CGFloat(cg.width), height: h * (to - from))) else { return (0, 0) }
        var px = [UInt8](repeating: 0, count: n * n * 4)
        px.withUnsafeMutableBytes { b in
            let c = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.interpolationQuality = .medium
            c?.draw(part, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        var black = 0, seen = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let light = Int(px[i]) + Int(px[i + 1]) + Int(px[i + 2])
            if light < 9 { black += 1 }
            if light < 660 { seen += 1 }
        }
        return (black, seen)
    }
    /// A phone that cannot draw a single picture: the bags as they come are there all the same, and nowhere is a black box.
    func testPicturesOnABusyPhone() {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-demo", "offer", "-broken", "1"]
        app.launch()
        XCTAssertTrue(app.buttons["offer.close"].firstMatch.waitForExistence(timeout: 40), "no offer")
        sleep(4); shoot("busy-offer")
        let offer = look(0.05, 0.4)
        XCTAssertLessThan(offer.black, 8, "something black in the offer"); XCTAssertGreaterThan(offer.seen, 250, "no bags in the offer")
        start(["-broken", "1"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tote bag'")).firstMatch.waitForExistence(timeout: 40))
        sleep(6); shoot("busy-home")
        let home = look(0.25, 0.8)
        XCTAssertLessThan(home.black, 8, "something black at home"); XCTAssertGreaterThan(home.seen, 300, "no bag at home")
        app.swipeUp(); sleep(1); shoot("busy-home-2"); app.swipeUp(); sleep(1); shoot("busy-home-3"); app.swipeDown(); app.swipeDown(); app.swipeDown()
        openTote(); tap("Print or save"); XCTAssertTrue(app.buttons["Print"].waitForExistence(timeout: 10)); sleep(4); shoot("busy-print")
        XCTAssertLessThan(look(0.15, 0.6).black, 8, "something black on the pages")
    }
    private func openTote() {
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tote bag'")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 40)); tile.tap()
        XCTAssertTrue(app.buttons["Details"].waitForExistence(timeout: 15))
    }

    func testSeamFromHome() {
        start(); openTote(); tap("Details")
        walk(["1,5 cm", "7 mm", "1 cm", "1,5 cm", "1 cm", "7 mm"], "seam")
        shoot("seam")
    }
    func testSeamOfSavedBag() {
        start(); openTote(); tap("Save"); tap("Details")
        walk(["7 mm", "1,5 cm", "1 cm", "7 mm"], "seam saved")
    }
    /// As the tester had it: a Turkish phone.
    func testSeamInTurkish() {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-welcomed", "YES", "-units", "cm", "-paper", "a4", "-calm", "YES"]
        app.launch()
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Bez çanta'")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 40)); tile.tap(); tap("Detaylar")
        walk(["1,5 cm", "7 mm", "1,5 cm", "1 cm", "1,5 cm", "7 mm", "1 cm"], "seam tr"); shoot("seam-tr")
        // away and back, then again
        tap("Kumaş"); tap("Detaylar"); walk(["7 mm", "1,5 cm", "1 cm"], "seam tr again")
        app.terminate(); app.launch()
        XCTAssertTrue(tile.waitForExistence(timeout: 40)); tile.tap(); tap("Detaylar"); walk(["1,5 cm", "7 mm", "1 cm"], "seam tr new start")
    }
    /// Every bag, everything unlocked.
    func testSeamOfEveryBag() {
        for id in ["pouch", "cosmetic", "boxy", "drawstring", "basket", "sleeve", "crossbody", "bucket", "gym", "barrel"] {
            start(["-owner", "YES", "-demo", "details", "-pattern", id])
            XCTAssertTrue(app.buttons["7 mm"].firstMatch.waitForExistence(timeout: 40), id)
            walk(["1,5 cm", "7 mm", "1 cm", "1,5 cm"], "seam \(id)")
        }
    }
    func testSeamInInches() {
        start(["-units", "inch"]); openTote(); tap("Details")
        walk(["1/4″", "1/2″", "3/8″", "1/4″"], "seam inch")
    }
    func testSeamWhileLookingInside() {
        start(); openTote(); tap("Look inside"); tap("Details")
        walk(["1,5 cm", "7 mm", "1 cm"], "seam inside")
        tap("Unfold")
        walk(["1,5 cm", "7 mm", "1 cm"], "seam unfolded")
    }
    func testSwitches() {
        start(); openTote(); tap("Details")
        for name in ["Inner pocket", "Webbing straps", "Lined"] {
            let s = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(s.waitForExistence(timeout: 5), name)
            for i in 0..<4 {
                let old = s.value as? String, place = s.frame
                func turned() -> Bool {
                    s.coordinate(withNormalizedOffset: CGVector(dx: i == 2 ? 0.15 : 0.93, dy: 0.5)).tap()
                    let end = Date().addingTimeInterval(6)
                    while Date() < end, s.value as? String == old { usleep(200_000) }
                    return s.value as? String != old
                }
                if turned() { continue }
                // was one tap lost, or is the switch stuck?
                shoot("switch-\(name)")
                let now = s.frame, again = turned()
                XCTFail("\(name) did not switch, \(place) then \(now), next tap \(again ? "works" : "is lost too")")
            }
        }
        walk(["7 mm", "1,5 cm", "1 cm"], "seam after switches")
    }
    func testFullScreenAndBack() {
        start(); openTote()
        let next = app.buttons["Print or save"].firstMatch
        for i in 0..<2 {
            tap("Full screen")
            XCTAssertTrue(app.buttons["Exit full screen"].waitForExistence(timeout: 5)); sleep(1)
            XCTAssertFalse(next.exists && next.isHittable, "the panel is still there")
            // turning the bag must not leave the screen
            let mid = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            mid.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
            mid.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)))
            app.images["Tote bag"].firstMatch.pinch(withScale: 2, velocity: 2); sleep(1)
            shoot("full-\(i)")
            tap("Look inside"); sleep(1); shoot("full-inside-\(i)"); tap("Outside")
            tap("Unfold"); sleep(2); shoot("full-open-\(i)"); tap("Fold")
            tap("Exit full screen"); sleep(1)
            XCTAssertTrue(next.isHittable, "the panel did not come back"); shoot("back-\(i)")
        }
        tap("Details"); walk(["1,5 cm", "7 mm", "1 cm"], "seam after full screen")
    }
    /// Two taps on a corner bring that corner near, two more bring the whole bag back; two fingers do the same.
    func testLookingClosely() {
        start(); openTote(); tap("Full screen"); sleep(2)
        let whole = app.screenshot().pngRepresentation, corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.62))
        shoot("near-0"); corner.doubleTap(); sleep(3)
        XCTAssertNotEqual(app.screenshot().pngRepresentation, whole, "two taps did nothing"); shoot("near-1")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        sleep(2); shoot("near-2"); corner.doubleTap(); sleep(3); shoot("near-3")
        app.images["Tote bag"].firstMatch.pinch(withScale: 4, velocity: 3); sleep(2); shoot("near-4")
        for i in 5...7 { app.images["Tote bag"].firstMatch.pinch(withScale: 0.2, velocity: -3); sleep(2); shoot("near-\(i)") }
        XCTAssertTrue(app.buttons["Exit full screen"].firstMatch.exists, "two fingers on the bag closed the studio")
        tap("Exit full screen"); XCTAssertTrue(app.buttons["Print or save"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<2 { app.images["Tote bag"].firstMatch.pinch(withScale: 0.3, velocity: -3); sleep(2) }
        XCTAssertTrue(app.buttons["Full screen"].firstMatch.isHittable, "two fingers on the bag closed the studio"); shoot("near-8")
    }
    /// The big button leads through every step to printing, and printing is there from the start.
    func testNextStepAndPrint() {
        start(); openTote()
        tap("Print or save"); XCTAssertTrue(app.buttons["Print"].waitForExistence(timeout: 10), "no print sheet in the studio"); shoot("next-print"); tap("Done")
        shoot("next-1"); tap("Choose fabric"); XCTAssertTrue(chosen("Fabric")); shoot("next-2")
        tap("Add details"); XCTAssertTrue(chosen("Details")); shoot("next-3")
        tap("See the pieces"); XCTAssertTrue(chosen("Pieces")); sleep(1); shoot("next-4")
        app.swipeUp(); shoot("next-4b")
        tap("Fabric to buy"); XCTAssertTrue(chosen("Fabric")); sleep(1); shoot("next-5")
        tap("Start sewing"); XCTAssertTrue(chosen("Sewing")); sleep(2); shoot("next-6")
        tap("Print or save"); XCTAssertTrue(app.buttons["Print"].waitForExistence(timeout: 10), "no print sheet at the end"); shoot("next-7")
    }
    private func pull(from a: CGFloat, to b: CGFloat, at y: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: a, dy: y)).press(forDuration: 0.03, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: b, dy: y)), withVelocity: .fast, thenHoldForDuration: 0)
        usleep(900_000)
    }
    /// The white part can be pulled from step to step; the measuring tape keeps its own swipes.
    func testSwipingBetweenSteps() {
        start(); openTote()
        let size = app.buttons["Size"].firstMatch
        XCTAssertTrue(size.isSelected)
        let tape = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Width' AND value CONTAINS 'cm'")).firstMatch
        XCTAssertTrue(tape.waitForExistence(timeout: 5), "no tape")
        let old = tape.value as? String
        tape.swipeLeft(); sleep(1)
        XCTAssertTrue(size.isSelected, "the tape turned the page"); XCTAssertNotEqual(tape.value as? String, old, "the tape did not move")
        let words = app.buttons["Details"].firstMatch.frame.midY / app.frame.height
        let dims = words + 0.045
        pull(from: 0.9, to: 0.15, at: dims); XCTAssertTrue(chosen("Fabric"), "no swipe to the fabric"); shoot("swipe-1")
        let seg = words + 0.05
        pull(from: 0.9, to: 0.15, at: seg); XCTAssertTrue(chosen("Details"), "no swipe to the details"); shoot("swipe-2")
        pull(from: 0.15, to: 0.9, at: seg); XCTAssertTrue(chosen("Fabric"), "no swipe back")
        walk(["Details", "Size", "Details", "Fabric", "Size"], "tabs", words: true)
        tap("Details"); walk(["1,5 cm", "7 mm", "1 cm"], "seam after swiping")
        tap("See the pieces"); XCTAssertTrue(chosen("Pieces")); sleep(1); shoot("swipe-3")
        pull(from: 0.9, to: 0.15, at: 0.45); XCTAssertTrue(chosen("Fabric"), "no swipe to the fabric needed"); shoot("swipe-4")
        pull(from: 0.9, to: 0.15, at: 0.6); XCTAssertTrue(chosen("Sewing"), "no swipe to the sewing"); sleep(2); shoot("swipe-5")
        app.swipeUp(); shoot("swipe-6")
        pull(from: 0.15, to: 0.9, at: 0.5); XCTAssertTrue(chosen("Fabric"), "no swipe back from the sewing")
        walk(["Sewing", "Pieces", "Fabric", "Pieces"], "sheets", words: true)
    }
    /// A bag that is not free shows the offer instead of the print sheet.
    func testPrintingLockedBag() {
        start()
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Zip pouch'")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 40)); tile.tap()
        tap("Print or save"); XCTAssertTrue(app.buttons["Restore purchase"].waitForExistence(timeout: 10), "no offer"); sleep(4); shoot("locked")
        XCTAssertTrue(app.buttons["offer.close"].firstMatch.isHittable); app.buttons["offer.close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Print or save"].firstMatch.waitForExistence(timeout: 10), "the offer does not close")
    }
    /// On a small phone, in every language: closing, buying and restoring are in sight, and nothing lies under the clock.
    func testOfferFits() {
        for (l, more) in [("en", []), ("de", []), ("fr", []), ("es", []), ("tr", []), ("ja", []), ("ko", []), ("de", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])] as [(String, [String])] {
            app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(l))", "-AppleLocale", l, "-demo", "offer"] + more
            app.launch()
            let name = l + (more.isEmpty ? "" : "-large"), close = app.buttons["offer.close"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 40), "no offer in \(name)")
            sleep(14)
            shoot("offer-\(name)")
            let clock: CGFloat = 20
            XCTAssertGreaterThanOrEqual(close.frame.minY, clock, "the cross lies under the clock in \(name)")
            var last = close.frame.maxY
            for id in ["offer.buy", "offer.skip", "offer.restore"] {
                let b = app.buttons[id].firstMatch
                XCTAssertTrue(b.exists && b.isHittable, "\(id) is out of sight in \(name)")
                XCTAssertGreaterThanOrEqual(b.frame.minY, last - 1, "\(id) overlaps in \(name)"); XCTAssertLessThanOrEqual(b.frame.maxY, app.frame.maxY, "\(id) is cut off in \(name)")
                last = b.frame.maxY
            }
        }
    }
    /// Turning the bag above the panel must never go back to the start page.
    func testTurningStaysInStudio() {
        start(); openTote()
        for (a, b) in [(0.25, 0.95), (0.8, 0.1), (0.25, 0.95)] {
            app.coordinate(withNormalizedOffset: CGVector(dx: a, dy: 0.3)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: b, dy: 0.32)))
            sleep(1)
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
        sleep(1)
        XCTAssertTrue(app.buttons["Print or save"].firstMatch.isHittable, "turning the bag left the studio"); shoot("turned")
    }
    func testFabricAndSheets() {
        start(); openTote(); tap("Fabric")
        walk(["Lining", "Outer fabric", "Lining", "Outer fabric"], "cloth")
        tap("Add details"); tap("See the pieces")
        walk(["Fabric", "Sewing", "Pieces", "Fabric"], "sheets", words: true)
        walk(["110 cm", "150 cm", "140 cm", "110 cm"], "fabric width")
        tap("Print or save")
        walk(["Letter", "A3", "A4", "Letter"], "paper")
        shoot("paper")
    }
}
