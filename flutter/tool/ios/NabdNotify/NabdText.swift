import CryptoKit
import Foundation

/// نص الإشعار من البيانات المشفّرة (نفس Push.show في التطبيق)
enum NabdText {
  static let kinds = ["text": "رسالة", "voice": "🎤 رسالة صوتية", "photo": "📷 صورة", "draw": "🎨 رسمة", "sticker": "🧸 ملصق"]

  static func b64(_ s: String) -> Data? {
    var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while t.count % 4 != 0 { t += "=" }
    return Data(base64Encoded: t)
  }

  /// AES-GCM: ‏[iv ١٢][النص المشفّر][tag ١٦]
  static func open(_ s: String, _ key: SymmetricKey) -> Data? {
    guard let d = b64(s), let box = try? AES.GCM.SealedBox(combined: d) else { return nil }
    return try? AES.GCM.open(box, using: key)
  }

  static func json(_ d: Data?) -> [String: Any]? {
    guard let d = d else { return nil }
    return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
  }

  /// رأس الرسالة: ‏[الطول ٤ بايت][JSON]
  static func head(_ d: Data?) -> [String: Any]? {
    guard let d = d, d.count > 4 else { return nil }
    let b = [UInt8](d.prefix(4)), n = Int(b[0]) << 24 | Int(b[1]) << 16 | Int(b[2]) << 8 | Int(b[3])
    guard n > 0, d.count >= 4 + n else { return nil }
    return json(d.subdata(in: (d.startIndex + 4)..<(d.startIndex + 4 + n)))
  }

  static func make(item: String, saved: Data) -> (title: String, body: String)? {
    guard let it = json(item.data(using: .utf8)), let s = json(saved), let raw = s["key"] as? String, let kd = b64(raw) else { return nil }
    let key = SymmetricKey(data: kd)
    let names = s["names"] as? [String: String] ?? [:], fem = s["fem"] as? [String] ?? [], mine = s["mine"] as? [String] ?? [], locked = s["locked"] as? [String] ?? []
    func nm(_ k: String) -> String { names[it[k] as? String ?? ""] ?? "أحد العائلة" }
    func isF(_ k: String) -> Bool { fem.contains(it[k] as? String ?? "") }
    func preview() -> String? { json(open(it["p"] as? String ?? "", key))?["x"] as? String }

    switch it["t"] as? String {
    case "n":
      return ("💓 \(nm("f")) \(isF("f") ? "تناديك" : "يناديك")", "افتح نبض ورد \(isF("f") ? "عليها" : "عليه") بصوت أو كتابة أو صورة أو رسمة")
    case "m":
      let k = it["k"] as? String ?? "text", chat = it["chat"] as? String ?? "g", from = nm("s")
      if k == "ev" {
        guard let x = preview(), !x.isEmpty else { return nil }
        var kind = "buy"
        if let t = head(open(it["b"] as? String ?? "", key))?["text"] as? String, let e = json(t.data(using: .utf8)), let v = e["t"] as? String { kind = v }
        return (kind == "task" ? "✅ مهامي" : kind == "rw" ? "🎁 المكافآت" : "🛒 نبي من البقالة", x)
      }
      if k == "react" {
        guard let e = head(open(it["b"] as? String ?? "", key))?["e"] as? String, !e.isEmpty else { return nil }
        return (from, e == "⭐" ? "\(isF("s") ? "عطتك" : "عطاك") نجمة ⭐ على رسالتك" : "\(isF("s") ? "تفاعلت" : "تفاعل") \(e) على رسالتك")
      }
      var title = from
      if chat == "g" {
        title = "\(from) · \(s["group"] as? String ?? "العائلة")"
      } else if mine.count > 1 {
        let to = chat.split(separator: ":").dropFirst().map(String.init).first { $0 != it["s"] as? String }
        if let t = to, let n = names[t] { title = "\(from) ← \(n)" }
      }
      if locked.contains(chat) { return (title, "رسالة جديدة 🔒") }
      return (title, (k == "text" ? preview() : nil) ?? kinds[k] ?? "رسالة")
    default:
      return nil
    }
  }
}
