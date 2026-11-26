import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var monitor: OfferMonitor

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Which standards", selection: $settings.s.mode) {
                        ForEach(StandardsMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                } footer: {
                    Text(settings.isPeak(at: Date()) ? "Right now: peak" : "Right now: off-peak")
                }

                standardsSection("Peak minimums", $settings.s.peak)
                standardsSection("Off-peak minimums", $settings.s.offPeak)

                Section("Peak hours") {
                    windowRow("Lunch", $settings.s.lunch)
                    windowRow("Dinner", $settings.s.dinner)
                }

                Section {
                    Toggle("Speak verdicts", isOn: $settings.s.speakVerdicts)
                    Toggle("Include £/mile and £/hour", isOn: $settings.s.speakDetails)
                        .disabled(!settings.s.speakVerdicts)
                } header: { Text("Voice") } footer: {
                    Text("Plays through your phone speaker or car Bluetooth/CarPlay audio.")
                }

                Section {
                    Stepper(value: $settings.s.fallbackMph, in: 5...40, step: 1) {
                        Text("Average speed: \(Int(settings.s.fallbackMph)) mph")
                    }
                    Stepper(value: $settings.s.fallbackMinutesPerStop, in: 0...20, step: 1) {
                        Text("Wait per stop: \(Int(settings.s.fallbackMinutesPerStop)) min")
                    }
                } header: { Text("When the offer shows no time") } footer: {
                    Text("Used to estimate trip time (mostly Deliveroo). Takes effect next time you start screen reading.")
                }

                Section("How stars work") {
                    Text("""
                    Each offer gets stars for £/mile and £/hour against your minimum:
                    ★ under 75% · ★★ under your minimum · ★★★ at it · ★★★★ 15%+ over · ★★★★★ 35%+ over.
                    The overall rating is the average, capped at one star above the weaker side.
                    """).font(.footnote)
                }
            }
            .offerCheckNav("Standards")
            .onChange(of: settings.s) { _ in monitor.rerateLatest() }
        }
    }

    private func standardsSection(_ title: String, _ std: Binding<Standards>) -> some View {
        Section(title) {
            Stepper(value: std.minPerMile, in: 0.5...5, step: 0.05) {
                HStack { Text("Per mile"); Spacer(); Text(Fmt.money(std.wrappedValue.minPerMile)).bold() }
            }
            Stepper(value: std.minPerHour, in: 5...40, step: 0.5) {
                HStack { Text("Per hour"); Spacer(); Text(Fmt.money(std.wrappedValue.minPerHour)).bold() }
            }
        }
    }

    private func windowRow(_ label: String, _ w: Binding<TimeWindow>) -> some View {
        VStack(alignment: .leading) {
            Toggle(label, isOn: w.enabled)
            if w.wrappedValue.enabled {
                HStack {
                    DatePicker("From", selection: minutesBinding(w.startMinutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Text("to")
                    DatePicker("To", selection: minutesBinding(w.endMinutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
            }
        }
    }

    private func minutesBinding(_ m: Binding<Int>) -> Binding<Date> {
        Binding<Date>(
            get: {
                Calendar.current.date(bySettingHour: m.wrappedValue / 60, minute: m.wrappedValue % 60,
                                      second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                m.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}
