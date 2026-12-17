import Foundation

/// Decides when Accessibility permission is probably tied to an
/// earlier app version. Pure logic, testable without the system.
enum AccessibilityState {
    /// `true` when the app is not currently trusted, but permission existed or was
    /// requested on this Mac. Prancheta's switch in Settings is usually on, but
    /// tied to the old binary (ad-hoc signatures change with each build).
    nonisolated static func isStale(trusted: Bool, wasGranted: Bool, askedBefore: Bool) -> Bool {
        !trusted && (wasGranted || askedBefore)
    }
}
