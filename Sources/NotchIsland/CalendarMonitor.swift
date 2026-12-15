import AppKit
import EventKit

struct MeetingInfo: Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let joinURL: URL?
    let color: NSColor?
}

struct ReminderInfo: Equatable {
    let id: String
    let title: String
    let due: Date?
    let color: NSColor?
    var isOverdue: Bool { due.map { $0 < Date() } ?? false }
}

/// Prochaine réunion du Calendrier, avec le lien Teams / Zoom / Meet s'il y en a un.
final class CalendarMonitor: NSObject, ObservableObject {
    @Published private(set) var nextMeeting: MeetingInfo?
    @Published private(set) var authorized = false
    /// Rappels non terminés dont l'échéance est aujourd'hui ou dépassée, du plus urgent au moins urgent.
    @Published private(set) var dueReminders: [ReminderInfo] = []
    @Published private(set) var remindersAuthorized = false
    private var remindersRequested = false

    private let store = EKEventStore()
    private var timer: Timer?
    private var requested = false

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: .EKEventStoreChanged, object: store)
        let t = Timer(timeInterval: 30, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        requestAccessIfNeeded()
        requestRemindersIfNeeded()
    }

    // MARK: Rappels

    /// Demande l'accès aux Rappels (une fois), seulement si le réglage est activé.
    func requestRemindersIfNeeded() {
        guard AppSettings.shared.showReminders, !remindersRequested else { refreshReminders(); return }
        remindersRequested = true
        let completion: EKEventStoreRequestAccessCompletionHandler = { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.remindersAuthorized = granted
                self?.refreshReminders()
            }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToReminders(completion: completion)
        } else {
            store.requestAccess(to: .reminder, completion: completion)
        }
    }

    func refreshReminders() {
        guard remindersAuthorized, AppSettings.shared.showReminders else {
            if !dueReminders.isEmpty { dueReminders = [] }
            return
        }
        let endOfDay = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: endOfDay, calendars: nil)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            let list = (reminders ?? [])
                .map { reminder in
                    ReminderInfo(id: reminder.calendarItemIdentifier,
                                 title: reminder.title ?? L("Rappel", "Reminder"),
                                 due: reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) },
                                 color: reminder.calendar?.color)
                }
                .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
            DispatchQueue.main.async {
                if self?.dueReminders != list { self?.dueReminders = list }
            }
        }
    }

    /// Coche un rappel depuis l'île.
    func complete(_ reminder: ReminderInfo) {
        guard let item = store.calendarItem(withIdentifier: reminder.id) as? EKReminder else { return }
        item.isCompleted = true
        try? store.save(item, commit: true)
        dueReminders.removeAll { $0.id == reminder.id }
    }

    /// Demande l'accès au Calendrier (une fois), seulement si le réglage est activé.
    func requestAccessIfNeeded() {
        guard AppSettings.shared.showCalendar, !requested else { refresh(); return }
        requested = true
        let completion: EKEventStoreRequestAccessCompletionHandler = { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.authorized = granted
                self?.refresh()
            }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: completion)
        } else {
            store.requestAccess(to: .event, completion: completion)
        }
    }

    @objc func refresh() {
        refreshReminders()
        guard authorized, AppSettings.shared.showCalendar else {
            if nextMeeting != nil { nextMeeting = nil }
            return
        }
        let now = Date()
        guard let horizon = Calendar.current.date(byAdding: .hour, value: 14, to: now) else { return }
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: horizon, calendars: nil)
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled && !Self.declined($0) }
            .sorted { $0.startDate < $1.startDate }
        // Réunion à venir, ou commencée depuis moins de 5 minutes.
        guard let event = events.first(where: { $0.startDate > now.addingTimeInterval(-300) }) else {
            if nextMeeting != nil { nextMeeting = nil }
            return
        }
        let meeting = MeetingInfo(id: event.eventIdentifier ?? UUID().uuidString,
                                  title: event.title ?? L("Réunion", "Meeting"),
                                  start: event.startDate, end: event.endDate,
                                  joinURL: Self.joinURL(for: event),
                                  color: event.calendar?.color)
        nextMeeting = meeting   // republié à chaque passage : le compte à rebours se met à jour
    }

    private static func declined(_ event: EKEvent) -> Bool {
        event.attendees?.first(where: { $0.isCurrentUser })?.participantStatus == .declined
    }

    private static let meetingHosts = ["teams.microsoft.com", "teams.live.com", "zoom.us", "meet.google.com",
                                       "webex.com", "whereby.com", "gotomeeting.com", "facetime.apple.com",
                                       "discord.gg", "slack.com"]

    /// Cherche un lien de visio dans l'URL, le lieu et les notes de l'événement.
    private static func joinURL(for event: EKEvent) -> URL? {
        var texts: [String] = []
        if let url = event.url { texts.append(url.absoluteString) }
        if let location = event.location { texts.append(location) }
        if let notes = event.notes { texts.append(notes) }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts {
            let range = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, range: range) {
                guard let url = match.url, let host = url.host?.lowercased() else { continue }
                if meetingHosts.contains(where: { host.contains($0) }) { return url }
            }
        }
        return nil
    }
}
