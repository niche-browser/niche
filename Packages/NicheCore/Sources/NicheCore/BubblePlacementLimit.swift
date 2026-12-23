import Foundation

/// Chromium can put one of its bubbles back each time Niche moves it, at once: 3,258 moves in 12 s
/// in one log (Dec 2026), the main thread busy with nothing else. After a few moves in a row Niche
/// leaves the bubble where Chromium wants it, until it has been still for a while.
public struct BubblePlacementLimit: Sendable {
    /// Moves of one window in a row before it is left alone: a bubble that is resized as it opens
    /// takes two or three.
    public static let most = 6
    /// How long without a move ends the row.
    public static let quiet: TimeInterval = 1

    private var rows: [Int: (count: Int, last: TimeInterval)] = [:]

    public init() {}

    public enum Answer: Equatable, Sendable {
        case move
        /// The first refusal of a row: worth a line in the log.
        case giveUp
        case leave
    }

    /// Whether to move `window` at `now` (any clock that only goes forward). A refusal counts as a
    /// move does: a bubble Chromium keeps moving on its own is not still.
    public mutating func next(window: Int, now: TimeInterval) -> Answer {
        rows = rows.filter { now - $0.value.last < Self.quiet }
        let count = (rows[window]?.count ?? 0) + 1
        rows[window] = (count, now)
        return count <= Self.most ? .move : count == Self.most + 1 ? .giveUp : .leave
    }
}
