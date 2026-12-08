import AVFoundation

final class Speaker {
    private let synth = AVSpeechSynthesizer()

    func say(_ record: OfferRecord, details: Bool) {
        let r = record.rating
        var text = "\(r.stars) star\(r.stars == 1 ? "" : "s"). \(r.verdict)."
        if record.offer.stops > 1 { text += " \(record.offer.stops) drops." }
        if details {
            text += " \(money(record.offer.fare)), \(oneDP(record.offer.miles)) miles."
            text += " \(money(r.perMile)) a mile, \(money(r.perHour)) an hour."
        }
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = 0.52
        synth.speak(u)
    }

    func sayText(_ text: String) {
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = 0.52
        synth.speak(u)
    }

    private func money(_ v: Double) -> String {
        let total = Int((v * 100).rounded())
        let pounds = total / 100
        let pence = total % 100
        if pounds == 0 { return "\(pence) pence" }
        return pence == 0 ? "\(pounds) pounds" : "\(pounds) pounds \(pence)"
    }

    private func oneDP(_ v: Double) -> String { String(format: "%.1f", v) }
}
