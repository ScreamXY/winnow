import XCTest

/// Runs the app against the hand-written test page `Fixtures/fixture-feed.html`.
/// It never loads instagram.com and never needs an account.
final class WinnowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launchApp(fixture: String, _ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // `-key value` arguments override UserDefaults, so tests can set the Settings switches.
        app.launchArguments = ["-WinnowFixture", fixture] + arguments
        app.launch()
        return app
    }

    /// Launches the feed fixture and waits for its first post.
    @MainActor
    private func launch(_ arguments: [String] = []) -> XCUIElement {
        let web = launchApp(fixture: "feed", arguments).webViews.firstMatch
        XCTAssertTrue(web.staticTexts["Post 1 by friend_one"].waitForExistence(timeout: 20))
        return web
    }

    @MainActor
    func testHidesReelsTabSuggestionsAndAppBanner() {
        let web = launch()
        XCTAssertTrue(web.links["Home"].exists)
        XCTAssertTrue(web.links["Explore"].exists)
        XCTAssertFalse(web.links["Reels"].exists)
        XCTAssertFalse(web.staticTexts["Suggested for you"].exists)
        XCTAssertFalse(web.links["See all"].exists)
        // The "Suggested for you" column is in the page before the posts load, in one box with the
        // column of posts. Winnow hid that whole box, and the feed stayed blank on an iPad.
        XCTAssertTrue(web.staticTexts["Post 7 by friend_seven"].exists)
        XCTAssertFalse(web.links["Open app"].exists)
        // The back arrow in the title leads to the "For you" feed, which Winnow never shows.
        XCTAssertFalse(web.images["Back"].exists)
        XCTAssertFalse(web.staticTexts["Post 4 by brand_account"].exists)
        // Post 3 has the ad labels only in its caption and a comment, not in its header.
        XCTAssertTrue(web.staticTexts["Post 3 by friend_three"].exists)
    }

    @MainActor
    func testLineShowsWhereThePostsSeenBeforeStart() {
        let web = launch(["-WinnowSeenPosts", "fixture-post-2,fixture-post-6"])
        // Seen posts stay; one line sits above the first of them.
        let post = web.staticTexts["Post 2 by friend_two"]
        XCTAssertTrue(post.exists)
        XCTAssertTrue(web.staticTexts["Post 6 by friend_six"].exists)
        let line = seenCard(in: web)
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertEqual(web.staticTexts.matching(Self.seenCardLabel).count, 1)
        XCTAssertLessThanOrEqual(line.frame.maxY, post.frame.minY)
        XCTAssertGreaterThanOrEqual(line.frame.minY, web.staticTexts["Post 1 by friend_one"].frame.maxY)
    }

    @MainActor
    func testPostsAreReadyBeforeThePageDrawsThemAgain() {
        // Instagram removes posts far above the screen and adds them again on the way back up, and
        // measures them with a ResizeObserver. A post that was hidden, or got the line, only after it
        // was measured made the feed jump by whole posts.
        let web = launch(["-WinnowSeenPosts", "fixture-post-2"])
        XCTAssertFalse(web.staticTexts["Post 4 by brand_account"].exists)
        web.buttons["Load posts again"].tap()
        // Post 4 (sponsored) stays hidden; post 2 (seen before) keeps the line.
        XCTAssertTrue(web.staticTexts["Ready: 1 hidden, 1 line"].waitForExistence(timeout: 5))
        XCTAssertFalse(web.staticTexts["Post 4 by brand_account"].exists)
        XCTAssertTrue(web.staticTexts["Post 2 by friend_two"].exists)
    }

    @MainActor
    func testSwitchesInSettingsChangeWhatIsHidden() {
        let web = launch([
            "-hide_sponsored", "NO", "-hide_reels", "NO", "-hide_suggestions", "NO", "-force_following", "NO",
            "-mark_seen", "NO", "-WinnowSeenPosts", "fixture-post-2",
        ])
        XCTAssertTrue(web.staticTexts["Post 2 by friend_two"].exists)
        XCTAssertTrue(web.staticTexts["Post 4 by brand_account"].exists)
        if UIDevice.current.userInterfaceIdiom == .phone {
            // The test page has the title with the back arrow only in the phone's top bar.
            XCTAssertTrue(web.images["Back"].exists)
        }
        XCTAssertTrue(web.links["Reels"].exists)
        XCTAssertTrue(web.staticTexts["Suggested for you"].exists)
        XCTAssertFalse(seenCard(in: web).exists)
    }

    @MainActor
    func testFlickMovesOnePostAtATime() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The phone layout has the bars this test measures.")
        let web = launch(["-flick_mode", "YES"])
        let brand = web.staticTexts["Fixture feed"]
        XCTAssertTrue(brand.exists)
        // The top bar is 56 points high and the title is centred in it.
        let barBottom = brand.frame.midY + 28

        waitForTray()

        // From the top (stories), the first flick shows post 1 and never skips it.
        web.swipeUp(velocity: .fast)
        assertPost("Post 1 by friend_one", isBelow: barBottom, in: web)
        web.swipeUp(velocity: .fast)
        assertPost("Post 2 by friend_two", isBelow: barBottom, in: web)
        web.swipeUp(velocity: .fast)
        assertPost("Post 3 by friend_three", isBelow: barBottom, in: web)
        web.swipeDown(velocity: .fast)
        assertPost("Post 2 by friend_two", isBelow: barBottom, in: web)
    }

    @MainActor
    func testFlickStopsOnTheSeenCard() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The phone layout has the bars this test measures.")
        let web = launch(["-flick_mode", "YES", "-WinnowSeenPosts", "fixture-post-2"])
        let barBottom = web.staticTexts["Fixture feed"].frame.midY + 28
        waitForTray()
        web.swipeUp(velocity: .fast)
        assertPost("Post 1 by friend_one", isBelow: barBottom, in: web)

        // The card fills the screen between the bars: one flick shows it, the next one the post.
        web.swipeUp(velocity: .fast)
        waitForScrollToStop()
        let card = seenCard(in: web)
        XCTAssertTrue(card.exists)
        XCTAssertGreaterThan(card.frame.minY, barBottom, "The card is under the top bar")
        XCTAssertGreaterThan(card.frame.minY, web.frame.minY + web.frame.height * 0.25, "The card text is not centred")
        XCTAssertLessThan(card.frame.maxY, web.frame.minY + web.frame.height * 0.75, "The card text is not centred")
        XCTAssertFalse(web.staticTexts["Post 1 by friend_one"].isHittable, "Post 1 is still on screen")

        web.swipeUp(velocity: .fast)
        assertPost("Post 2 by friend_two", isBelow: barBottom, in: web)
        web.swipeDown(velocity: .fast)
        waitForScrollToStop()
        XCTAssertGreaterThan(seenCard(in: web).frame.minY, barBottom, "A flick back does not stop on the card")
    }

    @MainActor
    func testSlowDragSettlesOnNearestPost() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The phone layout has the bars this test measures.")
        let web = launch(["-flick_mode", "YES"])
        let barBottom = web.staticTexts["Fixture feed"].frame.midY + 28
        waitForTray()
        web.swipeUp(velocity: .fast)
        web.swipeUp(velocity: .fast)
        assertPost("Post 2 by friend_two", isBelow: barBottom, in: web)
        // Drag a little and stop before lifting the finger: the feed goes back to the post start.
        slowDrag(web, by: 150)
        assertPost("Post 2 by friend_two", isBelow: barBottom, in: web)
    }

    @MainActor
    func testScrollsFreelyByDefault() {
        let web = launch()
        let post = web.staticTexts["Post 2 by friend_two"]
        let before = post.frame.midY
        slowDrag(web, by: 150)
        waitForScrollToStop()
        // Flick mode is off by default: the page stays where the finger stopped.
        XCTAssertEqual(before - post.frame.midY, 150, accuracy: 30)
    }

    @MainActor
    private func slowDrag(_ web: XCUIElement, by distance: CGFloat) {
        let start = web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let end = start.withOffset(CGVector(dx: 0, dy: -distance))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    @MainActor
    func testStoriesTraySitsAboveTheFirstPostAndScrollsAway() {
        let web = launch()
        let story = XCUIApplication().buttons["Story by tray_one, not seen"]
        XCTAssertTrue(story.waitForExistence(timeout: 20), "The tray did not appear")
        let placed = NSPredicate(format: "isHittable == true")
        expectation(for: placed, evaluatedWith: story)
        waitForExpectations(timeout: 10)
        let firstPost = web.staticTexts["Post 1 by friend_one"]
        // The tray sits in the room above the first post, not on top of it.
        XCTAssertLessThanOrEqual(story.frame.maxY, firstPost.frame.minY)

        web.swipeUp(velocity: .fast)
        waitForScrollToStop()
        XCTAssertFalse(story.isHittable, "The tray should scroll away with the feed")
    }

    @MainActor
    func testStoriesTrayScrollsSideways() throws {
        _ = launch()
        let first = XCUIApplication().buttons["Story by tray_one, not seen"]
        XCTAssertTrue(first.waitForExistence(timeout: 20), "The tray did not appear")
        XCTAssertTrue(wait { first.isHittable }, "The tray is not placed")
        let last = XCUIApplication().buttons["Story by tray_twelve, seen"]
        XCTAssertFalse(last.isHittable, "The last story should start off screen")

        // Drag along the tray's row by screen position. An element swipe needs the element's own
        // frame on screen, and after the first swipe the first story is off screen (some simulators
        // also report the strip's frames as not visible).
        let app = XCUIApplication()
        // The strip is the smaller of the two web views; on an iPad it is as wide as the feed column.
        let strip = try XCTUnwrap(app.webViews.allElementsBoundByIndex.min { $0.frame.height < $1.frame.height })
        let row = first.frame.midY
        let origin = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<3 where !last.isHittable {
            let start = origin.withOffset(CGVector(dx: strip.frame.maxX - 24, dy: row))
            let end = origin.withOffset(CGVector(dx: strip.frame.minX + 24, dy: row))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
            waitForScrollToStop()
        }
        XCTAssertTrue(last.isHittable, "The tray did not scroll sideways")
    }

    @MainActor
    func testStoriesPlayInPlaceAndTheFeedKeepsItsPlace() {
        let web = launch()
        let app = XCUIApplication()
        let story = app.buttons["Story by tray_one, not seen"]
        XCTAssertTrue(story.waitForExistence(timeout: 20), "The tray did not appear")
        XCTAssertTrue(wait { story.isHittable }, "The tray is not placed")
        let firstPost = web.staticTexts["Post 1 by friend_one"]
        let postTop = firstPost.frame.minY

        story.tap()
        // The strip grows over the whole feed and shows Instagram's own story viewer.
        let title = app.staticTexts["Story of tray_one"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "The story did not open")
        XCTAssertTrue(wait { title.isHittable }, "The story is not on screen")
        let viewer = app.otherElements["Story viewer"]
        XCTAssertTrue(viewer.exists)
        XCTAssertEqual(viewer.frame.width, web.frame.width, accuracy: 2, "The story does not fill the screen")
        XCTAssertGreaterThan(viewer.frame.height, web.frame.height * 0.8, "The story does not fill the screen")

        // The viewer goes on to the next person without loading anything again.
        app.buttons["Next story"].tap()
        XCTAssertTrue(app.staticTexts["Story of tray_two"].waitForExistence(timeout: 5))

        app.buttons["Close story"].tap()
        XCTAssertTrue(wait { !viewer.exists || !viewer.isHittable }, "The story did not close")
        XCTAssertTrue(wait { story.exists && story.isHittable }, "The tray did not come back")
        XCTAssertEqual(firstPost.frame.minY, postTop, accuracy: 2, "The feed moved")
    }

    @MainActor
    func testStoriesTrayHidesWhileADialogIsOpen() {
        let web = launch()
        let story = XCUIApplication().buttons["Story by tray_one, not seen"]
        XCTAssertTrue(story.waitForExistence(timeout: 20), "The tray did not appear")
        XCTAssertTrue(wait { story.exists && story.isHittable }, "The tray is not placed")

        // The tray is a native view above the page. It must not cover Instagram's menus and sheets.
        web.buttons["More options"].tap()
        XCTAssertTrue(web.buttons["Cancel"].waitForExistence(timeout: 5))
        XCTAssertTrue(wait { !story.exists || !story.isHittable }, "The tray covers the dialog")

        web.buttons["Cancel"].tap()
        XCTAssertTrue(wait { story.exists && story.isHittable }, "The tray did not come back")
    }

    @MainActor
    func testKeyboardLeavesTheMessageBoxVisible() throws {
        let app = launchApp(fixture: "direct")
        let box = app.webViews.firstMatch.textViews["Message"]
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        box.tap()
        let keyboard = app.keyboards.firstMatch
        try XCTSkipUnless(keyboard.waitForExistence(timeout: 5), "The simulator shows no software keyboard.")
        // Wait for the keyboard and the page to settle after the keyboard animation.
        XCTAssertTrue(wait { keyboard.isHittable })
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertLessThanOrEqual(box.frame.maxY, keyboard.frame.minY + 1, "The keyboard covers the message box")
        // The page fits above the keyboard: the title stays on screen and the box sits on the keyboard.
        let title = app.webViews.firstMatch.staticTexts["Messages with friend_one"]
        XCTAssertGreaterThanOrEqual(title.frame.minY, app.windows.firstMatch.frame.minY, "The page moved up")
    }

    @MainActor
    private func assertPost(
        _ title: String, isBelow barBottom: CGFloat, in web: XCUIElement, line: UInt = #line
    ) {
        waitForScrollToStop()
        let post = web.staticTexts[title]
        XCTAssertTrue(post.exists, "\(title) is missing", line: line)
        // The post header is 48 points high; its title is centred in it.
        let headerTop = post.frame.midY - 24
        XCTAssertEqual(headerTop, barBottom, accuracy: 12, "\(title) is not at the top", line: line)
    }

    /// The "Seen before" card: its text is the title and a second line.
    private static var seenCardLabel: NSPredicate { NSPredicate(format: "label BEGINSWITH 'Seen before'") }

    @MainActor
    private func seenCard(in web: XCUIElement) -> XCUIElement {
        web.staticTexts.matching(Self.seenCardLabel).firstMatch
    }

    private func waitForScrollToStop() {
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
    }

    /// Waits until the stories tray is placed above the feed, so every test starts from the same page.
    @MainActor
    private func waitForTray() {
        let story = XCUIApplication().buttons["Story by tray_one, not seen"]
        XCTAssertTrue(story.waitForExistence(timeout: 20), "The tray did not appear")
        XCTAssertTrue(wait { story.isHittable }, "The tray is not placed")
    }

    /// Checks `condition` again and again until it is true or the time is up.
    private func wait(timeout: TimeInterval = 10, until condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }
}
