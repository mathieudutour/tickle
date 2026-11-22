import Foundation
import Observation
import SwiftUI

/// A screen of the app, as the web app's routes (src/lib/router.ts).
enum Route: Hashable, Sendable {
  case today
  case list(String)
  case tag(String)
  case settings
}

/// Where the app is. On iPhone, `path` is the navigation stack above the lists; on iPad, `selection` is the screen
/// beside the sidebar and `selectedReminder` the one in the inspector.
@MainActor
@Observable
final class Router {
  var path: [Route] = [] {
    // Editing in place belongs to the screen it started on: going back, or to another screen, ends it.
    didSet { if path != oldValue { editingReminder = nil } }
  }
  var selection: Route? = .today {
    // Another screen beside the sidebar: the details beside it no longer belong (`open(reminder:)` picks one after).
    didSet { if selection != oldValue { selectedReminder = nil } }
  }
  /// The reminder whose details are open: a sheet on iPhone, the inspector on iPad.
  var selectedReminder: String?
  /// The reminder being edited in place in its row (iPhone).
  var editingReminder: String?
  /// A reminder whose details were opened while it was being made in place, before it had a title: closing them
  /// without one drops it.
  var untitledDetails: String?
  /// An invitation link opened in the app, waiting for confirmation.
  var joinKey: String?

  func show(_ route: Route) {
    selection = route
    if homeShown { path = [route] } else { waiting = [route] }
  }

  /// Home hasn't been on screen yet (launch, an alert tapped while the app was closed): what's opened meanwhile waits
  /// for it. Pushed before Home was ever drawn, Home's rows no longer open anything once back on it.
  private var homeShown = false
  private var waiting: [Route]?

  func homeAppeared() {
    guard !homeShown else { return }
    homeShown = true
    guard let waiting else { return }
    self.waiting = nil
    // Once Home is laid out, without the push animation: it opens straight on that screen.
    Task { @MainActor in
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { path = waiting }
    }
  }

  /// Joining another space: nothing shown or edited belongs to it.
  func leaveSpace() {
    editingReminder = nil
    selectedReminder = nil
  }

  /// Opens a reminder from a notification: its list, then its details.
  func open(reminder id: String, in store: Store) {
    guard let reminder = store.space.reminders[id] else { return }
    show(.list(reminder.listId))
    selectedReminder = id
  }

  #if DEBUG
    /// Opens a screen at launch, for checking it in the simulator: `-TickleOpen today`, `list:ID`, `tag:NAME`,
    /// `settings`, `reminder:ID`.
    func openFromLaunchArguments(_ store: Store) {
      guard let target = UserDefaults.standard.string(forKey: "TickleOpen") else { return }
      let parts = target.split(separator: ":", maxSplits: 1).map(String.init)
      switch parts.first {
      case "today": show(.today)
      case "settings": show(.settings)
      case "list" where parts.count == 2: show(.list(parts[1]))
      case "tag" where parts.count == 2: show(.tag(parts[1]))
      case "reminder" where parts.count == 2: open(reminder: parts[1], in: store)
      default: break
      }
    }
  #endif

  /// Invitation links: https://…/#rejoindre=KEY (universal link) or tickle://rejoindre/KEY.
  func handle(_ url: URL) {
    let fragment = url.fragment ?? ""
    var key: String?
    if fragment.hasPrefix("rejoindre=") {
      key = String(fragment.dropFirst("rejoindre=".count))
    } else if url.scheme == "tickle", url.host == "rejoindre" {
      key = url.pathComponents.dropFirst().first
    }
    // A cut or mangled link isn't a key the server knows: joining it would leave this phone waiting forever.
    if let key = key.flatMap({ inviteKey(from: $0) }) { joinKey = key }
  }
}
