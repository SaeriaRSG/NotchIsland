import AppKit
import Combine

/// Minuteur et chronomètre de l'île (l'équivalent de l'activité Horloge de l'iPhone).
final class TimerModel: NSObject, ObservableObject {
    enum Mode: Equatable { case idle, countdown, stopwatch }

    @Published private(set) var mode: Mode = .idle
    @Published private(set) var isRunning = false
    /// Date de fin du dernier minuteur arrivé à zéro (déclenche l'alerte éphémère).
    @Published private(set) var finishedAt: Date?

    private(set) var total: TimeInterval = 0
    private var endDate: Date?
    private var pausedRemaining: TimeInterval = 0
    private var startDate: Date?
    private var accumulated: TimeInterval = 0
    private var ticker: Timer?

    var isActive: Bool { mode != .idle }

    // MARK: Commandes

    func startCountdown(minutes: Double) {
        total = minutes * 60
        endDate = Date().addingTimeInterval(total)
        pausedRemaining = total
        mode = .countdown
        isRunning = true
        startTicker()
    }

    func startStopwatch() {
        accumulated = 0
        startDate = Date()
        mode = .stopwatch
        isRunning = true
        startTicker()
    }

    func togglePause() {
        switch mode {
        case .countdown:
            if isRunning {
                pausedRemaining = max(endDate?.timeIntervalSinceNow ?? 0, 0)
                endDate = nil
            } else {
                endDate = Date().addingTimeInterval(pausedRemaining)
            }
            isRunning.toggle()
        case .stopwatch:
            if isRunning {
                accumulated += Date().timeIntervalSince(startDate ?? Date())
                startDate = nil
            } else {
                startDate = Date()
            }
            isRunning.toggle()
        case .idle:
            break
        }
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        endDate = nil
        startDate = nil
        accumulated = 0
        isRunning = false
        mode = .idle
    }

    // MARK: Lecture

    func remaining(at date: Date) -> TimeInterval {
        if let endDate { return max(endDate.timeIntervalSince(date), 0) }
        return pausedRemaining
    }

    func elapsed(at date: Date) -> TimeInterval {
        accumulated + (startDate.map { date.timeIntervalSince($0) } ?? 0)
    }

    /// 0 → 1 : part écoulée du minuteur (anneau de progression).
    func progress(at date: Date) -> Double {
        guard mode == .countdown, total > 0 else { return 0 }
        return 1 - remaining(at: date) / total
    }

    func display(at date: Date) -> String {
        switch mode {
        case .countdown: return Self.format(remaining(at: date).rounded(.up))
        case .stopwatch: return Self.format(elapsed(at: date))
        case .idle: return "0:00"
        }
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = max(Int(seconds), 0)
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Fin du minuteur

    private func startTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    @objc private func tick() {
        guard mode == .countdown, isRunning, let endDate, endDate <= Date() else { return }
        stop()
        finishedAt = Date()
        NSSound(named: "Glass")?.play()
        if AppSettings.shared.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }
}
