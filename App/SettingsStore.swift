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
    // v3
    var costPerMile: Double = 0.08        // fuel + wear, £ per mile
    var rateAfterCosts = false            // score on take-home instead of gross
    var minFare: Double = 0               // 0 = off
    var maxMiles: Double = 0              // 0 = off
    var alertIfReaderStops = true
    var chimes = true

    init() {}

    // Decode older saved settings without losing them (missing keys -> defaults).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        peak = try c.decodeIfPresent(Standards.self, forKey: .peak) ?? d.peak
        offPeak = try c.decodeIfPresent(Standards.self, forKey: .offPeak) ?? d.offPeak
        mode = try c.decodeIfPresent(StandardsMode.self, forKey: .mode) ?? d.mode
        lunch = try c.decodeIfPresent(TimeWindow.self, forKey: .lunch) ?? d.lunch
        dinner = try c.decodeIfPresent(TimeWindow.self, forKey: .dinner) ?? d.dinner
        speakVerdicts = try c.decodeIfPresent(Bool.self, forKey: .speakVerdicts) ?? d.speakVerdicts
        speakDetails = try c.decodeIfPresent(Bool.self, forKey: .speakDetails) ?? d.speakDetails
        fallbackMph = try c.decodeIfPresent(Double.self, forKey: .fallbackMph) ?? d.fallbackMph
        fallbackMinutesPerStop = try c.decodeIfPresent(Double.self, forKey: .fallbackMinutesPerStop) ?? d.fallbackMinutesPerStop
        docReminderDays = try c.decodeIfPresent(Int.self, forKey: .docReminderDays) ?? d.docReminderDays
        costPerMile = try c.decodeIfPresent(Double.self, forKey: .costPerMile) ?? d.costPerMile
        rateAfterCosts = try c.decodeIfPresent(Bool.self, forKey: .rateAfterCosts) ?? d.rateAfterCosts
        minFare = try c.decodeIfPresent(Double.self, forKey: .minFare) ?? d.minFare
        maxMiles = try c.decodeIfPresent(Double.self, forKey: .maxMiles) ?? d.maxMiles
        alertIfReaderStops = try c.decodeIfPresent(Bool.self, forKey: .alertIfReaderStops) ?? d.alertIfReaderStops
        chimes = try c.decodeIfPresent(Bool.self, forKey: .chimes) ?? d.chimes
    }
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
