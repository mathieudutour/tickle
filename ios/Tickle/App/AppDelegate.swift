import BackgroundTasks
import UIKit
import UserNotifications

/// Background work: silent pushes and background refresh sync the space while the app is closed, and alerts can be
/// completed straight from the notification.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  static let refreshTask = "me.dutour.mathieu.tickle.refresh"
  static let reminderCategory = "reminder"
  static let doneAction = "done"

  let store = Store()
  let push = Push()
  let router = Router()
  /// The count on the app icon, as last set.
  private var badge: Int?

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    push.attach(store)
    trackBadge()
    #if DEBUG
      router.openFromLaunchArguments(store)
    #endif
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.setNotificationCategories([
      UNNotificationCategory(
        identifier: Self.reminderCategory,
        actions: [UNNotificationAction(identifier: Self.doneAction, title: "Fait", options: [])],
        intentIdentifiers: []
      ),
    ])
    BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
      Task { @MainActor in self.refresh(task as! BGAppRefreshTask) }
    }
    return true
  }

  // ---------- Badge ----------

  /// The app icon shows how many reminders « Aujourd’hui » has, kept up as the space, the day or « C’est moi »
  /// change, here or in a background sync. While the app stays closed, alerts carry the count (worker/space.ts).
  private func trackBadge() {
    let count = withObservationTracking {
      store.lookup.todayCount(store.lookup.me(push))
    } onChange: {
      Task { @MainActor [weak self] in self?.trackBadge() }
    }
    guard count != badge else { return }
    badge = count
    UNUserNotificationCenter.current().setBadgeCount(count, withCompletionHandler: nil)
  }

  // ---------- Background sync ----------

  /// Asks iOS to wake the app now and then to sync, in case a silent push didn't come through.
  func scheduleRefresh() {
    let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
    request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
    try? BGTaskScheduler.shared.submit(request)
  }

  private func refresh(_ task: BGAppRefreshTask) {
    scheduleRefresh()
    let work = Task { await store.syncOnce(timeout: .seconds(20)) }
    task.expirationHandler = { work.cancel() }
    Task {
      let synced = await work.value
      task.setTaskCompleted(success: synced)
    }
  }

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    push.tokenReceived(deviceToken)
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {}

  /// A silent push: something changed in the space while this phone wasn't connected.
  func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any]
  ) async -> UIBackgroundFetchResult {
    let before = store.space
    let synced = await store.syncOnce(timeout: .seconds(20))
    if !synced { return .failed }
    return store.space == before ? .noData : .newData
  }

  // ---------- Notifications ----------

  // The completion-handler forms, not the `async` ones: for an `async` one, Swift calls UIKit's handler from the
  // thread the method ended on, off the main thread here, and UIKit asserts it's on the main thread (a tapped alert
  // crashed the app). These answer on the main thread.

  /// Alerts show even with the app open, as they do in the web app.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void
  ) {
    let options: UNNotificationPresentationOptions = [.banner, .list, .sound]
    if Thread.isMainThread {
      completionHandler(options)
    } else {
      DispatchQueue.main.async { completionHandler(options) }
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping @Sendable () -> Void
  ) {
    let info = response.notification.request.content.userInfo
    let reminderId = info["reminderId"] as? String
    let url = info["url"] as? String
    let action = response.actionIdentifier
    let delivered = response.notification.date
    Task { @MainActor in
      await self.respond(action: action, reminderId: reminderId, url: url, delivered: delivered)
      completionHandler()
    }
  }

  /// iOS may suspend the app again as soon as the alert is answered: what it does is sent first.
  private func respond(action: String, reminderId: String?, url: String?, delivered: Date) async {
    // A reminder made elsewhere may not have reached this phone yet (silent pushes are throttled).
    if let reminderId, store.space.reminders[reminderId] == nil { await store.syncOnce(timeout: .seconds(10)) }
    if action == Self.doneAction, let reminderId {
      if let reminder = store.space.reminders[reminderId], !reminder.completed, !movedOn(reminder, since: delivered) {
        store.setCompleted(reminderId, true)
      }
      await store.syncOnce(timeout: .seconds(15))
    } else if let reminderId {
      router.open(reminder: reminderId, in: store)
    } else if url?.contains("aujourdhui") == true {
      router.show(.today)
    }
  }

  /// A repeating reminder already done for the time this alert was about (« Fait » on its early alert, then on its
  /// alert on time) is due later now: doing it again would skip its next time.
  private func movedOn(_ reminder: Reminder, since delivered: Date) -> Bool {
    guard reminder.repeat != nil, let due = reminder.due else { return false }
    let at = store.lookup.household.date(due.date, time: due.time ?? "23:59")
    return at > delivered.addingTimeInterval(TimeInterval((reminder.early ?? 0) * 60 + 300))
  }
}
