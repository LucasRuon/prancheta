import Foundation

func runAccessibilityStateTests() {
    section("Accessibility permission")

    expect(AccessibilityState.isStale(trusted: true, wasGranted: true, askedBefore: true), false,
           "valid permission is not stale")
    expect(AccessibilityState.isStale(trusted: false, wasGranted: true, askedBefore: false), true,
           "previously worked, now invalid: stale (app update)")
    expect(AccessibilityState.isStale(trusted: false, wasGranted: false, askedBefore: true), true,
           "previously requested and still invalid: stale")
    expect(AccessibilityState.isStale(trusted: false, wasGranted: false, askedBefore: false), false,
           "never requested: first request, not stale permission")
}
