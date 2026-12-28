import CoreLocation
import EventKit
import Foundation
import ScritaCore
import UIKit
import UserNotifications

@MainActor
enum NativeSystem {
    static func deviceSnapshot() -> [String: String] {
        let device = UIDevice.current
        let monitoring = device.isBatteryMonitoringEnabled
        if !monitoring { device.isBatteryMonitoringEnabled = true }
        defer { if !monitoring { device.isBatteryMonitoringEnabled = false } }
        let screen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen
        var fields = [
            // Deliberately expose a generic device type, never a personal name.
            "model": device.model, "systemName": device.systemName, "systemVersion": device.systemVersion,
            "locale": Locale.current.identifier, "language": Locale.preferredLanguages.first ?? "",
            "charging": device.batteryState == .charging ? "1" : "0",
            "full": device.batteryState == .full ? "1" : "0",
            "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled ? "1" : "0"
        ]
        // iOS returns -1 for unknown battery state, including on simulators.
        fields["battery"] = String(device.batteryLevel)
        if let screen {
            fields["width"] = String(Double(screen.bounds.width))
            fields["height"] = String(Double(screen.bounds.height))
            fields["scale"] = String(Double(screen.scale))
        }
        return fields
    }

    private enum Failure: Error { case denied, unavailable, invalid, tooMany }
    private static let notificationPrefix = "com.liueggy.scrita.preview."

    /// Execute only from the native one-use approval sheet. Errors are
    /// deliberately generic. They never pass EventKit or CLLocation objects to JS.
    static func perform(_ r: PreviewSystemRequest) async -> String {
        do {
            try Task.checkCancellation()
            guard UIApplication.shared.applicationState == .active else { throw Failure.unavailable }
            let value: Any
            switch r.operation {
            case .calendarToday, .calendarTomorrow, .calendarBetween:
                value = try await events(r)
            case .remindersIncomplete, .remindersToday:
                value = try await reminders(today: r.operation == .remindersToday)
            case .location:
                let point = try await LocationReader().read()
                value = ["latitude": (point.latitude * 100).rounded() / 100,
                         "longitude": (point.longitude * 100).rounded() / 100]
            case .clipboardRead:
                value = String((UIPasteboard.general.string ?? "").prefix(4_000))
            case .clipboardWrite:
                guard let text = r.text else { throw Failure.invalid }
                UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true])
                value = true
            case .notification:
                try await schedule(r)
                value = true
            case .haptic:
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                value = true
            }
            try Task.checkCancellation()
            let result = try JSONSerialization.data(withJSONObject: ["data": value])
            guard result.count < 256 * 1024 else { throw Failure.invalid }
            return String(decoding: result, as: UTF8.self)
        } catch Failure.denied {
            return #"{"error":"没有系统权限。请在 iOS 设置中检查 Scrita 的权限。"}"#
        } catch Failure.tooMany {
            return #"{"error":"已有 8 条待发送通知，请先在设置中撤销。"}"#
        } catch {
            return #"{"error":"系统操作未完成，请检查权限、时间范围或设备状态。"}"#
        }
    }

    static func interval(_ r: PreviewSystemRequest) -> (Date, Date)? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        switch r.operation {
        case .calendarBetween:
            guard let start = r.start, let end = r.end else { return nil }
            return (Date(timeIntervalSince1970: start / 1000), Date(timeIntervalSince1970: end / 1000))
        case .calendarToday, .calendarTomorrow:
            guard let start = calendar.date(byAdding: .day, value: r.operation == .calendarToday ? 0 : 1, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            return (start, end)
        default: return nil
        }
    }

    private static func events(_ request: PreviewSystemRequest) async throws -> [[String: Any]] {
        let store = EKEventStore()
        guard let dates = interval(request) else { throw Failure.invalid }
        guard try await store.requestFullAccessToEvents() else { throw Failure.denied }
        try Task.checkCancellation()
        let predicate = store.predicateForEvents(withStart: dates.0, end: dates.1, calendars: nil)
        return store.events(matching: predicate).prefix(20).compactMap { event in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            return ["title": String((event.title ?? "").prefix(120)),
                    "startDate": start.timeIntervalSince1970 * 1000,
                    "endDate": end.timeIntervalSince1970 * 1000, "isAllDay": event.isAllDay,
                    "calendar": ["title": String((event.calendar?.title ?? "").prefix(80)), "color": "#D71921"]]
        }
    }

    private static func reminders(today: Bool) async throws -> [[String: Any]] {
        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw Failure.denied }
        try Task.checkCancellation()
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: today ? start : nil,
            ending: today ? cal.date(byAdding: .day, value: 1, to: start) : nil, calendars: nil
        )
        let rows: [EKReminder] = try await withCheckedThrowingContinuation { continuation in
            store.fetchReminders(matching: predicate) { result in
                guard let result else { continuation.resume(throwing: Failure.unavailable); return }
                continuation.resume(returning: result)
            }
        }
        var result: [[String: Any]] = []
        for item in rows where !item.isCompleted {
            var record: [String: Any] = ["title": String((item.title ?? "").prefix(120)), "isCompleted": false]
            if let parts = item.dueDateComponents, let date = cal.date(from: parts) {
                if today && !cal.isDateInToday(date) { continue }
                record["dueDate"] = date.timeIntervalSince1970 * 1000
            } else if today { continue }
            result.append(record)
            if result.count == 20 { break }
        }
        return result
    }

    private static func schedule(_ request: PreviewSystemRequest) async throws {
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.alert, .sound]) else { throw Failure.denied }
        guard await pending().count < 8 else { throw Failure.tooMany }
        let content = UNMutableNotificationContent()
        content.title = request.title ?? ""
        content.body = request.text ?? ""
        content.sound = .default
        let delay = request.trigger.map { $0 / 1000 - Date().timeIntervalSince1970 } ?? 5
        guard delay > 0, delay <= 30 * 86400 else { throw Failure.invalid }
        try Task.checkCancellation()
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(delay, 1), repeats: false)
        let id = notificationPrefix + UUID().uuidString
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func pending() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
            .map(\.identifier).filter { $0.hasPrefix(notificationPrefix) }
    }

    static func cancelPending() async {
        let ids = await pending()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}

@MainActor
private final class LocationReader: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D, Error>?
    private var timeout: Task<Void, Never>?
    private var requested = false

    func read() async throws -> CLLocationCoordinate2D {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                manager.delegate = self
                manager.desiredAccuracy = kCLLocationAccuracyKilometer
                timeout = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled else { return }
                    self?.finish(nil)
                }
                if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
                else { check() }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(nil) }
        }
    }

    private func check() {
        guard continuation != nil, !requested else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            requested = true
            manager.requestLocation()
        case .notDetermined: break
        default: finish(nil)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in self?.check() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in self?.finish(nil) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let point = locations.last(where: { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) < 180 })?.coordinate
        Task { @MainActor [weak self] in self?.finish(point) }
    }

    private func finish(_ point: CLLocationCoordinate2D?) {
        guard let continuation else { return }
        self.continuation = nil
        manager.delegate = nil
        manager.stopUpdatingLocation()
        timeout?.cancel()
        if let point { continuation.resume(returning: point) }
        else { continuation.resume(throwing: CancellationError()) }
    }
}
