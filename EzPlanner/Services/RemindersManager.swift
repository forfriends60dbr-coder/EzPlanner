//
//  RemindersManager.swift
//  EzPlanner
//
//  Thin wrapper over EventKit for Apple Reminders integration.
//

import EventKit
import Foundation
import Observation

@MainActor
@Observable
final class RemindersManager {
    static let shared = RemindersManager()

    enum RemindersError: LocalizedError {
        case accessDenied
        case noDefaultList

        var errorDescription: String? {
            switch self {
            case .accessDenied:
                "EzPlanner doesn't have access to Reminders. Enable it in System Settings › Privacy & Security › Reminders."
            case .noDefaultList:
                "No default Reminders list is available."
            }
        }
    }

    private let store = EKEventStore()

    private func ensureAccess() async throws {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return
        case .notDetermined:
            let granted = try await store.requestFullAccessToReminders()
            if !granted { throw RemindersError.accessDenied }
        default:
            throw RemindersError.accessDenied
        }
    }

    private func reminder(for identifier: String?) -> EKReminder? {
        guard let identifier else { return nil }
        return store.calendarItem(withIdentifier: identifier) as? EKReminder
    }

    /// Creates or updates a reminder and returns its identifier.
    func upsert(
        identifier: String?,
        title: String,
        notes: String,
        start: Date? = nil,
        due: Date?,
        includeTime: Bool = true,
        completed: Bool
    ) async throws -> String {
        try await ensureAccess()

        let item: EKReminder
        if let existing = reminder(for: identifier) {
            item = existing
        } else {
            item = EKReminder(eventStore: store)
            guard let calendar = store.defaultCalendarForNewReminders() else {
                throw RemindersError.noDefaultList
            }
            item.calendar = calendar
        }

        var components: Set<Calendar.Component> = [.year, .month, .day]
        if includeTime { components.formUnion([.hour, .minute]) }
        item.title = title
        item.notes = notes.isEmpty ? nil : notes
        item.startDateComponents = start.map { Calendar.current.dateComponents(components, from: $0) }
        item.dueDateComponents = due.map { Calendar.current.dateComponents(components, from: $0) }
        item.isCompleted = completed

        try store.save(item, commit: true)
        return item.calendarItemIdentifier
    }

    /// Returns completion state of a linked reminder, or nil if it no longer exists / no access.
    func isCompleted(identifier: String) -> Bool? {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return nil }
        return reminder(for: identifier)?.isCompleted
    }

    func remove(identifier: String) async throws {
        try await ensureAccess()
        if let item = reminder(for: identifier) {
            try store.remove(item, commit: true)
        }
    }
}
