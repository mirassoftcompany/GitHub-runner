import XCTest

/// Opens the web app in Safari, adds it to the home screen, opens it from the icon and saves screenshots
/// (and the element tree when a step can't find what it needs) into OUT_DIR.
final class WebClipTests: XCTestCase {
  let env = ProcessInfo.processInfo.environment
  lazy var out = URL(fileURLWithPath: env["TEST_RUNNER_OUT_DIR"] ?? env["OUT_DIR"] ?? NSTemporaryDirectory())
  lazy var url = URL(string: env["TEST_RUNNER_CHECK_URL"] ?? env["CHECK_URL"] ?? "http://localhost:8765/app/")!
  lazy var title = env["TEST_RUNNER_ICON_TITLE"] ?? env["ICON_TITLE"] ?? "الملك"
  let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
  let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  func save(_ name: String) {
    let shot = XCUIScreen.main.screenshot()
    try? shot.pngRepresentation.write(to: out.appendingPathComponent("\(name).png"))
    let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
  }

  func dump(_ app: XCUIApplication, _ name: String) {
    try? app.debugDescription.write(to: out.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
  }

  /// Taps the first element whose label or identifier matches one of [names]; true when it found one.
  @discardableResult
  func tapAny(_ app: XCUIApplication, _ names: [String], timeout: TimeInterval = 6) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      for n in names {
        let p = NSPredicate(format: "label ==[c] %@ OR identifier ==[c] %@", n, n)
        // Buttons, menu items and cells only: the web page's own text can say the same words.
        for type in [XCUIElement.ElementType.button, .menuItem, .cell] {
          let e = app.descendants(matching: type).matching(p).firstMatch
          if e.exists && e.isHittable { e.tap(); return true }
        }
      }
      Thread.sleep(forTimeInterval: 0.5)
    } while Date() < deadline
    return false
  }

  func testAddToHomeScreenAndOpen() throws {
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    XCUIDevice.shared.system.open(url)
    XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30))
    sleep(UInt32(env["TEST_RUNNER_LOAD_WAIT"].flatMap(UInt32.init) ?? 40))
    save("1-safari")
    // Safari's own tip, then our install card, are closed first.
    tapAny(safari, ["Close", "xmark.circle.fill"], timeout: 3)
    sleep(1)
    // The install card appears a few seconds after the app; wait for it, close it, and wait until it has gone.
    if tapAny(safari, ["تمام", "Got it"], timeout: 15) {
      let card = safari.buttons["تمام"]
      for _ in 0..<10 where card.exists { sleep(1) }
    }
    tapAny(safari, ["Close", "xmark.circle.fill"], timeout: 2)
    sleep(2)
    save("1b-safari-clear")

    // Share: in the toolbar (iOS 17/18), or under the "…" menu (iOS 26).
    if !tapAny(safari, ["Share", "ShareButton", "مشاركة"], timeout: 4) {
      tapAny(safari, ["More", "MoreButton", "Page Menu", "TabBarItemTitle", "…"], timeout: 6)
      sleep(1)
      save("2-menu")
      if !tapAny(safari, ["Share", "مشاركة", "Share…"], timeout: 6) { dump(safari, "2-menu-tree") }
    }
    sleep(2)
    save("3-share-sheet")
    var found = tapAny(safari, ["Add to Home Screen", "إضافة إلى الشاشة الرئيسية"], timeout: 4)
    var swipes = 0
    while !found && swipes < 4 {
      safari.swipeUp(); swipes += 1; sleep(1)
      found = tapAny(safari, ["Add to Home Screen", "إضافة إلى الشاشة الرئيسية"], timeout: 2)
    }
    if !found { dump(safari, "3-share-tree"); XCTFail("Add to Home Screen not found"); return }
    sleep(3)
    save("4-add-dialog")
    dump(safari, "4-add-tree")
    // iOS 26 asks "Open as Web App" (on by default for a page with a manifest); leave it as it is.
    // The dialog is done when its "Open as Web App" row has gone; try the named button, then the
    // navigation bar's last button, then the top-right corner where "Add" sits.
    func dialogOpen() -> Bool {
      safari.staticTexts["Open as Web App"].exists || safari.switches["Open as Web App"].exists
        || safari.navigationBars["Add to Home Screen"].exists
    }
    var attempt = 0
    while dialogOpen() && attempt < 4 {
      switch attempt {
      case 0: tapAny(safari, ["Add", "إضافة"], timeout: 4)
      case 1:
        let bar = safari.navigationBars.firstMatch
        let buttons = bar.buttons.allElementsBoundByIndex.filter { $0.isHittable }
        buttons.max(by: { $0.frame.maxX < $1.frame.maxX })?.tap()
      default:
        safari.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.03)).tap()
      }
      attempt += 1
      sleep(3)
    }
    save("4b-after-add")
    if dialogOpen() { dump(safari, "4b-after-add-tree"); XCTFail("Add did not close the dialog"); return }

    XCUIDevice.shared.press(.home)
    sleep(2)
    save("5-home")
    let icon = springboard.icons[title]
    _ = icon.waitForExistence(timeout: 10)
    // A new icon lands on the next free home-screen page.
    var pages = 0
    while !(icon.exists && icon.isHittable) && pages < 4 {
      springboard.swipeLeft(); sleep(1); pages += 1
    }
    if !(icon.exists && icon.isHittable) { dump(springboard, "5-home-tree"); XCTFail("Icon \(title) not found"); return }
    save("5b-home-icon")
    icon.tap()
    sleep(UInt32(env["TEST_RUNNER_LOAD_WAIT"].flatMap(UInt32.init) ?? 40))
    save("6-standalone")
    sleep(5)
    save("7-standalone-later")
    // Inside the app: the demo picker, then the owner's home with its bottom bar (taps by position).
    springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.786)).tap()
    sleep(6)
    save("8a-demo-picker")
    springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.435)).tap()
    sleep(12)
    save("8b-owner-home")
  }
}
