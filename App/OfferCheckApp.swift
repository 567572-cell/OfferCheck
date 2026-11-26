import SwiftUI

@main
@MainActor
struct OfferCheckApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var history: HistoryStore
    @StateObject private var shift: ShiftTracker
    @StateObject private var pip: PiPController
    @StateObject private var monitor: OfferMonitor
    @StateObject private var docs = DocumentsStore()

    init() {
        let settings = SettingsStore()
        let history = HistoryStore()
        let shift = ShiftTracker()
        let pip = PiPController()
        _settings = StateObject(wrappedValue: settings)
        _history = StateObject(wrappedValue: history)
        _shift = StateObject(wrappedValue: shift)
        _pip = StateObject(wrappedValue: pip)
        _monitor = StateObject(wrappedValue: OfferMonitor(settings: settings, history: history, shift: shift, pip: pip))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(history)
                .environmentObject(shift)
                .environmentObject(pip)
                .environmentObject(monitor)
                .environmentObject(docs)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    var body: some View {
        TabView {
            LiveView().tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
            HistoryView().tabItem { Label("Offers", systemImage: "list.bullet.rectangle") }
            DocumentsView().tabItem { Label("Papers", systemImage: "doc.text.fill") }
            SettingsView().tabItem { Label("Standards", systemImage: "slider.horizontal.3") }
        }
    }
}

/// Every screen shows the "OfferCheck" title – the screen reader uses it to
/// ignore this app's own screens.
extension View {
    func offerCheckNav(_ subtitle: String) -> some View {
        self.navigationTitle("OfferCheck · \(subtitle)").navigationBarTitleDisplayMode(.inline)
    }
}

enum Fmt {
    static func money(_ v: Double) -> String { String(format: "£%.2f", v) }
    static func duration(_ t: TimeInterval) -> String {
        let s = Int(t); return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}
