import Foundation
import UserNotifications

/// Free Apple ID installs expire after 7 days. Reads the real expiry date from the
/// app's signing profile and schedules reminders to reinstall before it stops opening.
enum AppExpiry {
    static var expiryDate: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let raw = String(data: data, encoding: .isoLatin1),
              let start = raw.range(of: "<?xml"), let end = raw.range(of: "</plist>"),
              let plistData = String(raw[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }()

    static var daysLeft: Int? {
        guard let d = expiryDate else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: d).day
    }

    static var summary: String {
        guard let d = expiryDate else { return "Expiry date unknown" }
        let when = d.formatted(date: .abbreviated, time: .shortened)
        guard let days = daysLeft else { return "Expires \(when)" }
        if d < Date() { return "Expired – reinstall with Sideloadly" }
        if days == 0 { return "Expires today (\(when)) – reinstall with Sideloadly" }
        return "Expires in \(days) day\(days == 1 ? "" : "s") (\(when))"
    }

    static func scheduleReminders() {
        guard let expiry = expiryDate else { return }
        let center = UNUserNotificationCenter.current()
        let ids = ["expiry-1day", "expiry-3h"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            let plans: [(String, Date, String)] = [
                (ids[0], expiry.addingTimeInterval(-24 * 3600), "OfferCheck stops working tomorrow. Plug into your PC and reinstall it with Sideloadly."),
                (ids[1], expiry.addingTimeInterval(-3 * 3600), "OfferCheck stops working in 3 hours. Reinstall it with Sideloadly.")
            ]
            for (id, date, body) in plans where date > Date() {
                let content = UNMutableNotificationContent()
                content.title = "Reinstall OfferCheck"
                content.body = body
                content.sound = .default
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                center.add(UNNotificationRequest(identifier: id, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
        }
    }
}
