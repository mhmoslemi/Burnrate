// Compiled into both the app and the widget: at the pace so far, will a limit run out before it resets?
import Foundation

enum Pace: Equatable {
    case onTrack(projectedPercent: Double)  // won't hit the limit before reset; ~projected % used at reset
    case hitsLimit(at: Date)                // at the current rate, reaches 100 % before the reset
    case limitReached                       // already at/over 100 %
}

/// Straight-line projection from the window's start. nil when the window or reset is unknown, the reset already
/// passed, or too little of the window has gone by to judge (under 5 % of it, and never under 15 minutes).
func pace(of limit: Limit, now: Date) -> Pace? {
    if limit.usedPercent >= 100 { return .limitReached }
    guard let window = limit.window, let resetsAt = limit.resetsAt else { return nil }
    let remaining = resetsAt.timeIntervalSince(now)
    let elapsed = window - remaining
    guard remaining > 0, elapsed >= max(0.05 * window, 15 * 60) else { return nil }
    let used = max(0, limit.usedPercent)
    let rate = used / elapsed
    let projected = used + rate * remaining
    return projected <= 100 ? .onTrack(projectedPercent: projected)
        : .hitsLimit(at: now.addingTimeInterval((100 - used) / rate))
}

/// "On pace · ~79% by reset" / "Limit in ~1d 3h at this pace" / "Limit reached"
func paceText(_ pace: Pace, now: Date) -> String {
    switch pace {
    case .onTrack(let projected): return "On pace · ~\(Int(projected.rounded()))% by reset"
    case .hitsLimit(let date): return "Limit in ~\(durationText(date.timeIntervalSince(now))) at this pace"
    case .limitReached: return "Limit reached"
    }
}

/// "2h 33m" / "6d 3h" / "12m", rounded down to the minute.
func durationText(_ seconds: TimeInterval) -> String {
    let mins = max(0, Int(seconds / 60))
    let (d, h, m) = (mins / 1440, mins % 1440 / 60, mins % 60)
    return d > 0 ? "\(d)d \(h)h" : h > 0 ? "\(h)h \(m)m" : "\(m)m"
}
