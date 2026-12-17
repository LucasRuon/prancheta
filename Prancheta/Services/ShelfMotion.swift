import Foundation

/// How the history shelf moves when it opens or closes.
struct ShelfMotion: Equatable {
    enum Direction: Equatable { case opening, closing }
    enum Timing: Equatable { case easeOut, easeIn }
    /// Distance below the rest position, in points (0 = at rest, positive = lower).
    var fromOffset: Double
    var toOffset: Double
    var fromOpacity: Double
    var toOpacity: Double
    /// Seconds.
    var duration: Double
    var timing: Timing

    static func plan(_ direction: Direction, height: Double, reduceMotion: Bool,
                     from current: (offset: Double, opacity: Double)? = nil) -> ShelfMotion {
        let distance = reduceMotion ? 0 : 0.3 * height
        let opening = direction == .opening
        return ShelfMotion(
            fromOffset: reduceMotion ? 0 : (current?.offset ?? (opening ? distance : 0)),
            toOffset: opening ? 0 : distance,
            fromOpacity: current?.opacity ?? (opening ? 0 : 1),
            toOpacity: opening ? 1 : 0,
            duration: opening ? 0.16 : 0.12,
            timing: opening ? .easeOut : .easeIn
        )
    }
}
