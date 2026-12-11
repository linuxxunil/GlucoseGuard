import Foundation

/// One menstrual period: the first day and, once known, the last day (both inclusive, calendar days).
public struct PeriodRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var start: Date
    public var end: Date?

    public init(id: UUID = UUID(), start: Date, end: Date? = nil) {
        self.id = id
        self.start = start
        self.end = end
    }
}

public enum PeriodRecordError: LocalizedError, Equatable {
    case endBeforeStart
    /// The record overlaps an existing one starting on this day.
    case overlaps(Date)

    public var message: String {
        switch self {
        case .endBeforeStart: return "結束日不能早於開始日。"
        case .overlaps: return "這段日期和已有的月經紀錄重疊。"
        }
    }

    public var errorDescription: String? { message }
}

public enum PeriodLog {
    /// Checks a new or edited record against the others (a record with the same id is ignored).
    /// A record without an end date covers only its start day here, so an open record never blocks
    /// a later one; the estimated length is applied later, when bleeding days are expanded.
    public static func validate(_ record: PeriodRecord, among others: [PeriodRecord],
                                calendar: Calendar = .current) throws {
        let start = calendar.startOfDay(for: record.start)
        let end = calendar.startOfDay(for: record.end ?? record.start)
        guard end >= start else { throw PeriodRecordError.endBeforeStart }
        for other in others where other.id != record.id {
            let oStart = calendar.startOfDay(for: other.start)
            let oEnd = calendar.startOfDay(for: other.end ?? other.start)
            if start <= oEnd && oStart <= end { throw PeriodRecordError.overlaps(oStart) }
        }
    }

    /// Records sorted by start day, with dates normalised to the start of the day.
    public static func normalized(_ records: [PeriodRecord], calendar: Calendar = .current) -> [PeriodRecord] {
        records.map {
            PeriodRecord(id: $0.id, start: calendar.startOfDay(for: $0.start),
                         end: $0.end.map { calendar.startOfDay(for: $0) })
        }.sorted { $0.start < $1.start }
    }
}
