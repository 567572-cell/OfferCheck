import Foundation

struct Standards: Codable, Equatable {
    var minPerMile: Double
    var minPerHour: Double
}

struct TimeWindow: Codable, Equatable {
    var enabled: Bool
    var startMinutes: Int   // minutes after midnight
    var endMinutes: Int

    func contains(_ date: Date) -> Bool {
        guard enabled else { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return startMinutes <= endMinutes ? (m >= startMinutes && m < endMinutes)
                                          : (m >= startMinutes || m < endMinutes)
    }
}

enum StandardsMode: String, Codable, CaseIterable, Identifiable {
    case auto = "Auto (by time)"
    case peak = "Always peak"
    case offPeak = "Always off-peak"
    var id: String { rawValue }
}

struct AppSettings: Codable, Equatable {
    var peak = Standards(minPerMile: 1.50, minPerHour: 14)
    var offPeak = Standards(minPerMile: 1.20, minPerHour: 11)
    var mode: StandardsMode = .auto
    var lunch = TimeWindow(enabled: true, startMinutes: 11 * 60 + 30, endMinutes: 14 * 60)
    var dinner = TimeWindow(enabled: true, startMinutes: 17 * 60, endMinutes: 21 * 60)
    var speakVerdicts = true
    var speakDetails = true
    var fallbackMph: Double = 12
    var fallbackMinutesPerStop: Double = 5
    var docReminderDays = 14
}

final class SettingsStore: ObservableObject {
    @Published var s: AppSettings {
        didSet { save() }
    }
    private let key = "appSettings.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            s = decoded
        } else {
            s = AppSettings()
        }
        SharedStore.shared.syncFallbacks(mph: s.fallbackMph, minutesPerStop: s.fallbackMinutesPerStop)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: key) }
        SharedStore.shared.syncFallbacks(mph: s.fallbackMph, minutesPerStop: s.fallbackMinutesPerStop)
    }

    func isPeak(at date: Date) -> Bool {
        switch s.mode {
        case .peak: return true
        case .offPeak: return false
        case .auto: return s.lunch.contains(date) || s.dinner.contains(date)
        }
    }

    func standards(at date: Date) -> Standards { isPeak(at: date) ? s.peak : s.offPeak }
}
