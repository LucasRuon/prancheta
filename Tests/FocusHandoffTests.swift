import Foundation

func runFocusHandoffTests() {
    section("Focus handoff before ⌘V")

    let own: pid_t = 100
    expect(FocusHandoff.canSend(focusedPID: 200, ownPID: own, elapsed: .zero), true,
           "focus already with the other app: send right away")
    expect(FocusHandoff.canSend(focusedPID: own, ownPID: own, elapsed: .milliseconds(50)), false,
           "focus still with Prancheta: wait")
    expect(FocusHandoff.canSend(focusedPID: nil, ownPID: own, elapsed: .milliseconds(50)), false,
           "Accessibility did not answer: wait")
    expect(FocusHandoff.canSend(focusedPID: own, ownPID: own, elapsed: FocusHandoff.timeout), true,
           "focus never left: send at the time limit")
    expect(FocusHandoff.canSend(focusedPID: nil, ownPID: own, elapsed: .milliseconds(250)), true,
           "Accessibility never answered: send after the time limit")
}
