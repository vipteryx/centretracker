import Foundation

struct PoolTimes: Decodable {
    let lastUpdated: Date
    let weekRange: WeekRange
    let days: [Day]
}

extension PoolTimes {
    /// Decodes a scraped `<venue>.json`; dates have fractional seconds ("2026-11-16T09:14:33.210Z").
    init(json: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            return try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string)
        }
        self = try decoder.decode(PoolTimes.self, from: json).fillingMissingDays()
    }

    /// The scraper leaves out days with no sessions and takes `weekRange` from the days it
    /// found, so a closed day looks like missing data. Adds those days, with no sessions, to
    /// make whole Sunday–Saturday weeks (what the source calendar covers).
    func fillingMissingDays() -> PoolTimes {
        let calendar = Calendar(identifier: .gregorian)
        let dates = days.compactMap { dayKeyFormatter.date(from: $0.date) }
        guard dates.count == days.count, let first = dates.min(), let last = dates.max(),
              var date = calendar.date(byAdding: .day, value: 1 - calendar.component(.weekday, from: first), to: first),
              let end = calendar.date(byAdding: .day, value: 7 - calendar.component(.weekday, from: last), to: last)
        else { return self }

        var filled: [Day] = []
        while date <= end {
            let key = dayKeyFormatter.string(from: date)
            let weekday = dayKeyFormatter.weekdaySymbols[calendar.component(.weekday, from: date) - 1]
            filled.append(days.first { $0.date == key } ?? Day(date: key, dayOfWeek: weekday, sessions: []))
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { return self }
            date = next
        }
        return PoolTimes(
            lastUpdated: lastUpdated,
            weekRange: WeekRange(start: filled[0].date, end: filled[filled.count - 1].date),
            days: filled
        )
    }
}

struct WeekRange: Decodable {
    let start: String
    let end: String
}

struct Day: Decodable, Identifiable {
    var id: String { date }
    let date: String
    let dayOfWeek: String
    let sessions: [Session]
}

struct Session: Decodable, Identifiable {
    var id: String { name + time }
    let name: String
    let time: String
    let location: String
}

// MARK: - Session kinds

/// What a session lets you do. Only Lengths and Public swim make a venue open.
enum SessionKind: CaseIterable {
    case lengths
    case publicSwim
    case other

    /// Classifies by name, case-insensitive, first match wins.
    init(name: String) {
        let lower = name.lowercased()
        if lower.contains("length") || lower.contains("one lane") {
            self = .lengths
        } else if lower.contains("public") || lower.contains("free swim") {
            self = .publicSwim
        } else {
            self = .other
        }
    }

    var label: String {
        switch self {
        case .lengths:    return "Lengths"
        case .publicSwim: return "Public swim"
        case .other:      return "Other"
        }
    }

    var isSwimmable: Bool { self != .other }
}

// MARK: - Status type

/// A kind of swimming that is on now, and when its current run of sessions ends.
struct ActiveRun: Equatable {
    let kind: SessionKind
    let endMinutes: Int
    var untilLabel: String { formatSessionMinutes(endMinutes) }
}

enum PoolStatus: Equatable {
    /// Lengths and/or public swim are on now; one run per kind, Lengths first.
    case open([ActiveRun])
    /// Nothing swimmable on now; nextLabel is "6 AM" (later today) or "Mon 6 AM" (future day).
    case closed(nextLabel: String?)
    /// The scraped week no longer covers today.
    case outOfDate
}

// MARK: - Session extensions

extension Session {
    /// Shown in the schedule: excludes sessions with empty time, or "bulkhead", "closed" or "closure" in name.
    var isListed: Bool {
        let lower = name.lowercased()
        return !time.isEmpty && !["bulkhead", "closed", "closure"].contains { lower.contains($0) }
    }

    var kind: SessionKind { SessionKind(name: name) }

    private var timeParts: [String] {
        time.components(separatedBy: " - ").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Parses "6:00 AM - 8:00 AM" → (start, end) minutes since midnight.
    /// Returns nil for empty or malformed time strings.
    var parsedTimeRange: (start: Int, end: Int)? {
        let parts = timeParts
        guard parts.count == 2,
              let start = parseSessionTime(parts[0]),
              let end = parseSessionTime(parts[1])
        else { return nil }
        return (start, end)
    }

    func isActive(at nowMinutes: Int) -> Bool {
        guard let r = parsedTimeRange else { return false }
        return nowMinutes >= r.start && nowMinutes <= r.end
    }

    /// The start-time portion only, rounded for display, e.g. "6:00 AM"
    var startTimeLabel: String { displayTime(timeParts.first ?? time) }

    /// The end-time portion only, rounded for display, e.g. "8:00 AM"
    var endTimeLabel: String { displayTime(timeParts.last ?? time) }

    /// Falls back to the raw text when it can't be parsed.
    private func displayTime(_ raw: String) -> String {
        parseSessionTime(raw).map(formatSessionMinutes) ?? raw
    }
}

// MARK: - Day extensions

extension Day {
    /// "Nov 12", or the raw date string if it can't be parsed.
    var shortDateLabel: String {
        guard let parsed = dayKeyFormatter.date(from: date) else { return date }
        return parsed.formatted(.dateTime.month(.abbreviated).day())
    }

    var listedSessions: [Session] { sessions.filter(\.isListed) }

    private var swimmableRanges: [(kind: SessionKind, start: Int, end: Int)] {
        listedSessions.compactMap { s in
            guard s.kind.isSwimmable, let r = s.parsedTimeRange else { return nil }
            return (s.kind, r.start, r.end)
        }
    }

    /// For each swimmable kind on now, the end of its current run: sessions of that
    /// kind that overlap or follow on within a minute (e.g. 10:59 → 11:00) are merged.
    func activeRuns(at nowMinutes: Int) -> [ActiveRun] {
        SessionKind.allCases.filter(\.isSwimmable).compactMap { kind in
            let ranges = swimmableRanges.filter { $0.kind == kind }.sorted { $0.start < $1.start }
            guard ranges.contains(where: { nowMinutes >= $0.start && nowMinutes <= $0.end }) else { return nil }
            var end = nowMinutes
            var extended = true
            while extended {
                extended = false
                for r in ranges where r.start <= end + 1 && r.end > end {
                    end = r.end
                    extended = true
                }
            }
            return ActiveRun(kind: kind, endMinutes: end)
        }
    }

    /// Earliest start of a swimmable session strictly after nowMinutes.
    func nextSwimmableStart(after nowMinutes: Int) -> Int? {
        swimmableRanges.map(\.start).filter { $0 > nowMinutes }.min()
    }
}

// MARK: - PoolTimes extensions

/// Matches `Day.date`, e.g. "2026-11-12", whatever the device's locale or calendar.
private let dayKeyFormatter: DateFormatter = {
    let fmt = DateFormatter()
    fmt.calendar = Calendar(identifier: .gregorian)
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "yyyy-MM-dd"
    return fmt
}()

/// Minutes since local midnight.
func minutesSinceMidnight(_ date: Date) -> Int {
    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (c.hour ?? 0) * 60 + (c.minute ?? 0)
}

extension PoolTimes {
    private func todayIndex(for date: Date) -> Int? {
        let key = dayKeyFormatter.string(from: date)
        return days.firstIndex { $0.date == key }
    }

    func today(for date: Date = .now) -> Day? {
        todayIndex(for: date).map { days[$0] }
    }

    /// The days after today, or every day when today isn't in the data.
    func otherDays(for date: Date = .now) -> ArraySlice<Day> {
        guard let index = todayIndex(for: date) else { return days[...] }
        return days[(index + 1)...]
    }

    func status(now: Date = .now) -> PoolStatus {
        let nowMinutes = minutesSinceMidnight(now)

        guard let today = self.today(for: now) else {
            // Today isn't in the data. If the whole week is still ahead, point at it;
            // otherwise the data is stale.
            let todayKey = dayKeyFormatter.string(from: now)
            guard !days.isEmpty, days.allSatisfy({ $0.date > todayKey }) else { return .outOfDate }
            return .closed(nextLabel: nextOpening(in: days[...]))
        }

        let runs = today.activeRuns(at: nowMinutes)
        if !runs.isEmpty { return .open(runs) }

        if let next = today.nextSwimmableStart(after: nowMinutes) {
            return .closed(nextLabel: formatSessionMinutes(next))
        }
        return .closed(nextLabel: nextOpening(in: otherDays(for: now)))
    }

    /// "Mon 6 AM" for the first future day with a swimmable session.
    private func nextOpening(in futureDays: ArraySlice<Day>) -> String? {
        for day in futureDays {
            if let start = day.nextSwimmableStart(after: -1) {
                return "\(day.dayOfWeek.prefix(3)) \(formatSessionMinutes(start))"
            }
        }
        return nil
    }
}

// MARK: - Private parsing helpers

/// Rounds up times ending in :X9 (e.g. 8:59 → 9:00, 9:29 → 9:30)
private func roundMinutes(_ m: Int) -> Int {
    m % 10 == 9 ? m + 1 : m
}

private func parseSessionTime(_ s: String) -> Int? {
    let pattern = /(\d{1,2}):(\d{2})\s*(AM|PM)/
    guard let match = s.firstMatch(of: pattern) else { return nil }
    var hours = Int(match.1)!
    let minutes = Int(match.2)!
    let period = String(match.3)
    if period == "PM" && hours != 12 { hours += 12 }
    if period == "AM" && hours == 12 { hours = 0 }
    return hours * 60 + minutes
}

func formatSessionMinutes(_ totalMinutes: Int) -> String {
    let total = roundMinutes(totalMinutes) % (24 * 60)
    let h = total / 60
    let m = total % 60
    let period = h >= 12 ? "PM" : "AM"
    let h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h)
    if m == 0 {
        return "\(h12) \(period)"
    } else {
        return String(format: "%d:%02d %@", h12, m, period)
    }
}
