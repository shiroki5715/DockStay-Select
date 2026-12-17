import Foundation

@main
private enum RecoveryTests {
    static func main() throws {
        var runner = TestRunner()

        do {
            var state = RecoveryState()
            let oldToken = state.invalidateRefresh()
            try runner.expect(state.canRefresh(token: oldToken), "a newly scheduled refresh may run")
            let token = state.invalidateRefresh()
            try runner.expect(!state.canRefresh(token: oldToken), "a new refresh invalidates earlier work and retries")
            try runner.expect(state.canRefresh(token: token), "the newest refresh may run")

            state.suspend()
            try runner.expect(!state.canRefresh(token: token), "suspended sessions must not refresh")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 0) == .ignore, "suspended sessions must not reenable a tap")
            state.resume()
            try runner.expect(state.canRefresh(token: token), "an active session may refresh again")

            state.suspend()
            state.recheck()
            try runner.expect(!state.canRefresh(token: token), "manual recheck must not override session suspension")
        }

        do {
            let state = RecoveryState()
            let delays = (0...4).map { state.retryDelay(after: $0) }
            try runner.expect(delays == [1, 2, 4, nil, nil], "stop after seven seconds of bounded backoff")
            try runner.expect(state.retryDelay(after: -1) == nil, "invalid attempts cannot schedule work")
        }

        do {
            var state = RecoveryState()
            try runner.expect(state.tapDisabled(byUserInput: false, now: 0) == .reenable, "the first timeout may recover")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 20) == .reenable, "the second timeout may recover")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 59) == .stop, "three timeouts inside 60 seconds must stop the tap")
            try runner.expect(state.failedTap, "repeated timeouts latch the failure")
            state.invalidateRefresh()
            state.suspend()
            state.resume()
            try runner.expect(state.failedTap, "refresh and wake notifications must not clear a tap failure")
            state.recheck()
            try runner.expect(!state.failedTap, "manual recheck clears a tap failure")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 59.1) == .reenable, "manual recheck must clear old timeout history")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 59.2) == .reenable, "a reset allows a second recovery")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 59.3) == .stop, "the failure limit still applies after reset")
        }

        do {
            var state = RecoveryState()
            _ = state.tapDisabled(byUserInput: false, now: 0)
            _ = state.tapDisabled(byUserInput: false, now: 20)
            try runner.expect(state.tapDisabled(byUserInput: false, now: 60) == .reenable, "a timeout exactly 60 seconds old must expire")
            try runner.expect(!state.failedTap, "expired timeouts must not cause a failure")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 79) == .stop, "three unexpired timeouts still stop recovery")
        }

        do {
            var state = RecoveryState()
            state.suspend()
            _ = state.tapDisabled(byUserInput: false, now: 0)
            state.resume()
            try runner.expect(state.tapDisabled(byUserInput: false, now: 1) == .reenable, "ignored callbacks must not count toward the timeout limit")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 2) == .reenable, "only active callbacks count toward the timeout limit")
        }

        do {
            var state = RecoveryState()
            try runner.expect(state.tapDisabled(byUserInput: true, now: 0) == .stop, "user-input disabling must stop immediately, without retries")
            try runner.expect(state.failedTap, "user-input disabling latches a tap failure")
            state.recheck()
            try runner.expect(!state.failedTap, "manual recheck may release user-input failure")
        }

        do {
            var state = RecoveryState()
            let beforeConflict = state.invalidateRefresh()
            state.setConflicted(true)
            try runner.expect(!state.canRefresh(token: beforeConflict), "legacy app start invalidates retries")
            try runner.expect(!state.canObserveInput, "legacy app conflict disables input")
            try runner.expect(state.tapDisabled(byUserInput: false, now: 2) == .ignore, "queued tap recovery cannot override conflict")
            state.setConflicted(false)
            try runner.expect(state.canObserveInput, "legacy app exit allows input observation again")
            state.terminate()
            state.recheck()
            state.resume()
            let ending = state.invalidateRefresh()
            try runner.expect(!state.canRefresh(token: ending) && !state.canObserveInput, "termination cannot be undone by delayed callbacks")
        }

        do {
            let changes = DisplayChangeState()
            let initial = changes.snapshot()!
            try runner.expect(changes.isCurrent(initial), "initial layout revision is usable")
            _ = changes.recordChange(begin: true)
            try runner.expect(changes.snapshot() == nil && !changes.isCurrent(initial), "configuration start immediately invalidates cached geometry")
            let complete = changes.recordChange(begin: false)
            try runner.expect(changes.isCurrent(complete) && !changes.isCurrent(initial), "completion requires a new layout validation")
            _ = changes.recordChange(begin: true)
            try runner.expect(!changes.isCurrent(complete), "a new begin invalidates queued completion work")
            let newest = changes.recordChange(begin: false)
            try runner.expect(changes.isCurrent(newest) && !changes.isCurrent(complete), "only the latest completed configuration is usable")
            try runner.expect(changes.isLatest(newest) && !changes.isLatest(complete), "stale queued callbacks cannot stop a newer validated tap")
        }

        print("RecoveryTests: \(runner.count) assertions passed")
    }
}
