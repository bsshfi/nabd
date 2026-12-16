import UserNotifications

/// ملحق الإشعارات: السيرفر يرسل نص عام ومعه المحتوى مشفّر، وهنا نفكه على الجهاز ونكتب الاسم والرسالة
class NotificationService: UNNotificationServiceExtension {
  private var done: ((UNNotificationContent) -> Void)?
  private var best: UNMutableNotificationContent?

  override func didReceive(_ request: UNNotificationRequest, withContentHandler handler: @escaping (UNNotificationContent) -> Void) {
    done = handler
    let c = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
    best = c
    if let j = request.content.userInfo["j"] as? String,
       let saved = UserDefaults(suiteName: "group.com.wamdarc.nabd")?.data(forKey: "nabd"),
       let t = NabdText.make(item: j, saved: saved) {
      c.title = t.title
      c.body = t.body
    }
    handler(c)
  }

  override func serviceExtensionTimeWillExpire() {
    if let d = done, let b = best { d(b) }
  }
}
