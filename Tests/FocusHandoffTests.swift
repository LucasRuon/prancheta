import Foundation

func runFocusHandoffTests() {
    section("Focus handoff before ⌘V")

    let own: pid_t = 100, target: pid_t = 200, other: pid_t = 300
    func decide(_ focused: pid_t?, target: pid_t? = target, frontmost: pid_t? = target,
                clipboardUnchanged: Bool = true, _ elapsed: Duration) -> FocusHandoff.Decision {
        FocusHandoff.decide(focusedPID: focused, ownPID: own, targetPID: target, frontmostPID: frontmost,
                            clipboardUnchanged: clipboardUnchanged, elapsed: elapsed)
    }

    expect(decide(target, .zero), .send, "focus already with the destination: send right away")
    expect(decide(target, frontmost: other, .milliseconds(50)), .cancel,
           "focus reported on the destination, but another app is now frontmost: cancel")
    expect(decide(own, .milliseconds(50)), .wait, "focus still with Prancheta: wait")
    expect(decide(nil, .milliseconds(50)), .wait, "Accessibility did not answer: wait")
    expect(decide(other, .milliseconds(50)), .cancel, "another app took focus: cancel, the item stays copied")
    expect(decide(own, FocusHandoff.timeout), .cancel, "focus still with Prancheta at the time limit: cancel")
    expect(decide(nil, .milliseconds(250)), .send, "Accessibility never answered: send after the time limit")
    expect(decide(nil, frontmost: other, .milliseconds(250)), .cancel,
           "time limit, but another app is frontmost: cancel")
    expect(decide(own, target: own, frontmost: own, .zero), .send,
           "Prancheta itself is the destination (Settings open): send right away")
    expect(decide(nil, target: own, frontmost: own, .milliseconds(250)), .send,
           "Prancheta is the destination and Accessibility never answered: send at the time limit")
    expect(decide(other, target: nil, frontmost: nil, .zero), .send,
           "unknown destination: any app other than Prancheta")
    expect(decide(other, target: nil, frontmost: own, .zero), .cancel,
           "unknown destination, focus on an app that is no longer frontmost: cancel")
    expect(decide(nil, target: nil, frontmost: own, .milliseconds(250)), .cancel,
           "unknown destination, Prancheta frontmost at the time limit: cancel")
    expect(decide(nil, target: nil, frontmost: other, .milliseconds(250)), .send,
           "unknown destination, another app frontmost at the time limit: send")
    expect(decide(target, clipboardUnchanged: false, .zero), .cancel,
           "something else was copied during the wait: cancel")
    expect(decide(nil, clipboardUnchanged: false, .milliseconds(250)), .cancel,
           "clipboard changed and Accessibility never answered: cancel")
}
