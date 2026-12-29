import XCTest

/// Uses the app the way a person would, and saves a picture of each screen.
final class AppFlowTests: XCTestCase {
    private let fixtures = ProcessInfo.processInfo.environment["AUDORA_FIXTURES"] ?? ""

    override func setUp() { continueAfterFailure = false }

    private func launch(_ environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = environment
        app.launch()
        return app
    }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 1.2)
        let folder = URL(fileURLWithPath: "/tmp/audora-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    func test1VideoToMP3ThenPlayShareAndManage() {
        let app = launch(["AUDORA_OPEN": "\(fixtures)/clip.mp4", "AUDORA_DARK": "0"])
        XCTAssertTrue(app.buttons["convert"].waitForExistence(timeout: 30))
        snap("02-video-to-mp3")
        app.buttons["trimAudio"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        snap("03-trim-in-converter")
        app.buttons["Cancel"].tap()
        app.buttons["convert"].tap()
        XCTAssertTrue(app.buttons["playResult"].waitForExistence(timeout: 60))
        snap("04-done")
        app.buttons["playResult"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        snap("05-player")
        app.buttons["Close player"].tap()

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Recent"].waitForExistence(timeout: 5))
        snap("06-home-with-file")

        app.buttons["Files"].firstMatch.tap()
        XCTAssertTrue(app.buttons["More for clip.mp3"].waitForExistence(timeout: 5))
        snap("07-files")
        app.buttons["More for clip.mp3"].tap()
        snap("08-file-menu")
        app.buttons["Save to Files"].tap()
        snap("09-save-to-files")
        app.terminate()
    }

    func test2TrimmerExportsSelection() {
        let app = launch(["AUDORA_TRIM": "\(fixtures)/song.m4a", "AUDORA_DARK": "1"])
        let start = app.descendants(matching: .any)["startHandle"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.press(forDuration: 0.1, thenDragTo: app.buttons["Play selection"])
        let from = start.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: -50, dy: 0)))
        snap("10-trimmer-dark")
        app.buttons["Play selection"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        app.buttons["exportSelection"].tap()
        XCTAssertTrue(app.buttons["exportConfirm"].waitForExistence(timeout: 5))
        snap("11-export-options")
        app.buttons["exportConfirm"].tap()
        XCTAssertTrue(app.buttons["playResult"].waitForExistence(timeout: 60))
        snap("12-trim-done")
    }

    func test3AudioConverterToM4A() {
        let app = launch(["AUDORA_OPEN": "\(fixtures)/voice.wav", "AUDORA_DARK": "0"])
        XCTAssertTrue(app.buttons["format-m4a"].waitForExistence(timeout: 30))
        app.buttons["format-m4a"].tap()
        snap("13-audio-converter")
        app.buttons["convert"].tap()
        XCTAssertTrue(app.buttons["playResult"].waitForExistence(timeout: 60))
        app.buttons["Done"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Conversions"].firstMatch.tap()
        snap("14-queue")
        app.buttons["History"].tap()
        snap("15-history")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Appearance"].waitForExistence(timeout: 5))
        snap("16-settings")
        app.buttons["Dark"].tap()
        snap("17-settings-dark")
        app.buttons["Home"].firstMatch.tap()
        snap("18-home-dark")
        app.buttons["Batch Convert"].tap()
        snap("19-batch")
    }

    func test4DamagedFileShowsClearError() {
        let app = launch(["AUDORA_OPEN": "\(fixtures)/silent.mp4", "AUDORA_DARK": "0"])
        XCTAssertTrue(app.alerts["No sound found"].waitForExistence(timeout: 30))
        snap("20-error")
        app.alerts.buttons["OK"].tap()
    }

    /// The build adds a video to the simulator’s Photos before this runs.
    func test5PhotosPickerAndFilesPicker() {
        let app = launch(["AUDORA_DARK": "0"])
        app.buttons["fromFiles"].tap()
        snap("21-files-picker")
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.waitForExistence(timeout: 10) { cancel.tap() } else { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(app.buttons["fromPhotos"].waitForExistence(timeout: 10))
        app.buttons["fromPhotos"].tap()
        let video = app.images.matching(NSPredicate(format: "label BEGINSWITH[c] 'Video'")).firstMatch
        XCTAssertTrue(video.waitForExistence(timeout: 40), app.debugDescription)
        snap("22-photos-picker")
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let add = app.buttons["Add"].firstMatch
        if add.waitForExistence(timeout: 3) { add.tap() }
        XCTAssertTrue(app.buttons["convert"].waitForExistence(timeout: 60))
        snap("23-from-photos")
        app.buttons["convert"].tap()
        XCTAssertTrue(app.buttons["playResult"].waitForExistence(timeout: 60))
    }

    func test0FirstLaunch() {
        let app = launch(["AUDORA_DARK": "0"])
        XCTAssertTrue(app.staticTexts["Convert Your Video"].waitForExistence(timeout: 30))
        snap("01-first-launch")
    }
}
