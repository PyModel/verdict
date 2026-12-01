import Foundation

public enum UsageRange: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month
    case all

    public var id: Self { self }

    public var bucket: Calendar.Component {
        self == .day ? .hour : .day
    }

    public func domain(now: Date, earliest: Date?, calendar: Calendar) -> ClosedRange<Date> {
        let end = calendar.dateInterval(of: bucket, for: now)?.end ?? now
        let start: Date
        switch self {
        case .day:
            start = calendar.date(byAdding: .hour, value: -24, to: end) ?? now
        case .week:
            start = calendar.date(byAdding: .day, value: -7, to: end) ?? now
        case .month:
            start = calendar.date(byAdding: .day, value: -30, to: end) ?? now
        case .all:
            let week = calendar.date(byAdding: .day, value: -7, to: end) ?? now
            start = min(earliest.map { calendar.startOfDay(for: $0) } ?? week, week)
        }
        return start...end
    }
}
