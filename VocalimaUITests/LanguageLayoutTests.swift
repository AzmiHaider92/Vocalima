import XCTest
import Vision
import UIKit

final class LanguageLayoutTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testEnglishSystemLanguageRoundTrip() throws { try roundTrip(systemLanguage: "en") }
    func testArabicSystemLanguageRoundTrip() throws { try roundTrip(systemLanguage: "ar") }

    func testMultipleChoiceQuiz() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["Quiz"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["Quiz"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Start quiz"].waitForExistence(timeout: 10))
        app.buttons["Start quiz"].tap()
        let answer = app.buttons["قادر على التعافي وتجاوز الصعوبات"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["See results"].exists, "Continue only after answering")
        try snapshot(app, name: "quiz-question", checkEnglish: false)
        answer.tap()
        XCTAssertTrue(app.staticTexts["Correct!"].waitForExistence(timeout: 10))
        try snapshot(app, name: "quiz-answered", checkEnglish: false)
        app.buttons["See results"].tap()
        XCTAssertTrue(app.staticTexts["1 of 1 correct"].waitForExistence(timeout: 10))
        let again = app.buttons["Practice again"]
        XCTAssertTrue(again.exists && again.isHittable, "Restart must be reachable without scrolling")
        XCTAssertLessThan(again.frame.maxY, app.buttons["Quiz"].firstMatch.frame.minY, "Restart must sit above the tab bar")
        try snapshot(app, name: "quiz-results", checkEnglish: false)
        app.terminate()
    }

    private func snapshot(_ app: XCUIApplication, name: String, checkEnglish: Bool) throws {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
        guard checkEnglish, let image = shot.image.cgImage else { return }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate; request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        let words = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").lowercased()
        XCTAssertTrue(words.contains("language"), "English header must be readable, not mirrored. OCR: \(words)")
        XCTAssertTrue(words.contains("words per quiz"), "English control label must be readable, not mirrored. OCR: \(words)")
    }

    private func roundTrip(systemLanguage: String) throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(\(systemLanguage))", "-AppleLocale", systemLanguage == "ar" ? "ar_IL" : "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Language"].firstMatch.waitForExistence(timeout: 10))
        try snapshot(app, name: "\(systemLanguage)-english-initial", checkEnglish: true)
        for iteration in 0..<3 {
            let english = app.buttons["English"].firstMatch
            let arabic = app.buttons["العربية"].firstMatch
            XCTAssertLessThan(english.frame.midX, arabic.frame.midX, "English must stay left and العربية right")
            arabic.tap()
            XCTAssertTrue(app.staticTexts["اللغة"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["Language"].firstMatch.exists)
            if iteration == 0 { try snapshot(app, name: "\(systemLanguage)-arabic", checkEnglish: false) }
            XCTAssertLessThan(english.frame.midX, arabic.frame.midX, "Language control order must not reverse")
            english.tap()
            XCTAssertTrue(app.staticTexts["Language"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["اللغة"].firstMatch.exists)
        }
        try snapshot(app, name: "\(systemLanguage)-english-after-switching", checkEnglish: true)
        app.terminate()
    }
}
