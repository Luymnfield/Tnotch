import AppKit
import EventKit
import Foundation

public struct CalendarEventItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let calendarName: String
    public let location: String?
    public let colorHex: String

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarName: String = "Calendar",
        location: String? = nil,
        colorHex: String = "#8CA8C8"
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarName = calendarName
        self.location = location
        self.colorHex = colorHex
    }

    public func isOngoing(at now: Date) -> Bool {
        startDate <= now && endDate >= now
    }

    public func timeRangeLabel() -> String {
        if isAllDay { return "All Day" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return "\(f.string(from: startDate))–\(f.string(from: endDate))"
    }
}

public struct CalendarMonthDay: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: Date
    public let dayNumber: Int
    public let isInCurrentMonth: Bool
    public let isToday: Bool
    public let hasEvents: Bool

    public init(
        date: Date,
        dayNumber: Int,
        isInCurrentMonth: Bool,
        isToday: Bool,
        hasEvents: Bool
    ) {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        self.id = f.string(from: date)
        self.date = date
        self.dayNumber = dayNumber
        self.isInCurrentMonth = isInCurrentMonth
        self.isToday = isToday
        self.hasEvents = hasEvents
    }
}

public enum CalendarGridBuilder {
    public static func buildMonthGrid(
        for referenceMonth: Date,
        today: Date = Date(),
        eventDates: Set<DateComponents> = [],
        calendar: Calendar = .current
    ) -> [CalendarMonthDay] {
        var cal = calendar
        cal.firstWeekday = 2 // Monday-first clean European/developer layout

        guard let monthInterval = cal.dateInterval(of: .month, for: referenceMonth),
              let firstDay = cal.date(from: cal.dateComponents([.year, .month], from: monthInterval.start)) else {
            return []
        }

        let weekday = cal.component(.weekday, from: firstDay)
        let leadingOffset = (weekday - cal.firstWeekday + 7) % 7
        guard let gridStart = cal.date(byAdding: .day, value: -leadingOffset, to: firstDay) else {
            return []
        }

        let todayComps = cal.dateComponents([.year, .month, .day], from: today)
        let refMonth = cal.component(.month, from: firstDay)

        var days: [CalendarMonthDay] = []
        // 35 or 42 cells (5 or 6 weeks)
        let daysInMonth = cal.range(of: .day, in: .month, for: firstDay)?.count ?? 30
        let totalCells = (leadingOffset + daysInMonth > 35) ? 42 : 35

        let normalizedEvents = Set(eventDates.compactMap { dc -> DateComponents? in
            guard let y = dc.year, let m = dc.month, let d = dc.day else { return nil }
            return DateComponents(year: y, month: m, day: d)
        })

        for offset in 0..<totalCells {
            guard let dayDate = cal.date(byAdding: .day, value: offset, to: gridStart) else { continue }
            let comps = cal.dateComponents([.year, .month, .day], from: dayDate)
            let isCurrent = comps.month == refMonth
            let isToday = (comps.year == todayComps.year && comps.month == todayComps.month && comps.day == todayComps.day)
            let key = DateComponents(year: comps.year, month: comps.month, day: comps.day)
            let hasEvent = normalizedEvents.contains(key)
            days.append(
                CalendarMonthDay(
                    date: dayDate,
                    dayNumber: comps.day ?? 1,
                    isInCurrentMonth: isCurrent,
                    isToday: isToday,
                    hasEvents: hasEvent
                )
            )
        }
        return days
    }
}

public enum CalendarAuthorizationState: String, Sendable {
    case notDetermined
    case authorized
    case denied
}

@MainActor
public final class CalendarService: ObservableObject {
    @Published public private(set) var authorizationState: CalendarAuthorizationState = .notDetermined
    @Published public private(set) var events: [CalendarEventItem] = []
    @Published public var displayedMonth: Date = Date()
    @Published public var selectedDate: Date = Date()

    private let store = EKEventStore()
    private var timer: Timer?
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
        if !isDemo {
            updateAuthorizationState()
        }
    }

    public static func demo(now: Date = Date()) -> CalendarService {
        let svc = CalendarService(isDemo: true)
        svc.authorizationState = .authorized
        svc.displayedMonth = now
        svc.selectedDate = now

        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: todayStart) ?? now
        let inTwoDays = cal.date(byAdding: .day, value: 2, to: todayStart) ?? now

        func at(_ base: Date, hour: Int, min: Int, durationMin: Int) -> (Date, Date) {
            let start = cal.date(bySettingHour: hour, minute: min, second: 0, of: base) ?? base
            let end = start.addingTimeInterval(TimeInterval(durationMin * 60))
            return (start, end)
        }

        let e1 = at(todayStart, hour: 10, min: 30, durationMin: 45)
        let e2 = at(todayStart, hour: 14, min: 0, durationMin: 60)
        let e3 = at(todayStart, hour: 17, min: 30, durationMin: 30)
        let e4 = at(tomorrow, hour: 11, min: 0, durationMin: 45)
        let e5 = at(inTwoDays, hour: 16, min: 0, durationMin: 60)

        svc.events = [
            CalendarEventItem(id: "d1", title: "Design Review", startDate: e1.0, endDate: e1.1, calendarName: "Work", location: "Studio", colorHex: "#8FAEC9"),
            CalendarEventItem(id: "d2", title: "Tnotch Architecture Sync", startDate: e2.0, endDate: e2.1, calendarName: "Engineering", location: "Zoom", colorHex: "#85C7AE"),
            CalendarEventItem(id: "d3", title: "Release Candidate Check", startDate: e3.0, endDate: e3.1, calendarName: "Personal", colorHex: "#ACA6D6"),
            CalendarEventItem(id: "d4", title: "Weekly Planning", startDate: e4.0, endDate: e4.1, calendarName: "Work", colorHex: "#8FAEC9"),
            CalendarEventItem(id: "d5", title: "Product Demo", startDate: e5.0, endDate: e5.1, calendarName: "Engineering", colorHex: "#D6AE70")
        ]
        return svc
    }

    public func start(interval: TimeInterval = 60.0) {
        guard !isDemo else { return }
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: max(15, interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func requestAccess() {
        guard !isDemo else { return }
        Task {
            do {
                let granted = try await store.requestFullAccessToEvents()
                await MainActor.run {
                    self.authorizationState = granted ? .authorized : .denied
                    if granted {
                        self.fetchEvents()
                    }
                }
            } catch {
                await MainActor.run {
                    self.updateAuthorizationState()
                }
            }
        }
    }

    public func refresh() {
        guard !isDemo else { return }
        updateAuthorizationState()
        if authorizationState == .authorized {
            fetchEvents()
        }
    }

    public func shiftMonth(_ delta: Int) {
        if let next = Calendar.current.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = next
            if authorizationState == .authorized && !isDemo {
                fetchEvents()
            }
        }
    }

    public func events(on day: Date) -> [CalendarEventItem] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        return events.filter { event in
            event.startDate < dayEnd && event.endDate > dayStart
        }
        .sorted { $0.startDate < $1.startDate }
    }

    public var nextUpcomingEvent: CalendarEventItem? {
        let now = Date()
        return events
            .filter { $0.endDate >= now }
            .sorted { $0.startDate < $1.startDate }
            .first
    }

    public var monthGridDays: [CalendarMonthDay] {
        let cal = Calendar.current
        var dateSet = Set<DateComponents>()
        for ev in events {
            let comps = cal.dateComponents([.year, .month, .day], from: ev.startDate)
            dateSet.insert(comps)
        }
        return CalendarGridBuilder.buildMonthGrid(
            for: displayedMonth,
            today: Date(),
            eventDates: dateSet,
            calendar: cal
        )
    }

    private func updateAuthorizationState() {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .authorized:
            authorizationState = .authorized
        case .notDetermined:
            authorizationState = .notDetermined
        case .denied, .restricted, .writeOnly:
            authorizationState = .denied
        @unknown default:
            authorizationState = .denied
        }
    }

    private func fetchEvents() {
        let cal = Calendar.current
        let base = displayedMonth
        let start = cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: base)) ?? base
        let end = cal.date(byAdding: .day, value: 45, to: start) ?? base.addingTimeInterval(45 * 86400)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ekEvents = store.events(matching: predicate)

        events = ekEvents.map { ev in
            CalendarEventItem(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title ?? "Untitled Event",
                startDate: ev.startDate,
                endDate: ev.endDate,
                isAllDay: ev.isAllDay,
                calendarName: ev.calendar.title,
                location: ev.location,
                colorHex: Self.hexString(from: ev.calendar.cgColor)
            )
        }
        .sorted { $0.startDate < $1.startDate }
    }

    private static func hexString(from cgColor: CGColor?) -> String {
        guard let cgColor,
              let converted = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) else {
            return "#8FAEC9"
        }
        let r = Int((converted.redComponent * 255).rounded())
        let g = Int((converted.greenComponent * 255).rounded())
        let b = Int((converted.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
