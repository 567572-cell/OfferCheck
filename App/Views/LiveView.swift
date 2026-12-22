import SwiftUI
import ReplayKit

struct LiveView: View {
    @EnvironmentObject var monitor: OfferMonitor
    @EnvironmentObject var pip: PiPController
    @EnvironmentObject var shift: ShiftTracker
    @EnvironmentObject var history: HistoryStore
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Card preview – this same layer becomes the floating window.
                    PiPHostView(controller: pip)
                        .aspectRatio(PiPController.cardSize.width / PiPController.cardSize.height, contentMode: .fit)
                        .frame(maxWidth: .infinity)

                    HStack {
                        Button {
                            monitor.simulateOffer()
                        } label: { Label("Test card & voice", systemImage: "play.circle") }
                        .buttonStyle(.bordered)
                        Spacer()
                        expiryBadge
                    }

                    stepsCard
                    shiftCard
                }
                .padding()
            }
            .offerCheckNav("Live")
        }
        .onAppear { monitor.refreshCard() }
    }

    private var expiryBadge: some View {
        let days = AppExpiry.daysLeft ?? 99
        return Text(AppExpiry.summary)
            .font(.caption.weight(.semibold))
            .multilineTextAlignment(.trailing)
            .foregroundStyle(days <= 1 ? .red : days <= 2 ? .orange : .secondary)
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Start your shift").font(.headline)

            row(done: shift.isOnShift, number: 1, title: "Start shift tracking",
                detail: "Tracks time and distance, and keeps OfferCheck running in the background.") {
                Button(shift.isOnShift ? "Stop" : "Start") {
                    shift.isOnShift ? shift.stop() : shift.start()
                }
                .buttonStyle(.borderedProminent)
                .tint(shift.isOnShift ? .red : .green)
            }

            row(done: monitor.isBroadcasting, number: 2, title: "Turn on screen reading",
                detail: "Tap the button, choose “OfferCheck Reader”, then Start Broadcast.") {
                BroadcastButton()
                    .frame(width: 50, height: 50)
            }

            row(done: pip.isActive, number: 3, title: "Float the card",
                detail: "Pops the card out over your driver app. It also floats on its own when you leave this app.") {
                Button(pip.isActive ? "Hide" : "Float") { pip.isActive ? pip.stop() : pip.start() }
                    .buttonStyle(.bordered)
                    .disabled(!pip.isPossible && !pip.isActive)
            }

            Text("Then open Uber Eats or Deliveroo and go online.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func row<Accessory: View>(done: Bool, number: Int, title: String, detail: String,
                                      @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .font(.title2).foregroundStyle(done ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            accessory()
        }
    }

    private var shiftCard: some View {
        let today = DaySummary(history.recordsOn(Date()))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Today").font(.headline)
            HStack {
                stat("Shift", shift.isOnShift ? Fmt.duration(shift.elapsed) : "–")
                stat("Distance", shift.isOnShift ? String(format: "%.1f mi", shift.miles) : "–")
                stat("Earned", Fmt.money(today.acceptedEarnings))
            }
            HStack {
                stat("Offers", "\(today.count)")
                stat("Accepted", "\(today.accepted)")
                stat("Not taken", "\(today.rejected)")
            }
            if today.count > 0 {
                HStack {
                    stat("Avg fare", Fmt.money(today.avgFare))
                    stat("Avg / mi", Fmt.money(today.avgPerMile))
                    stat("Avg / hr", Fmt.money(today.avgPerHour))
                }
            }
            Text(settings.isPeak(at: Date()) ? "Using PEAK standards now" : "Using OFF-PEAK standards now")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.body, design: .rounded).weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Apple's system broadcast button, pre-set to our extension.
struct BroadcastButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        picker.preferredExtension = Self.extensionBundleID()
        picker.showsMicrophoneButton = false
        return picker
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}

    /// Reads the extension's real bundle ID (sideloading tools may rename it).
    static func extensionBundleID() -> String {
        if let plugins = Bundle.main.builtInPlugInsURL,
           let items = try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil) {
            for url in items where url.pathExtension == "appex" {
                if let b = Bundle(url: url), let id = b.bundleIdentifier { return id }
            }
        }
        return (Bundle.main.bundleIdentifier ?? "") + ".OfferReader"
    }
}
