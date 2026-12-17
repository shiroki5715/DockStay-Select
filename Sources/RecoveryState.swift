import Foundation

/// Recovery decisions shared by the app and tests; no UI, timers or input APIs.
struct RecoveryState {
    enum TapRecovery {
        case ignore, reenable, stop
    }

    private(set) var suspended = false
    private(set) var conflicted = false
    private(set) var terminating = false
    var canObserveInput: Bool { !suspended && !conflicted && !terminating && !failedTap }

    mutating func setConflicted(_ value: Bool) {
        guard conflicted != value else { return }
        conflicted = value
        invalidateRefresh()
    }

    mutating func terminate() {
        terminating = true
        invalidateRefresh()
    }
    private(set) var failedTap = false
    private var generation = 0
    private var timeouts: [TimeInterval] = []

    @discardableResult
    mutating func invalidateRefresh() -> Int {
        generation += 1
        return generation
    }

    func canRefresh(token: Int) -> Bool {
        token == generation && !suspended && !terminating
    }

    func retryDelay(after attempt: Int) -> TimeInterval? {
        guard (0..<3).contains(attempt) else { return nil }
        return TimeInterval(1 << attempt)
    }

    mutating func suspend() { suspended = true }
    mutating func resume() { suspended = false }

    mutating func recheck() {
        failedTap = false
        timeouts.removeAll()
    }

    mutating func tapDisabled(byUserInput: Bool, now: TimeInterval) -> TapRecovery {
        guard canObserveInput else { return .ignore }
        timeouts = timeouts.filter { now - $0 < 60 }
        timeouts.append(now)
        if byUserInput || timeouts.count >= 3 {
            failedTap = true
            return .stop
        }
        return .reenable
    }
}

/// A configuration callback may invalidate geometry before queued UI work runs.
/// Only a snapshot verified after the latest completed change may suppress input.
final class DisplayChangeState {
    private let lock = NSLock()
    private var revision = 0
    private var changing = false

    func recordChange(begin: Bool) -> Int {
        lock.lock(); defer { lock.unlock() }
        revision += 1
        changing = begin
        return revision
    }

    func snapshot() -> Int? {
        lock.lock(); defer { lock.unlock() }
        return changing ? nil : revision
    }

    func isLatest(_ value: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return revision == value
    }

    func isCurrent(_ value: Int) -> Bool { snapshot() == value }
}
