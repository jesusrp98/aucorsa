import CoreLocation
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
        // Stand at Casa (Fátima), away from the crowded centre, so map pins do not overlap.
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.897513, longitude: -4.753489))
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
        let showMap = app.buttons["show-map"].firstMatch
        let showLines = app.buttons["show-lines"].firstMatch
        XCTAssertFalse(showMap.exists)
        let search = app.buttons["stop-search"].firstMatch
        let favoriteLabel = app.buttons["favorite-105"].firstMatch.label
        func assertTopLeading(_ button: XCUIElement) {
            XCTAssertTrue(button.waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(button.isHittable)
            XCTAssertLessThan(button.frame.midX, app.frame.midX)
            XCTAssertLessThan(button.frame.midY, app.frame.height * 0.25)
        }
        // The same stop search sits in the top-trailing corner of every page.
        func assertSearchInCorner() {
            XCTAssertTrue(search.waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(search.isHittable)
            XCTAssertGreaterThan(search.frame.midX, app.frame.midX)
            XCTAssertLessThan(search.frame.midY, app.frame.height * 0.25)
        }
        func searchForCasa(from page: String) {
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
            XCTAssertTrue(app.descendants(matching: .any)["stop-query"].firstMatch.waitForExistence(timeout: 5))
            let result = app.buttons["result-105"].firstMatch
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, favoriteLabel)
            capture("Search results from \(page)")
            result.tap()
            XCTAssertTrue(app.navigationBars["Casa"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
        }
        // Favorites keeps the bonobus in its top-leading corner.
        assertTopLeading(app.buttons["show-bonobus"].firstMatch)
        assertSearchInCorner()
        capture("Favorites")
        searchForCasa(from: "Favorites")
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 5))

        // Second page: the list of lines, with the map toggle in the top-left corner.
        swipePage(up: true)
        XCTAssertTrue(app.navigationBars["Lines"].waitForExistence(timeout: 5), app.debugDescription)
        assertTopLeading(showMap)
        XCTAssertFalse(app.buttons["show-bonobus"].exists)
        assertSearchInCorner()
        let line = app.buttons["line-1"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertTrue(line.label.contains("Fátima - Tendillas"), line.label)
        XCTAssertFalse(line.label.contains("stops"), line.label)
        capture("Lines")
        searchForCasa(from: "Lines")
        XCTAssertTrue(app.navigationBars["Lines"].waitForExistence(timeout: 5))
        line.tap()
        let stop = app.buttons["stop-105"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertEqual(stop.label, favoriteLabel)
        XCTAssertTrue(stop.label.contains("Fátima"))
        XCTAssertTrue(app.buttons["stop-8"].firstMatch.label.contains("Line"))
        capture("Line 1 stops")
        // A line's stops search like every other page.
        assertSearchInCorner()
        searchForCasa(from: "Line 1")
        XCTAssertTrue(app.navigationBars["Line 1"].waitForExistence(timeout: 5))
        stop.tap()
        XCTAssertTrue(app.navigationBars["Casa"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No arrivals scheduled"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'serving-line-'")
        ).firstMatch.exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Lines"].waitForExistence(timeout: 5))
        let wideLine = app.buttons["line-QM"].firstMatch
        for _ in 0..<18 {
            if wideLine.exists { break }
            app.swipeUp()
        }
        // A fling can leave the row at the edge of the screen; nudge it into view.
        if !wideLine.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)),
                withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(wideLine.isHittable)
        capture("QM line badge")

        // The top-left button swaps the lines for the map on the same page.
        showMap.tap()
        allowLocationIfAsked()
        guard search.waitForExistence(timeout: 5) else {
            XCTFail("Map search missing after switching from Lines: \(app.debugDescription)")
            return
        }
        // Lines top-leading, search top-trailing and my location bottom-trailing.
        assertTopLeading(showLines)
        assertSearchInCorner()
        XCTAssertTrue(app.navigationBars["Map"].exists)
        XCTAssertFalse(app.navigationBars["Lines"].exists)
        let location = app.buttons["current-location"].firstMatch
        XCTAssertTrue(location.isHittable)
        XCTAssertGreaterThan(location.frame.midY, app.frame.height * 0.75)
        XCTAssertGreaterThan(location.frame.midX, app.frame.midX)
        let legal = app.descendants(matching: .any).matching(
            NSPredicate(format: "label ==[c] 'Legal'")
        ).firstMatch
        XCTAssertTrue(legal.waitForExistence(timeout: 5), app.debugDescription)
        // The legal label sits in the bottom-leading corner, inside the screen.
        XCTAssertTrue(app.frame.contains(legal.frame))
        XCTAssertLessThan(legal.frame.midX, app.frame.midX)
        XCTAssertGreaterThan(legal.frame.midY, app.frame.height * 0.75)
        // The map opens on the user; zoom out with the crown until a group of
        // stops sits in the middle of the map.
        let clusters = app.otherElements.matching(
            NSPredicate(format: "label MATCHES %@", "[0-9]+ stops")
        )
        let mapCenter = app.frame.insetBy(dx: 30, dy: 50)
        func centredCluster() -> XCUIElement? {
            clusters.allElementsBoundByIndex.first(where: { mapCenter.contains($0.frame) })
        }
        for _ in 0..<4 where centredCluster() == nil {
            XCUIDevice.shared.rotateDigitalCrown(delta: -0.3)
            sleep(1)
        }
        capture("Map")
        let cluster = try XCTUnwrap(centredCluster())
        cluster.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let clusteredStops = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'result-'"))
        XCTAssertTrue(clusteredStops.firstMatch.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(clusteredStops.count, 1)
        // Grouped stops list their serving lines instead of the stop name.
        XCTAssertTrue(clusteredStops.allElementsBoundByIndex.allSatisfy {
            $0.label.contains("Line") || $0.label.contains("No active lines")
        })
        capture("Grouped stops")
        clusteredStops.firstMatch.tap()
        XCTAssertFalse(app.navigationBars["Stops"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(showLines.isHittable)
        searchForCasa(from: "Map")

        // And the same corner button goes back to the lines.
        XCTAssertTrue(showLines.waitForExistence(timeout: 5))
        showLines.tap()
        XCTAssertTrue(app.navigationBars["Lines"].waitForExistence(timeout: 5))
        XCTAssertTrue(showMap.waitForExistence(timeout: 5))
        assertSearchInCorner()
    }

    @MainActor
    func testDigitalCrownZoomsTheMap() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] = #"{"version":1,"favorites":[105],"customNames":{}}"#
        XCUIDevice.shared.location = XCUILocation(location: Self.cordoba)
        app.launch()
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func markers() -> [String] {
            app.otherElements.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ stops"))
                .allElementsBoundByIndex.map(\.label)
        }
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 15))
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.66))
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.34))
        lower.press(forDuration: 0.05, thenDragTo: upper)
        let showMap = app.buttons["show-map"].firstMatch
        XCTAssertTrue(showMap.waitForExistence(timeout: 5))
        showMap.tap()
        allowLocationIfAsked()
        let search = app.buttons["stop-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        sleep(2)
        let clustered = markers()
        XCTAssertFalse(clustered.isEmpty)
        capture("Map before crown")

        XCUIDevice.shared.rotateDigitalCrown(delta: 0.5)
        sleep(2)
        capture("Map zoomed in with crown")
        // Still on the map, and the crown did not page back to Favorites.
        XCTAssertTrue(search.exists)
        XCTAssertFalse(app.navigationBars["Favorites"].exists)
        let zoomedIn = markers()
        XCTAssertNotEqual(zoomedIn, clustered, "Crown should zoom in and split stop clusters")

        XCUIDevice.shared.rotateDigitalCrown(delta: -1)
        sleep(2)
        capture("Map zoomed out with crown")
        XCTAssertTrue(search.exists)
        XCTAssertNotEqual(markers(), zoomedIn)

        // Spinning well past either end stops at the zoom limits.
        XCUIDevice.shared.rotateDigitalCrown(delta: 3)
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(search.exists)
        capture("Map at closest zoom")
        XCUIDevice.shared.rotateDigitalCrown(delta: -6)
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(search.exists)
        capture("Map at farthest zoom")
    }

    /// Córdoba's centre, where the map opens when location is off.
    private static let cordoba = CLLocation(latitude: 37.88865, longitude: -4.7821)

    /// Lets the app use the simulated location the first time the map asks for it.
    @MainActor
    private func allowLocationIfAsked() {
        let carousel = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        let allow = carousel.buttons["Allow While Using App"]
        guard allow.waitForExistence(timeout: 3) else { return }
        for _ in 0..<4 where !allow.isHittable { carousel.swipeUp() }
        allow.tap()
    }

    private func swipeToNextPage(_ app: XCUIApplication, up: Bool = true) {
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.66))
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.34))
        (up ? lower : upper).press(forDuration: 0.05, thenDragTo: up ? upper : lower)
    }

    private func bonobusFixture(movements: [[String: Any]]?) throws -> String {
        var payload: [String: Any] = [
            "version": 1, "provider": "aucorsa", "id": "0546174400", "name": "Tarjeta Estudiante",
            "balance": "8,87 €", "lastUpdated": (Date.now.timeIntervalSince1970 - 3600) * 1000,
        ]
        payload["movements"] = movements ?? NSNull()
        return String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
    }

    @MainActor
    func testBonobusPageAndMovementHistory() throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd-MM-yyyy"
        let today = formatter.string(from: .now)
        let yesterday = formatter.string(from: .now.addingTimeInterval(-86_400))
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] = #"{"version":1,"favorites":[105],"customNames":{}}"#
        app.launchEnvironment["UITEST_PHONE_BONOBUS"] = try bonobusFixture(movements: [
            ["date": today, "time": "09:15", "operation": "Validación", "amount": "0,80 €"],
            ["date": today, "time": "08:40", "operation": "Transbordo", "amount": "0,00 €"],
            ["date": yesterday, "time": "18:02", "operation": "Recarga online", "amount": "10,00 €",
             "activation": "pending"],
            ["date": "03-02-2019", "time": "12:00", "operation": "Recarga online", "amount": "5,00 €",
             "activation": "activated"],
        ])
        app.launchEnvironment["UITEST_BONOBUS_REFRESH"] = "Tarjeta Joven|9,10 €"
        app.launch()
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 15))
        // The bonobus opens on top of Favorites from its top-leading button.
        app.buttons["show-bonobus"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Bonobus"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.buttons["stop-search"].exists)
        XCTAssertFalse(app.buttons["show-map"].exists)

        let balance = app.descendants(matching: .any)["bonobus-balance-value"].firstMatch
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        // Only the balance, centred, with the last update at the bottom edge.
        XCTAssertFalse(app.descendants(matching: .any)["bonobus-card"].exists)
        XCTAssertFalse(app.staticTexts["Tarjeta Estudiante"].exists)
        XCTAssertEqual(balance.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(balance.frame.midY, app.frame.midY, accuracy: 4)
        capture("Bonobus loading")
        // The watch refreshes the balance from AUCORSA by itself.
        let refreshed = NSPredicate(format: "label == %@", "9,10 €")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: refreshed, object: balance)],
                                      timeout: 10), .completed, balance.label)
        let updated = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Last updated'")).firstMatch
        XCTAssertTrue(updated.exists)
        // The same gap below it as the clock has above.
        XCTAssertEqual(app.frame.maxY - updated.frame.maxY, 16, accuracy: 2)
        capture("Bonobus")

        // Back sits top-leading and the movement history top-trailing.
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertLessThan(back.frame.midX, app.frame.midX)
        XCTAssertLessThan(back.frame.midY, app.frame.height * 0.25)
        let movements = app.buttons["bonobus-movements"].firstMatch
        XCTAssertTrue(movements.label.contains("Movement history"))
        XCTAssertTrue(movements.isHittable)
        XCTAssertGreaterThan(movements.frame.midX, app.frame.midX)
        XCTAssertLessThan(movements.frame.midY, app.frame.height * 0.25)
        movements.tap()
        XCTAssertTrue(app.navigationBars["Movements"].waitForExistence(timeout: 5))
        let rows = app.descendants(matching: .any).matching(identifier: "movement-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        func header(_ title: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", title)).firstMatch
        }
        // The list is lazy, so collect the rows while scrolling through it.
        var labels = [String]()
        for attempt in 0..<4 {
            for label in rows.allElementsBoundByIndex.map(\.label) where !labels.contains(label) {
                labels.append(label)
            }
            if attempt == 0 {
                XCTAssertTrue(header("Today").exists)
                XCTAssertTrue(header("Yesterday").exists)
                capture("Movement history")
            }
            if labels.count == 4 { break }
            app.swipeUp()
        }
        XCTAssertEqual(labels.count, 4, labels.joined(separator: "\n"))
        XCTAssertTrue(labels[0].contains("Bus journey") && labels[0].contains("−0,80 €"), labels[0])
        XCTAssertTrue(labels[1].contains("Transfer") && labels[1].contains("0,00 €")
                      && !labels[1].contains("−"), labels[1])
        XCTAssertTrue(labels[2].contains("Pending online top-up") && labels[2].contains("+10,00 €"), labels[2])
        XCTAssertTrue(labels[3].contains("Online top-up") && labels[3].contains("2019"), labels[3])
        XCTAssertTrue(header("2019").exists)
        capture("Older movements")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Bonobus"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testBonobusEmptyStates() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] = #"{"version":1,"favorites":[105],"customNames":{}}"#
        app.launch()
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 15))
        // Only Favorites and Lines page with the crown.
        swipeToNextPage(app)
        XCTAssertTrue(app.navigationBars["Lines"].waitForExistence(timeout: 5))
        swipeToNextPage(app)
        sleep(1)
        XCTAssertTrue(app.navigationBars["Lines"].exists)
        XCTAssertFalse(app.navigationBars["Bonobus"].exists)
        swipeToNextPage(app, up: false)
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 5))
        app.buttons["show-bonobus"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Add your bonobus in Aucorsa GO! on your iPhone to see it here."]
            .waitForExistence(timeout: 5), app.debugDescription)
        capture("No bonobus")

        // A card the phone never downloaded a history for.
        app.terminate()
        app.launchEnvironment["UITEST_PHONE_BONOBUS"] = try bonobusFixture(movements: nil)
        app.launchEnvironment["UITEST_BONOBUS_REFRESH"] = "fail"
        app.launch()
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 15))
        app.buttons["show-bonobus"].firstMatch.tap()
        let balance = app.descendants(matching: .any)["bonobus-balance-value"].firstMatch
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        // A failed refresh keeps the phone's balance on screen.
        let retry = app.buttons["bonobus-retry"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertTrue(retry.label.contains("AUCORSA data could not be loaded"), retry.label)
        XCTAssertEqual(balance.label, "8,87 €")
        // The error sits under the balance, which stays centred and clear of the last update.
        XCTAssertEqual(balance.frame.midY, app.frame.midY, accuracy: 4)
        XCTAssertGreaterThan(retry.frame.minY, balance.frame.maxY)
        let updated = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Last updated'")).firstMatch
        XCTAssertLessThanOrEqual(retry.frame.maxY, updated.frame.minY)
        capture("Bonobus refresh failed")
        app.buttons["bonobus-movements"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Open Movement history in Aucorsa GO! on your iPhone to sync it."]
            .waitForExistence(timeout: 5), app.debugDescription)
        capture("History not synced")
    }

    @MainActor
    func testMapFollowsTheUser() throws {
        XCUIDevice.shared.location = XCUILocation(location: Self.cordoba)
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["UITEST_PHONE_USER_DATA"] = #"{"version":1,"favorites":[105],"customNames":{}}"#
        app.launch()
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func waitUntil(_ element: XCUIElement, isSelected selected: Bool) -> Bool {
            let predicate = NSPredicate(format: "isSelected == %@", NSNumber(value: selected))
            return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                  timeout: 10) == .completed
        }
        func markers() -> [String] {
            app.otherElements.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ stops"))
                .allElementsBoundByIndex.map { "\($0.label)@\(Int($0.frame.midX)),\(Int($0.frame.midY))" }
        }
        XCTAssertTrue(app.navigationBars["Favorites"].waitForExistence(timeout: 15))
        swipeToNextPage(app)
        let showMap = app.buttons["show-map"].firstMatch
        XCTAssertTrue(showMap.waitForExistence(timeout: 5))
        showMap.tap()
        allowLocationIfAsked()

        // With location allowed, the map opens locked on the user: the button is filled.
        let location = app.buttons["current-location"].firstMatch
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil(location, isSelected: true), app.debugDescription)
        sleep(2)
        capture("Following the user")

        // The map moves along with the user.
        let before = markers()
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.8935, longitude: -4.7700))
        sleep(3)
        XCTAssertTrue(location.isSelected)
        XCTAssertNotEqual(markers(), before, "The map should follow the user to the new location")
        capture("Followed the user")

        // Zooming with the crown keeps following.
        XCUIDevice.shared.rotateDigitalCrown(delta: 0.5)
        sleep(2)
        XCTAssertTrue(location.isSelected)

        // Dragging the map stops following, and the button turns outlined.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).press(
            forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.35)))
        XCTAssertTrue(waitUntil(location, isSelected: false))
        sleep(1)
        capture("Moved away from the user")
        let moved = markers()
        XCUIDevice.shared.location = XCUILocation(location: Self.cordoba)
        sleep(3)
        XCTAssertEqual(markers(), moved, "The map should stay put once moved")

        // The button locks back on the user.
        location.tap()
        XCTAssertTrue(waitUntil(location, isSelected: true))
        sleep(2)
        capture("Following again")

        // And reopening the map always starts locked on the user.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).press(
            forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.35)))
        XCTAssertTrue(waitUntil(location, isSelected: false))
        app.buttons["show-lines"].firstMatch.tap()
        XCTAssertTrue(showMap.waitForExistence(timeout: 5))
        showMap.tap()
        XCTAssertTrue(waitUntil(app.buttons["current-location"].firstMatch, isSelected: true))
    }
}
