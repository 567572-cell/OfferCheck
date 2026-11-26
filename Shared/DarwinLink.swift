import Foundation

/// Sends small messages from the screen-reader extension to the app using only
/// Darwin notifications (no App Group needed – works with free Apple IDs).
///
/// A message is a list of whole numbers. It's turned into symbols (digits 0–9,
/// 10 = separator, plus a checksum) and each symbol is posted as its own
/// notification name "oc.<bank>.<position>.<symbol>", then "oc.<bank>.end.<length>".
/// Two alternating banks stop back-to-back messages from colliding.
enum DarwinLink {
    static let maxPositions = 34
    static let symbolCount = 11
    static let heartbeat = "oc.heartbeat"
    static let stopped = "oc.stopped"

    static func name(bank: Int, pos: Int, sym: Int) -> String { "oc.\(bank).\(pos).\(sym)" }
    static func endName(bank: Int, len: Int) -> String { "oc.\(bank).end.\(len)" }

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }

    // MARK: Sending (extension side)
    private static var bank = 0
    private static let sendLock = NSLock()

    static func send(_ fields: [Int]) {
        var syms: [Int] = []
        for (i, f) in fields.enumerated() {
            if i > 0 { syms.append(10) }
            syms += String(max(0, f)).compactMap { Int(String($0)) }
        }
        syms.append(syms.reduce(0, +) % symbolCount)
        guard syms.count <= maxPositions else { return }

        sendLock.lock(); defer { sendLock.unlock() }
        let b = bank
        bank ^= 1
        for (p, s) in syms.enumerated() { post(name(bank: b, pos: p, sym: s)) }
        post(endName(bank: b, len: syms.count))
    }

    static func decode(_ syms: [Int]) -> [Int]? {
        guard let checksum = syms.last else { return nil }
        let body = Array(syms.dropLast())
        guard body.reduce(0, +) % symbolCount == checksum else { return nil }
        var out: [Int] = []
        var current = ""
        for s in body {
            if s == 10 { guard let v = Int(current) else { return nil }; out.append(v); current = "" }
            else { current += String(s) }
        }
        guard let last = Int(current) else { return nil }
        out.append(last)
        return out
    }
}

/// App side: listens for every symbol name and rebuilds messages.
final class DarwinReceiver {
    var onMessage: (([Int]) -> Void)?
    var onHeartbeat: (() -> Void)?
    var onStopped: (() -> Void)?

    private var buffers: [[Int?]] = [Array(repeating: nil, count: DarwinLink.maxPositions),
                                     Array(repeating: nil, count: DarwinLink.maxPositions)]

    init() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        let callback: CFNotificationCallback = { _, observer, name, _, _ in
            guard let observer, let raw = name?.rawValue as String? else { return }
            let me = Unmanaged<DarwinReceiver>.fromOpaque(observer).takeUnretainedValue()
            DispatchQueue.main.async { me.handle(raw) }
        }
        var names = [DarwinLink.heartbeat, DarwinLink.stopped]
        for b in 0...1 {
            for p in 0..<DarwinLink.maxPositions {
                for s in 0..<DarwinLink.symbolCount { names.append(DarwinLink.name(bank: b, pos: p, sym: s)) }
            }
            for len in 1...DarwinLink.maxPositions { names.append(DarwinLink.endName(bank: b, len: len)) }
        }
        for n in names {
            CFNotificationCenterAddObserver(center, observer, callback, n as CFString, nil, .deliverImmediately)
        }
    }

    private func handle(_ name: String) {
        if name == DarwinLink.heartbeat { onHeartbeat?(); return }
        if name == DarwinLink.stopped { onStopped?(); return }
        let parts = name.split(separator: ".").map(String.init)   // oc, bank, pos|end, sym|len
        guard parts.count == 4, let b = Int(parts[1]), (0...1).contains(b) else { return }
        if parts[2] == "end" {
            guard let len = Int(parts[3]), len <= DarwinLink.maxPositions else { return }
            let syms = buffers[b].prefix(len)
            buffers[b] = Array(repeating: nil, count: DarwinLink.maxPositions)
            guard syms.allSatisfy({ $0 != nil }), let msg = DarwinLink.decode(syms.compactMap { $0 }) else { return }
            onHeartbeat?()
            onMessage?(msg)
        } else if let p = Int(parts[2]), let s = Int(parts[3]), p < DarwinLink.maxPositions {
            buffers[b][p] = s
        }
    }
}
