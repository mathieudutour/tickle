import XCTest
@testable import Tickle

/// Pasted invitation links are read as the web app reads them (`keyFromLink` in src/components/Sharing.tsx).
final class SettingsTests: XCTestCase {
  func testAnInvitationLinkOrAKeyGivesTheKey() {
    let key = "AbCdEfGhIjKlMnOpQrSt_-12"
    XCTAssertEqual(inviteKey(from: "https://tickle.example/#rejoindre=\(key)"), key)
    XCTAssertEqual(inviteKey(from: "Rejoins mes listes sur Tickle : https://tickle.example/#rejoindre=\(key) "), key)
    XCTAssertEqual(inviteKey(from: "  \(key)\n"), key)
    XCTAssertNil(inviteKey(from: "https://tickle.example/"))
    XCTAssertNil(inviteKey(from: "trop-court"))
  }

  /// Keys the server wouldn't know (worker/index.ts) are refused rather than joined: the phone would wait forever.
  func testKeysTheServerDoesntRouteAreRefused() {
    XCTAssertNil(inviteKey(from: "AbCdEfGhIjKlMnOpQrSté"))
    XCTAssertNil(inviteKey(from: String(repeating: "a", count: 65)))
    XCTAssertEqual(inviteKey(from: "https://tickle.example/#rejoindre=AbCdEfGhIjKlMnOpQrSt&x=1"), "AbCdEfGhIjKlMnOpQrSt")
  }

  /// A link opened in the app only asks to join a key the server knows.
  @MainActor
  func testLinksOpenedInTheAppAreChecked() {
    let router = Router()
    router.handle(URL(string: "https://tickle.example/#rejoindre=coupé")!)
    XCTAssertNil(router.joinKey)
    router.handle(URL(string: "tickle://rejoindre/AbCdEfGhIjKlMnOpQrSt")!)
    XCTAssertEqual(router.joinKey, "AbCdEfGhIjKlMnOpQrSt")
  }
}
