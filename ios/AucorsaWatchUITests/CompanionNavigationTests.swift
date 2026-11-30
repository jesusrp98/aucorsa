import XCTest

final class CompanionNavigationTests: XCTestCase {
    private func cachedArrivalArguments(stopID: String, times: [String: [Int]]) throws -> [String] {
        let lines: [[String: Any]] = times.sorted { $0.key < $1.key }.map { ["lineID": $0.key, "arrivals": $0.value] }
        // Keep the cached reading fresh for the test, including simulator startup.
        let reading: [String: Any] = ["date": Date.timeIntervalSinceReferenceDate + 120, "lines": lines]
        let data = try JSONSerialization.data(withJSONObject: [stopID: reading])
        let hex = data.map { String(format: "%02x", $0) }.joined()
        return ["-watch.arrivals", "<\(hex)>"]
    }

    @MainActor
    func testSyncedFavoriteOpensItsServingLines() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments += ["-watch.arrivals", "<7b7d>"] // Empty cache for this launch.
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] =
            #"{"version":1,"favorites":[131],"customNames":{}}"#
        app.launchEnvironment["UITEST_DELAYED_ARRIVALS"] =
            #"{"131":[{"lineID":"3","arrivals":[0,8]},{"lineID":"4","arrivals":[6,19]},{"lineID":"5","arrivals":[]}]}"#
        app.launch()
        let favorite = app.buttons["favorite-131"].firstMatch
        XCTAssertTrue(favorite.waitForExistence(timeout: 5))
        XCTAssertTrue(favorite.label.contains("Gran Capitán"))
        let list = XCTAttachment(screenshot: app.screenshot())
        list.name = "Synced favorite stops"
        list.lifetime = .keepAlways
        add(list)
        favorite.tap()
        let rows = app.descendants(matching: .any)
        XCTAssertTrue(rows["serving-line-3"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(rows["serving-line-3"].firstMatch.label.contains("Albaida - Renfe - Fuensanta"))
        XCTAssertTrue(rows["serving-line-3"].firstMatch.label.contains("Loading arrivals"))
        XCTAssertTrue(rows["serving-line-5"].firstMatch.exists)
        let rowFrames = ["3", "4"].map { rows["serving-line-\($0)"].firstMatch.frame }
        let loading = XCTAttachment(screenshot: app.screenshot())
        loading.name = "Gran Capitán loading arrivals"
        loading.lifetime = .keepAlways
        add(loading)
        let ready = NSPredicate(format: "label CONTAINS %@", "Now, 8 min")
        let result = XCTWaiter.wait(for: [
            XCTNSPredicateExpectation(predicate: ready, object: rows["serving-line-3"].firstMatch)
        ], timeout: 12)
        XCTAssertEqual(result, .completed)
        XCTAssertTrue(rows["serving-line-4"].firstMatch.exists)
        XCTAssertFalse(rows["serving-line-5"].firstMatch.exists)
        XCTAssertFalse(rows["serving-line-12"].firstMatch.exists)
        XCTAssertEqual(rowFrames, ["3", "4"].map { rows["serving-line-\($0)"].firstMatch.frame })
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "Lines at Gran Capitán"
        detail.lifetime = .keepAlways
        add(detail)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(favorite.waitForExistence(timeout: 5))
    }

    @MainActor
    func testFavoriteNamesMatchPhoneTiles() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] =
            #"{"version":1,"favorites":[131,66],"customNames":{"131":{"name":"Casa","icon":59826},"66":{"name":"","icon":null}}}"#
        app.launch()
        let renamed = app.buttons["favorite-131"].firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        XCTAssertTrue(renamed.label.hasPrefix("Casa"))
        XCTAssertTrue(renamed.label.contains("Gran Capitán"))
        XCTAssertFalse(renamed.label.contains("Lines"))
        let original = app.buttons["favorite-66"].firstMatch
        XCTAssertTrue(original.label.hasPrefix("Colón Oeste"))
        XCTAssertTrue(original.label.contains("Lines 8, 9"))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Favorite with custom name"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testLongFavoriteKeepsItsFullAccessibleName() throws {
        let app = XCUIApplication()
        app.launch()
        let favorite = app.buttons["favorite-271"].firstMatch
        for _ in 0..<3 {
            if favorite.exists && favorite.isHittable { break }
            app.swipeUp()
        }
        try XCTSkipUnless(favorite.exists && favorite.isHittable, "Needs Claudio Marcelo in paired iPhone favorites")
        XCTAssertTrue(favorite.label.contains("Claudio Marcelo (Tendillas)"))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Long favorite title"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testBrowseLinesAndSearchTheMap() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments += try cachedArrivalArguments(stopID: "105", times: ["1": []])
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] =
            #"{"version":1,"favorites":[105,51],"customNames":{"105":{"name":"Casa","icon":59826},"51":{"name":"Trabajo","icon":59715}}}"#
        app.launch()
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func swipePage(up: Bool) {
            let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.66))
            let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.34))
            (up ? lower : upper).press(forDuration: 0.05, thenDragTo: up ? upper : lower)
        }
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["pages"].exists)
        let lines = app.buttons["map-lines"].firstMatch
        XCTAssertFalse(lines.exists)
        let search = app.buttons["stop-search"].firstMatch
        XCTAssertFalse(search.exists)
        let favoriteLabel = app.buttons["favorite-105"].firstMatch.label
        capture("Favorites")
        swipePage(up: true)
        guard search.waitForExistence(timeout: 5) else {
            XCTFail("Map search missing after swiping from Favorites: \(app.debugDescription)")
            return
        }
        let location = app.buttons["current-location"].firstMatch
        XCTAssertTrue(location.isHittable)
        XCTAssertTrue(search.isHittable)
        XCTAssertGreaterThan(location.frame.midY, app.frame.height * 0.75)
        XCTAssertGreaterThan(search.frame.midY, app.frame.height * 0.75)
        XCTAssertLessThan(location.frame.midX, search.frame.midX)
        let legal = app.descendants(matching: .any).matching(
            NSPredicate(format: "label ==[c] 'Legal'")
        ).firstMatch
        XCTAssertTrue(legal.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertGreaterThan(legal.frame.minX, app.frame.minX)
        XCTAssertLessThan(legal.frame.maxY, location.frame.minY)
        // Pan Avda. América out from underneath the upper toolbar.
        let mapStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))
        let mapEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.65))
        mapStart.press(forDuration: 0.05, thenDragTo: mapEnd, withVelocity: .slow, thenHoldForDuration: 0.3)
        capture("Map")
        let clusters = app.otherElements.matching(
            NSPredicate(format: "label MATCHES %@", "[0-9]+ stops")
        )
        let mapCenter = app.frame.insetBy(dx: 30, dy: 50)
        let cluster = try XCTUnwrap(clusters.allElementsBoundByIndex.first(where: { mapCenter.contains($0.frame) }))
        cluster.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let clusteredStops = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'result-'"))
        XCTAssertTrue(clusteredStops.firstMatch.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(clusteredStops.count, 1)
        XCTAssertTrue(clusteredStops.firstMatch.label.contains("Line"))
        capture("Grouped stops")
        clusteredStops.firstMatch.tap()
        XCTAssertFalse(app.navigationBars["Stops"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(lines.waitForExistence(timeout: 5))
        swipePage(up: true)
        XCTAssertTrue(lines.isHittable)
        XCTAssertLessThan(lines.frame.midX, app.frame.midX)
        XCTAssertLessThan(lines.frame.midY, app.frame.midY)
        lines.tap()
        XCTAssertTrue(app.navigationBars["Lines"].waitForExistence(timeout: 5))
        let line = app.buttons["line-1"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertTrue(line.label.contains("29 stops"))
        capture("Lines")
        line.tap()
        let stop = app.buttons["stop-105"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertEqual(stop.label, favoriteLabel)
        XCTAssertTrue(stop.label.contains("Fátima"))
        XCTAssertTrue(app.buttons["stop-8"].firstMatch.label.contains("Line"))
        capture("Line 1 stops")
        stop.tap()
        XCTAssertTrue(app.navigationBars["Casa"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No arrivals scheduled"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'serving-line-'")
        ).firstMatch.exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Lines"].exists)
        let wideLine = app.buttons["line-QM"].firstMatch
        for _ in 0..<18 {
            if wideLine.exists && wideLine.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(wideLine.isHittable)
        capture("QM line badge")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(lines.isHittable)
        search.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), app.debugDescription)
        for letter in ["C", "a", "s", "a"] {
            keyboard.keys.matching(NSPredicate(format: "label ==[c] %@", letter)).firstMatch.tap()
        }
        let submit = app.buttons.matching(NSPredicate(format: "label IN %@", ["Search", "Done"])).firstMatch
        XCTAssertTrue(submit.exists, app.debugDescription)
        submit.tap()
        XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5))
        let query = app.descendants(matching: .any)["stop-query"].firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 5))
        let result = app.buttons["result-105"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, favoriteLabel)
        capture("Search results")
        result.tap()
        XCTAssertTrue(app.navigationBars["Casa"].waitForExistence(timeout: 5))
    }
}
