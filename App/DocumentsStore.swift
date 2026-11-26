import Foundation
import UIKit
import Vision
import UserNotifications

struct DriverDocument: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var fileName: String
    var expiry: Date?
    var addedAt = Date()
}

/// Licences, insurance etc. stored on the phone, with expiry reminders.
final class DocumentsStore: ObservableObject {
    @Published private(set) var docs: [DriverDocument] = []

    private var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DriverDocs", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private var indexURL: URL { folder.appendingPathComponent("index.json") }

    init() {
        if let data = try? Data(contentsOf: indexURL),
           let decoded = try? JSONDecoder().decode([DriverDocument].self, from: data) {
            docs = decoded
        }
    }

    func fileURL(for doc: DriverDocument) -> URL { folder.appendingPathComponent(doc.fileName) }

    func image(for doc: DriverDocument) -> UIImage? { UIImage(contentsOfFile: fileURL(for: doc).path) }

    @discardableResult
    func add(title: String, image: UIImage, expiry: Date?, reminderDays: Int) -> DriverDocument? {
        let name = "\(UUID().uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.85) else { return nil }
        do { try data.write(to: folder.appendingPathComponent(name), options: [.atomic, .completeFileProtection]) }
        catch { return nil }
        let doc = DriverDocument(title: title, fileName: name, expiry: expiry)
        docs.append(doc)
        save()
        scheduleReminder(for: doc, daysBefore: reminderDays)
        return doc
    }

    func update(_ doc: DriverDocument, reminderDays: Int) {
        guard let i = docs.firstIndex(where: { $0.id == doc.id }) else { return }
        docs[i] = doc
        save()
        scheduleReminder(for: doc, daysBefore: reminderDays)
    }

    func delete(_ doc: DriverDocument) {
        try? FileManager.default.removeItem(at: fileURL(for: doc))
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: reminderIDs(doc))
        docs.removeAll { $0.id == doc.id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(docs) { try? data.write(to: indexURL, options: .atomic) }
    }

    // MARK: Reminders
    private func reminderIDs(_ doc: DriverDocument) -> [String] { ["doc-\(doc.id)-before", "doc-\(doc.id)-day"] }

    func scheduleReminder(for doc: DriverDocument, daysBefore: Int) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: reminderIDs(doc))
        guard let expiry = doc.expiry else { return }
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            let cal = Calendar.current
            let plans: [(String, Date?, String)] = [
                (self.reminderIDs(doc)[0], cal.date(byAdding: .day, value: -daysBefore, to: expiry),
                 "\(doc.title) expires in \(daysBefore) days"),
                (self.reminderIDs(doc)[1], expiry, "\(doc.title) expires today")
            ]
            for (id, date, body) in plans {
                guard var fire = date else { continue }
                fire = cal.date(bySettingHour: 10, minute: 0, second: 0, of: fire) ?? fire
                guard fire > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Document expiring"
                content.body = body
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }

    // MARK: Read the expiry date off the document (on-device)
    /// Returns the latest future-looking date printed on the document — usually the expiry.
    static func suggestExpiry(from image: UIImage, completion: @escaping (Date?) -> Void) {
        guard let cg = image.cgImage else { completion(nil); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["en-GB"]
            let handler = VNImageRequestHandler(cgImage: cg, orientation: .init(image.imageOrientation), options: [:])
            try? handler.perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            let dates = lines.flatMap(Self.dates(in:))
            let future = dates.filter { $0 > Date() }
            let pick = future.max() ?? dates.max()
            DispatchQueue.main.async { completion(pick) }
        }
    }

    /// UK-style dates: 12/03/2027, 12.03.27, 12 MAR 2027, plus anything NSDataDetector finds.
    static func dates(in line: String) -> [Date] {
        var out: [Date] = []
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        for m in OfferParser.matches(#"(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})"#, in: line) {
            guard let d = Int(m[1]), let mo = Int(m[2]), var y = Int(m[3]) else { continue }
            if y < 100 { y += 2000 }
            if let date = Calendar.current.date(from: DateComponents(year: y, month: mo, day: d)),
               (1...31).contains(d), (1...12).contains(mo) { out.append(date) }
        }
        for fmt in ["dd MMM yyyy", "d MMM yyyy", "dd MMMM yyyy", "d MMMM yyyy"] {
            f.dateFormat = fmt
            for m in OfferParser.matches(#"\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}"#, in: line) {
                if let d = f.date(from: m[0].capitalized) { out.append(d) }
            }
        }
        if out.isEmpty, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            let range = NSRange(line.startIndex..., in: line)
            out += detector.matches(in: line, range: range).compactMap(\.date)
        }
        return out
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
