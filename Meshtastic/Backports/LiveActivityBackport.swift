//
//  LiveActivityBackport.swift
//  Meshtastic
//
//  iOS 15 backport of ActivityKit (Live Activities)
//  Uses Local Notifications + Persistent Banner View + Background App Refresh
//

import Foundation
import SwiftUI
import Combine
import UserNotifications
import BackgroundTasks
import OSLog

@available(iOS 15.0, *)
public enum LiveActivityError: Error, LocalizedError {
    case notAuthorized
    case alreadyRunning
    case notRunning
    case invalidState
    case backgroundTaskFailed

    public var errorDescription: String? {
        switch self {
        case .notAuthorized: return "Live Activities not authorized"
        case .alreadyRunning: return "Live Activity already running"
        case .notRunning: return "No Live Activity running"
        case .invalidState: return "Invalid Live Activity state"
        case .backgroundTaskFailed: return "Background task failed"
        }
    }
}

// MARK: - Activity Authorization

@available(iOS 15.0, *)
@MainActor
public final class ActivityAuthorizationInfo: ObservableObject {
    @Published public private(set) var areActivitiesEnabled: Bool = false
    private var cancellables: Set<AnyCancellable> = []

    public init() {
        checkAuthorization()
        // Monitor for changes
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.checkAuthorization() }
            .store(in: &cancellables)
    }

    public var activityEnablementUpdates: AsyncStream<Bool> {
        AsyncStream { continuation in
            checkAuthorization()
            continuation.yield(areActivitiesEnabled)

            let observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.checkAuthorization()
                continuation.yield(self?.areActivitiesEnabled ?? false)
            }
            continuation.onTermination = { @Sendable _ in
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }

    private func checkAuthorization() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.areActivitiesEnabled = settings.authorizationStatus == .authorized
            }
        }
    }
}

// MARK: - Activity State

@available(iOS 15.0, *)
public enum ActivityState: String, CaseIterable, Sendable {
    case active = "active"
    case stale = "stale"
    case ended = "ended"
    case dismissed = "dismissed"
}

// MARK: - Activity Content

@available(iOS 15.0, *)
public struct ActivityContent<State: Codable & Sendable>: Codable, Sendable {
    public let state: State
    public let staleDate: Date?

    public init(state: State, staleDate: Date?) {
        self.state = state
        self.staleDate = staleDate
    }
}

// MARK: - Activity Protocol

@available(iOS 15.0, *)
public protocol ActivityAttributes: Codable, Sendable {
    associatedtype ContentState: Codable, Sendable
}

@available(iOS 15.0, *)
public final class Activity<Attributes: ActivityAttributes>: ObservableObject, Identifiable {
    public let id: String
    public let attributes: Attributes
    @Published public private(set) var content: ActivityContent<Attributes.ContentState>
    @Published public private(set) var activityState: ActivityState = .active

    private var updateTask: Task<Void, Never>?
    private var staleTimer: Timer?

    init(attributes: Attributes, content: ActivityContent<Attributes.ContentState>) {
        self.id = UUID().uuidString
        self.attributes = attributes
        self.content = content
        scheduleStaleCheck()
    }

    public var activityStateUpdates: AsyncStream<ActivityState> {
        AsyncStream { continuation in
            continuation.yield(activityState)
            let observer = NotificationCenter.default.addObserver(forName: Foundation.Notification.Name.activityStateChanged, object: self, queue: .main) { notification in
                if let state = notification.userInfo?["state"] as? ActivityState {
                    continuation.yield(state)
                }
            }
            continuation.onTermination = { @Sendable _ in
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }

    public func update(_ newContent: ActivityContent<Attributes.ContentState>) async {
        await MainActor.run {
            self.content = newContent
            self.scheduleStaleCheck()
            self.postUpdateNotification()
        }
    }

    public func end(_ finalContent: ActivityContent<Attributes.ContentState>?, dismissalPolicy: ActivityDismissalPolicy) async {
        await MainActor.run {
            if let finalContent = finalContent {
                self.content = finalContent
            }
            self.activityState = .ended
            self.invalidateStaleTimer()
            LiveActivityManager.shared.removeActivity(self)
            self.postEndNotification()
        }
    }

    private func scheduleStaleCheck() {
        invalidateStaleTimer()
        guard let staleDate = content.staleDate else { return }
        let interval = staleDate.timeIntervalSinceNow
        if interval > 0 {
            staleTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    self?.activityState = .stale
                    self?.postStateChangeNotification()
                }
            }
        }
    }

    private func invalidateStaleTimer() {
        staleTimer?.invalidate()
        staleTimer = nil
    }

    private func postUpdateNotification() {
        NotificationCenter.default.post(name: Foundation.Notification.Name.activityDidUpdate, object: self)
    }

    private func postEndNotification() {
        NotificationCenter.default.post(name: Foundation.Notification.Name.activityDidEnd, object: self)
    }

    private func postStateChangeNotification() {
        NotificationCenter.default.post(name: Foundation.Notification.Name.activityStateChanged, object: self, userInfo: ["state": activityState])
    }
}

@available(iOS 15.0, *)
public enum ActivityDismissalPolicy: Sendable {
    case immediate
    case after(Date)
    case defaultPolicy
}

// MARK: - Activity Request

@available(iOS 15.0, *)
public struct ActivityRequest<Attributes: ActivityAttributes> {
    public let attributes: Attributes
    public let content: ActivityContent<Attributes.ContentState>
    public let pushType: PushType?

    public init(attributes: Attributes, content: ActivityContent<Attributes.ContentState>, pushType: PushType?) {
        self.attributes = attributes
        self.content = content
        self.pushType = pushType
    }

    public enum PushType: Sendable {
        case token(String)
        case none
    }
}

// MARK: - Live Activity Manager (Singleton)

@available(iOS 15.0, *)
@MainActor
public final class LiveActivityManager: ObservableObject {
    public static let shared = LiveActivityManager()

    @Published public private(set) var activities: [AnyActivity] = []
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    private init() {
        setupBackgroundRefresh()
        restoreActivities()
    }

    // MARK: - Public API

    public func request<Attributes: LiveActivityAttributesProtocol>(
        attributes: Attributes,
        content: ActivityContent<Attributes.ContentState>,
        pushType: ActivityRequest<Attributes>.PushType? = nil
    ) throws -> Activity<Attributes> {
        // Check if we already have an activity for these attributes
        if let existing = activities.compactMap({ $0.base as? Activity<Attributes> }).first(where: { $0.attributes.modeKey == attributes.modeKey }) {
            // Update existing
            Task { await existing.update(content) }
            return existing
        }

        let activity = Activity(attributes: attributes, content: content)
        let anyActivity = AnyActivity(activity)
        activities.append(anyActivity)

        // Schedule local notification for lock screen
        scheduleLocalNotification(for: anyActivity)

        // Start background task for updates
        startBackgroundTask()

        saveActivities()
        return activity
    }

    public func activities<Attributes: ActivityAttributes>(ofType type: Attributes.Type) -> [Activity<Attributes>] {
        activities.compactMap { $0.base as? Activity<Attributes> }
    }

    fileprivate func removeActivity(_ activity: Any) {
        activities.removeAll { $0.id == (activity as? AnyActivity)?.id }
        saveActivities()

        if activities.isEmpty {
            endBackgroundTask()
        }
    }

    // MARK: - Background Refresh

    private func setupBackgroundRefresh() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.meshtastic.liveactivity.refresh", using: .main) { task in
            self.handleBackgroundRefresh(task: task as! BGAppRefreshTask)
        }
    }

    private func startBackgroundTask() {
        if backgroundTaskID == .invalid {
            backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "LiveActivityUpdates") { [weak self] in
                self?.endBackgroundTask()
            }
        }
    }

    private func endBackgroundTask() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
    }

    private func handleBackgroundRefresh(task: BGAppRefreshTask) {
        task.expirationHandler = { [weak self] in
            self?.endBackgroundTask()
            task.setTaskCompleted(success: false)
        }

        // Refresh all active activities
        Task {
            for activity in activities {
                if activity.state == .active || activity.state == .stale {
                    await activity.refreshContent()
                }
            }
            scheduleNextBackgroundRefresh()
            task.setTaskCompleted(success: true)
        }
    }

    private func scheduleNextBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.meshtastic.liveactivity.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes
        try? BGTaskScheduler.shared.submit(request)
    }

    // MARK: - Persistence

    private func saveActivities() {
        let data = activities.compactMap { $0.persistableData }
        UserDefaults.standard.set(data, forKey: "LiveActivityBackport.Activities")
    }

    private func restoreActivities() {
        guard let data = UserDefaults.standard.array(forKey: "LiveActivityBackport.Activities") as? [[String: Any]] else { return }

        // Note: Full restoration requires type information
        // For now, we just clear stale activities on launch
        activities.removeAll { !$0.isValid }
    }

    // MARK: - Notifications

    private func scheduleLocalNotification(for activity: AnyActivity) {
        let content = UNMutableNotificationContent()
        content.title = activity.displayTitle
        content.body = activity.displayBody
        content.categoryIdentifier = "LIVE_ACTIVITY"
        content.sound = .none

        // For iOS 15, we show as a persistent banner-style notification
        let request = UNNotificationRequest(identifier: "liveactivity_\(activity.id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                Logger().error("Failed to schedule live activity notification: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - Type Erasure for Activities

@available(iOS 15.0, *)
public protocol ActivityProtocol: AnyObject {
    var id: String { get }
    var state: ActivityState { get }
    var displayTitle: String { get }
    var displayBody: String { get }
    var isValid: Bool { get }
    var persistableData: [String: Any]? { get }
    func refreshContent() async
}

@available(iOS 15.0, *)
extension Activity: ActivityProtocol where Attributes: ActivityAttributes {
    public var displayTitle: String {
        "Meshtastic"
    }

    public var displayBody: String {
        "Live Activity active"
    }

    public var isValid: Bool {
        activityState != .ended && activityState != .dismissed
    }

    public var persistableData: [String: Any]? {
        [
            "id": id,
            "attributes": try? JSONEncoder().encode(attributes),
            "content": try? JSONEncoder().encode(content),
            "state": activityState.rawValue
        ]
    }

    public func refreshContent() async {
        // Override in subclasses
    }
}

@available(iOS 15.0, *)
public struct AnyActivity: Identifiable {
    public let id: String
    let base: ActivityProtocol

    public init<Attributes: ActivityAttributes>(_ activity: Activity<Attributes>) {
        self.id = activity.id
        self.base = activity
    }

    public var state: ActivityState { base.state }
    public var displayTitle: String { base.displayTitle }
    public var displayBody: String { base.displayBody }
    public var isValid: Bool { base.isValid }
    public var persistableData: [String: Any]? { base.persistableData }

    func refreshContent() async {
        await base.refreshContent()
    }
}

// MARK: - Protocol for Attributes with Mode Key

@available(iOS 15.0, *)
public protocol LiveActivityAttributesProtocol: ActivityAttributes {
    var modeKey: String { get }
}

// MARK: - SwiftUI View for Live Activity Banner

@available(iOS 15.0, *)
public struct LiveActivityBanner<Content: View>: View {
    let activity: AnyActivity?
    @ViewBuilder let content: (ActivityProtocol) -> Content

    public var body: some View {
        if let activity = activity {
            content(activity.base)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Notification Names

@available(iOS 15.0, *)
extension Foundation.Notification.Name {
    static let activityDidUpdate = Foundation.Notification.Name("LiveActivityBackport.ActivityDidUpdate")
    static let activityDidEnd = Foundation.Notification.Name("LiveActivityBackport.ActivityDidEnd")
    static let activityStateChanged = Foundation.Notification.Name("LiveActivityBackport.ActivityStateChanged")
}

// MARK: - Dynamic Island Simulation (iOS 15)

@available(iOS 15.0, *)
public struct DynamicIslandView<Content: View>: View {
    let compactLeading: Content
    let compactTrailing: Content
    let minimal: Content
    let expanded: Content

    public init(
        @ViewBuilder compactLeading: () -> Content,
        @ViewBuilder compactTrailing: () -> Content,
        @ViewBuilder minimal: () -> Content,
        @ViewBuilder expanded: () -> Content
    ) {
        self.compactLeading = compactLeading()
        self.compactTrailing = compactTrailing()
        self.minimal = minimal()
        self.expanded = expanded()
    }

    public var body: some View {
        // On iOS 15, we can't use real Dynamic Island
        // This provides a similar UI in a banner
        VStack(spacing: 8) {
            HStack {
                compactLeading
                Spacer()
                compactTrailing
            }
            .font(.caption)
            .foregroundColor(.primary)

            expanded
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 4)
    }
}

// MARK: - WidgetFamily Equivalent

@available(iOS 15.0, *)
public enum WidgetFamily: String, CaseIterable, Sendable {
    case systemSmall = "systemSmall"
    case systemMedium = "systemMedium"
    case systemLarge = "systemLarge"
    case systemExtraLarge = "systemExtraLarge"
    case accessoryInline = "accessoryInline"
    case accessoryCircular = "accessoryCircular"
    case accessoryRectangular = "accessoryRectangular"
}

// MARK: - WidgetCenter Backport

@available(iOS 15.0, *)
@MainActor
public final class WidgetCenter: ObservableObject {
    public static let shared = WidgetCenter()

    private init() {}

    public func getCurrentConfigurations(completion: @escaping (Result<[WidgetInfo], Error>) -> Void) {
        // On iOS 15, we can't access widget configurations
        // Return empty or cached data
        completion(.success([]))
    }

    public func reloadTimelines(ofKind kind: String) {
        // Trigger widget refresh via background task
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.meshtastic.widget.refresh", using: .main) { _ in }
        let request = BGAppRefreshTaskRequest(identifier: "com.meshtastic.widget.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 1)
        try? BGTaskScheduler.shared.submit(request)
    }
}

@available(iOS 15.0, *)
public struct WidgetInfo: Identifiable, Sendable {
    public let id: String
    public let kind: String
    public let family: WidgetFamily

    public init(kind: String, family: WidgetFamily) {
        self.id = "\(kind)_\(family.rawValue)"
        self.kind = kind
        self.family = family
    }
}

// MARK: - ControlCenter Backport (iOS 18+ feature, stub for iOS 15)

@available(iOS 15.0, *)
@MainActor
public final class ControlCenter {
    public static let shared = ControlCenter()

    private init() {}

    public func currentControls() async throws -> [ControlInfo] {
        return []
    }
}

@available(iOS 15.0, *)
public struct ControlInfo: Identifiable, Sendable {
    public let id: String
    public let kind: String

    public init(kind: String) {
        self.id = kind
        self.kind = kind
    }
}