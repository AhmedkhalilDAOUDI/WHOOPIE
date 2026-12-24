import Foundation
import WhoopStore

/// A plain comparison of two scored days for the iOS Today screen. It states differences, never causes.
struct DaySummary: Equatable {
    let title: String
    let detail: String

    /// Nil unless both days carry a recovery score.
    init?(today: DailyMetric?, yesterday: DailyMetric?) {
        guard let today, let yesterday, let now = today.recovery, let before = yesterday.recovery else { return nil }
        let points = Int(now.rounded()) - Int(before.rounded())
        title = points > 0 ? String(localized: "Recovery is up from yesterday")
            : points < 0 ? String(localized: "Recovery is down from yesterday")
            : String(localized: "Recovery matches yesterday")

        var lines: [String] = []
        if let slept = today.totalSleepMin, let prior = yesterday.totalSleepMin {
            let minutes = Int(slept.rounded()) - Int(prior.rounded())
            let length = Duration.seconds(abs(minutes) * 60)
                .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
            if minutes > 0 { lines.append(String(localized: "You slept \(length) longer.")) }
            if minutes < 0 { lines.append(String(localized: "You slept \(length) less.")) }
        }
        if let rate = today.restingHr, let prior = yesterday.restingHr, rate != prior {
            lines.append(rate > prior
                ? String(localized: "Resting heart rate is \(rate - prior) bpm higher.")
                : String(localized: "Resting heart rate is \(prior - rate) bpm lower."))
        }
        detail = lines.joined(separator: " ")
    }
}
