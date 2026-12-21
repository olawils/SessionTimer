import AppKit
import Combine
import CoreGraphics

enum TimerMode: String {
    case countUp
    case countdown
}

/// A stopwatch that only counts while `runStart` is set.
struct Clock {
    var accumulated: TimeInterval = 0
    var runStart: Date?
    /// What the user asked for (Start/Pause). The clock can still be held
    /// by the system (lock, sleep) while this is true.
    var running = false

    func elapsed(_ now: Date) -> TimeInterval {
        accumulated + (runStart.map { now.timeIntervalSince($0) } ?? 0)
    }

    mutating func fold(_ now: Date) {
        accumulated = elapsed(now)
        runStart = nil
    }
}

@MainActor
final class TimerModel: ObservableObject {
    // What the face shows.
    @Published private(set) var mode: TimerMode
    @Published private(set) var displaySeconds = 0
    @Published private(set) var todaySeconds = 0
    @Published private(set) var colonOn = true
    @Published private(set) var isRunning = false
    @Published private(set) var isHeld = false
    @Published private(set) var countdownDuration: TimeInterval

    @Published var blinkColons: Bool {
        didSet { defaults.set(blinkColons, forKey: Keys.blink); colonOn = true }
    }
    @Published var showInMenuBar: Bool {
        didSet { defaults.set(showInMenuBar, forKey: Keys.menuBar); onMenuBarSettingChange?() }
    }

    /// Called after every tick and state change (menu bar title).
    var onUpdate: (() -> Void)?
    var onMenuBarSettingChange: (() -> Void)?

    private var up = Clock()
    private var down = Clock()
    private var holdReasons = Set<String>()
    private var daily: [String: Double]
    private var dailyMark = Date()
    private var lastTick = Date()
    private var ticksSinceSave = 0
    private var timer: Timer?
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let mode = "mode"
        static let upAccumulated = "up.accumulated"
        static let upRunning = "up.running"
        static let downAccumulated = "down.accumulated"
        static let downRunning = "down.running"
        static let downDuration = "down.duration"
        static let blink = "blinkColons"
        static let menuBar = "showInMenuBar"
        static let daily = "dailyTotals"
    }

    init() {
        defaults.register(defaults: [
            Keys.mode: TimerMode.countUp.rawValue,
            Keys.upRunning: true,
            Keys.downDuration: 2.0 * 3600,
            Keys.blink: false,
            Keys.menuBar: true,
        ])
        mode = TimerMode(rawValue: defaults.string(forKey: Keys.mode) ?? "") ?? .countUp
        countdownDuration = max(60, defaults.double(forKey: Keys.downDuration))
        blinkColons = defaults.bool(forKey: Keys.blink)
        showInMenuBar = defaults.bool(forKey: Keys.menuBar)
        daily = (defaults.dictionary(forKey: Keys.daily) as? [String: Double]) ?? [:]

        up.accumulated = defaults.double(forKey: Keys.upAccumulated)
        up.running = defaults.bool(forKey: Keys.upRunning)
        down.accumulated = min(defaults.double(forKey: Keys.downAccumulated), countdownDuration)
        down.running = defaults.bool(forKey: Keys.downRunning) && down.accumulated < countdownDuration

        if Self.screenIsLocked() { holdReasons.insert("locked") }
        observeSystem()
        let now = Date()
        lastTick = now
        dailyMark = now
        apply(now)
    }

    // MARK: - Public actions

    func toggleRun() {
        let now = Date()
        credit(now)
        switch mode {
        case .countUp:
            up.running.toggle()
        case .countdown:
            if !down.running && down.elapsed(now) >= countdownDuration {
                down = Clock() // finished: start over
            }
            down.running.toggle()
        }
        apply(now)
    }

    func reset() {
        let now = Date()
        credit(now)
        switch mode {
        case .countUp:
            let wasRunning = up.running
            up = Clock()
            up.running = wasRunning
        case .countdown:
            down = Clock()
        }
        apply(now)
    }

    func setMode(_ newMode: TimerMode) {
        guard newMode != mode else { return }
        mode = newMode
        apply(Date())
    }

    func setCountdown(hours: Int, minutes: Int) {
        let seconds = TimeInterval(max(0, hours) * 3600 + max(0, minutes) * 60)
        guard seconds >= 60 else { return }
        countdownDuration = seconds
        down = Clock()
        mode = .countdown
        apply(Date())
    }

    var countdownHours: Int { Int(countdownDuration) / 3600 }
    var countdownMinutes: Int { (Int(countdownDuration) % 3600) / 60 }

    func save() {
        let now = Date()
        credit(now)
        defaults.set(mode.rawValue, forKey: Keys.mode)
        defaults.set(up.elapsed(now), forKey: Keys.upAccumulated)
        defaults.set(up.running, forKey: Keys.upRunning)
        defaults.set(down.elapsed(now), forKey: Keys.downAccumulated)
        defaults.set(down.running, forKey: Keys.downRunning)
        defaults.set(countdownDuration, forKey: Keys.downDuration)
        pruneDaily(now)
        defaults.set(daily, forKey: Keys.daily)
        ticksSinceSave = 0
    }

    var timeString: String { Self.format(displaySeconds) }

    static func format(_ total: Int) -> String {
        let s = max(0, total)
        return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
    }

    // MARK: - Engine

    /// Brings both clocks in line with the user's wishes and the system state,
    /// refreshes the published values and re-aligns the once-a-second tick.
    private func apply(_ now: Date) {
        credit(now)
        let upShouldCount = up.running && holdReasons.isEmpty
        if upShouldCount && up.runStart == nil { up.runStart = now }
        if !upShouldCount && up.runStart != nil { up.fold(now) }

        if down.running && down.runStart == nil { down.runStart = now }
        if !down.running && down.runStart != nil { down.fold(now) }

        refresh(now)
        save()
        schedule(now)
    }

    private func tick() {
        let now = Date()
        // Missed ticks (sleep without a notice): don't count the gap.
        let gap = now.timeIntervalSince(lastTick)
        if gap > 30, let start = up.runStart {
            up.runStart = start.addingTimeInterval(gap - 1)
            dailyMark = dailyMark.addingTimeInterval(gap - 1)
        }
        lastTick = now

        if holdReasons.contains("locked") && !Self.screenIsLocked() {
            holdReasons.remove("locked")
            apply(now)
            return
        }

        credit(now)
        if down.running && down.elapsed(now) >= countdownDuration {
            down.fold(now)
            down.accumulated = countdownDuration
            down.running = false
            playEndSound()
            apply(now)
            return
        }
        if blinkColons && isRunning { colonOn.toggle() } else if !colonOn { colonOn = true }
        refresh(now)
        ticksSinceSave += 1
        if ticksSinceSave >= 10 { save() }
    }

    private func refresh(_ now: Date) {
        let value: Int
        switch mode {
        case .countUp:
            value = Int(up.elapsed(now).rounded(.down))
            isRunning = up.running
            isHeld = up.running && !holdReasons.isEmpty
        case .countdown:
            value = Int(max(0, countdownDuration - down.elapsed(now)).rounded(.up))
            isRunning = down.running
            isHeld = false
        }
        if value != displaySeconds { displaySeconds = value }
        let today = Int(daily[Self.dayKey(now)] ?? 0)
        if today != todaySeconds { todaySeconds = today }
        onUpdate?()
    }

    /// Adds count-up time since the last call to today's total.
    private func credit(_ now: Date) {
        if up.runStart != nil {
            let delta = now.timeIntervalSince(dailyMark)
            if delta > 0 { daily[Self.dayKey(now), default: 0] += delta }
        }
        dailyMark = now
    }

    /// Fires just after each whole second of the shown clock, so digits
    /// change on time without polling faster than once a second.
    private func schedule(_ now: Date) {
        timer?.invalidate()
        let elapsed = mode == .countUp ? up.elapsed(now) : down.elapsed(now)
        let frac = elapsed - elapsed.rounded(.down)
        let first = now.addingTimeInterval((1 - frac) + 0.02)
        let t = Timer(fire: first, interval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func playEndSound() {
        let sound = NSSound(named: NSSound.Name("Glass"))
        sound?.volume = 0.5
        sound?.play()
    }

    private func pruneDaily(_ now: Date) {
        guard daily.count > 120 else { return }
        let keep = Set((0..<90).map { Self.dayKey(now.addingTimeInterval(-Double($0) * 86400)) })
        daily = daily.filter { keep.contains($0.key) }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func dayKey(_ date: Date) -> String { dayFormatter.string(from: date) }

    // MARK: - Lock / sleep / display

    private func hold(_ reason: String, _ on: Bool) {
        let changed = on ? holdReasons.insert(reason).inserted : holdReasons.remove(reason) != nil
        if changed { apply(Date()) }
    }

    private func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        let pairs: [(Notification.Name, String, Bool)] = [
            (NSWorkspace.screensDidSleepNotification, "display", true),
            (NSWorkspace.screensDidWakeNotification, "display", false),
            (NSWorkspace.willSleepNotification, "sleep", true),
            (NSWorkspace.didWakeNotification, "sleep", false),
            (NSWorkspace.sessionDidResignActiveNotification, "session", true),
            (NSWorkspace.sessionDidBecomeActiveNotification, "session", false),
        ]
        for (name, reason, on) in pairs {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.hold(reason, on) }
            }
        }
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.hold("locked", true) }
        }
        dnc.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.hold("locked", false) }
        }
    }

    static func screenIsLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }
}
