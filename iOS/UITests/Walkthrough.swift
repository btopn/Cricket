import XCTest

// Drives the real app and the real keyboard extension in a simulator. Speech
// comes from a file, everything after the microphone is the shipping path.
final class Walkthrough: XCTestCase {
  private let app = XCUIApplication()
  private let environment = ProcessInfo.processInfo.environment

  override func setUp() {
    continueAfterFailure = false
    app.launchEnvironment["CRICKET_REPLAY"] = environment["CRICKET_REPLAY"]
  }

  private func shoot(_ name: String) {
    let image = XCUIScreen.main.screenshot()
    let attachment = XCTAttachment(screenshot: image)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    if let folder = environment["CRICKET_SHOTS"] {
      try? image.pngRepresentation.write(to: URL(fileURLWithPath: folder + "/\(name).png"))
    }
  }

  private func wait(_ seconds: Double) { RunLoop.current.run(until: Date() + seconds) }

  @discardableResult
  private func find(
    _ element: XCUIElement, _ seconds: Double = 12, in host: XCUIApplication? = nil,
    line: UInt = #line
  ) -> XCUIElement {
    if !element.waitForExistence(timeout: seconds) {
      shoot("missing-line-\(line)")
      XCTFail("Missing \(element)\n\((host ?? app).debugDescription)", line: line)
    }
    return element
  }

  private func launch() {
    app.launch()
    let done = app.buttons["Done"]
    if done.waitForExistence(timeout: 3) { done.tap() }
    find(app.buttons["Start dictation"])
  }

  private func check(_ text: String, line: UInt = #line) {
    let words = text.lowercased()
    XCTAssert(words.contains("trail") && words.contains("coffee"), text, line: line)
  }

  func test1Setup() {
    app.launch()
    if !app.staticTexts["Add the keyboard"].waitForExistence(timeout: 4) {
      find(app.buttons["Keyboard setup"]).tap()
    }
    find(app.staticTexts["Add the keyboard"])
    wait(1)
    shoot("01-setup")

    // Turn the keyboard on by hand, exactly as a person would.
    app.buttons["Open Settings"].tap()
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    XCTAssert(settings.wait(for: .runningForeground, timeout: 20))
    // Settings first shows its main page, then travels to Cricket's own page.
    let keyboards = settings.staticTexts["Keyboards"]
    if !keyboards.waitForExistence(timeout: 15), settings.navigationBars["Apps"].exists {
      shoot("25-ios-apps")
      if settings.staticTexts["Cricket"].exists { open("Cricket", in: settings) }
    }
    if keyboards.exists {
      open("Keyboards", in: settings)
      flip(find(settings.switches["Cricket"], in: settings))
    } else {
      settings.terminate()
      settings.launch()
      for name in ["General", "Keyboard", "Keyboards", "Add New Keyboard", "Cricket", "Cricket"] {
        open(name, in: settings)
      }
    }
    let access = settings.switches["Allow Full Access"]
    if access.waitForExistence(timeout: 5) {
      flip(access)
      find(settings.alerts.buttons["Allow"].firstMatch, in: settings).tap()
    }
    wait(1)
    shoot("24-ios-keyboard-settings")
  }

  // Page titles can repeat a row's name, so ignore anything in the top bar.
  private func open(_ name: String, in settings: XCUIApplication, line: UInt = #line) {
    let kinds: [XCUIElement.ElementType] = [.staticText, .button, .cell]
    let matches = settings.descendants(matching: .any).matching(
      NSPredicate(
        format: "label BEGINSWITH %@ AND elementType IN %@", name, kinds.map(\.rawValue)))
    let top: CGFloat = settings.frame.height > 800 ? 120 : 76
    func row() -> XCUIElement? {
      let rows = matches.allElementsBoundByIndex.filter { $0.frame.minY > top }
      return rows.first { $0.label == name } ?? rows.first
    }
    wait(1.5)
    for _ in 0..<5 {
      if let row = row(), row.frame.maxY < settings.frame.height - 90 {
        row.tap()
        return wait(1)
      }
      settings.swipeUp(velocity: .slow)
      wait(1)
    }
    shoot("missing-\(name)")
    XCTFail("Missing \(name)\n\(settings.debugDescription)", line: line)
  }

  // Only the right side of a Settings row reacts to a tap.
  private func flip(_ row: XCUIElement) {
    if row.value as? String == "1" { return }
    row.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    wait(1)
  }

  func test2Dictate() {
    launch()
    wait(1)
    shoot("02-home")
    app.buttons["Start dictation"].tap()
    wait(2.2)
    shoot("03-listening")
    wait(3)
    let finish = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Finish'")).firstMatch
    find(finish).tap()
    wait(0.25)
    shoot("04-transcribing")
    let result = find(app.staticTexts["result"], 30)
    check(result.label)
    wait(1)
    shoot("05-result")

    app.buttons["Recents"].tap()
    find(app.staticTexts["Lock Recents"])
    wait(1)
    shoot("06-recents")
    app.buttons["Done"].tap()
  }

  func test3Settings() {
    launch()
    app.buttons["Settings"].tap()
    find(app.staticTexts["Live Preview"])
    wait(1)
    shoot("07-settings-general")
    app.swipeUp()
    wait(1)
    shoot("08-settings-general-more")
    for (index, page) in ["Models", "Commands", "Rewrite"].enumerated() {
      app.buttons[page].tap()
      wait(1)
      shoot("\(String(format: "%02d", 9 + index))-settings-\(page.lowercased())")
    }
    app.buttons["General"].tap()
    find(app.buttons["Voice Control"]).tap()
    wait(1)
    shoot("12-voice-control")
    app.buttons["Dot"].tap()
    wait(0.6)
    app.buttons["Voice Control"].tap()
    find(app.buttons["Auto"]).tap()
    wait(0.6)
    app.buttons["Appearance"].tap()
    find(app.buttons["Light"]).tap()
    wait(1)
    shoot("13-settings-light")
    app.buttons["Done"].tap()
    wait(1)
    shoot("14-home-light")
    app.buttons["Settings"].tap()
    find(app.buttons["Appearance"]).tap()
    find(app.buttons["Dark"]).tap()
  }

  private var micKey: XCUIElement { app.buttons["Start dictation"].firstMatch }

  // Keys with the same names exist on the system keyboard, so look for the mark.
  private func summonCricket(in host: XCUIApplication) {
    for _ in 0..<6 {
      // iOS explains the globe key once, over the whole keyboard.
      let tip = host.buttons["Continue"]
      if tip.exists {
        tip.tap()
        wait(1)
      }
      if host.buttons["Open Cricket"].waitForExistence(timeout: 4) { return }
      let next = host.buttons["Next keyboard"]
      if next.exists { next.tap() } else { break }
    }
    find(host.buttons["Open Cricket"], 2, in: host)
  }

  func test4KeyboardInCricket() {
    launch()
    app.buttons["Keyboard setup"].tap()
    let field = find(app.textViews["try"].exists ? app.textViews["try"] : app.textFields["try"])
    field.tap()
    summonCricket(in: app)
    wait(1)
    shoot("15-keyboard")
    for key in ["H", "i", "Space"] { find(app.keys[key]).tap() }
    XCTAssertEqual(field.value as? String, "Hi ")
    app.keys["Numbers"].tap()
    wait(0.5)
    shoot("16-keyboard-numbers")
    app.keys["Letters"].tap()
  }

  func test5KeyboardInAnotherApp() {
    launch()
    app.buttons["Settings"].tap()
    wait(1)
    app.buttons["Done"].tap()
    let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    safari.launch()
    let address = safari.textFields.firstMatch
    find(address, 30).tap()
    let tip = safari.buttons["Continue"]
    if tip.waitForExistence(timeout: 3) { tip.tap() }
    summonCricket(in: safari)
    wait(1)
    shoot("17-keyboard-in-safari")

    // First tap. The microphone is asleep, so the keyboard opens Cricket.
    safari.buttons["Start dictation"].tap()
    let confirm = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
    if confirm.waitForExistence(timeout: 2) { confirm.tap() }
    XCTAssert(app.wait(for: .runningForeground, timeout: 10), "The keyboard could not open Cricket")
    find(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'to go back'")).firstMatch)
    wait(1)
    shoot("18-swipe-back")
    safari.activate()
    let finish = find(safari.buttons["Finish dictation"])
    wait(4)
    finish.tap()
    wait(0.2)
    shoot("20-keyboard-transcribing")
    find(safari.buttons["Undo dictation"], 20)
    shoot("21-keyboard-inserted")
    check(safari.textFields.firstMatch.value as? String ?? "")

    // Second tap. Cricket is ready, so the person never leaves Safari.
    safari.buttons["Undo dictation"].tap()
    wait(0.5)
    safari.buttons["Start dictation"].tap()
    find(safari.buttons["Discard recording"], 5)
    XCTAssertEqual(safari.state, .runningForeground)
    wait(1)
    shoot("19-keyboard-listening")
    wait(1)
    safari.buttons["Discard recording"].tap()
    find(safari.buttons["Start dictation"], 5)
  }

  func test6Island() throws {
    let tall = XCUIScreen.main.screenshot().image.size.height > 800
    try XCTSkipUnless(tall, "This iPhone has no Dynamic Island")
    launch()
    app.buttons["Start dictation"].tap()
    wait(2)
    XCUIDevice.shared.press(.home)
    wait(6)
    shoot("22-dynamic-island")
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(
      forDuration: 1.2)
    wait(3)
    shoot("23-dynamic-island-open")
  }
}
