//
//  ReachabilityAdapter.swift
//  A1AppSDK
//
//  One long-lived NWPathMonitor for the whole process, replacing the hand-written
//  reachability helpers in the host apps and the per-call reachability object the ads
//  module rebuilt on every single ad check.
//

import Foundation
import Network

/// The interface the current connection uses, or `offline`.
///
/// `description` is the exact value sent as the `network_type` parameter of
/// `a1sdk_network_status_changed`. The strings come from the apps' own reachability
/// helper, so do not reword them.
public enum A1NetworkType: String, CustomStringConvertible, Sendable {
    /// No usable path.
    case offline
    /// Online over Wi-Fi.
    case wifi
    /// Online over cellular.
    case cellular
    /// Online over wired Ethernet, or an interface the system reports as `other` (VPN).
    case ethernet
    /// Online, but over an interface none of the above covers.
    case unknown

    public var description: String {
        switch self {
        case .offline:  return "Offline"
        case .wifi:     return "WiFi"
        case .cellular: return "Cellular"
        case .ethernet: return "Ethernet/VPN"
        case .unknown:  return "Unknown"
        }
    }

    public var isOnline: Bool { self != .offline }
}

public final class ReachabilityAdapter: A1Module {

    public var phase: A1BootPhase { .foundation }

    // Constructed in configure(), never in a stored-property initialiser: allocating an
    // NWPathMonitor already stands up a system path object, and a module the host registers
    // but never configures must cost nothing.
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "com.a1appsdk.reachability")
    private let lock = NSLock()

    // Seeded optimistically. The first path update lands a few milliseconds after start,
    // and a false "offline" in that window silently suppresses a launch-time ad, whereas a
    // false "online" costs one request the vendor SDKs already fail gracefully.
    private var connected = true
    private var expensive = false
    private var constrained = false
    private var networkTypeValue: A1NetworkType = .unknown
    /// Last type sent in `a1sdk_network_status_changed`. Nil until the first path update,
    /// so each launch logs the type it starts on, as the apps' own helper did.
    private var lastLoggedType: A1NetworkType?

    private var observers: [UUID: (Bool) -> Void] = [:]
    private var isMonitoring = false
    private var analytics: AnalyticsProvider?
    private var isLoggingEnabled = false

    public init() {}

    deinit { monitor?.cancel() }

    // MARK: - A1Module

    public func configure(context: A1ModuleContext) {
        analytics = context.analytics
        isLoggingEnabled = context.configuration.isNetworkStatusLoggingEnabled

        lock.lock()
        guard !isMonitoring else { lock.unlock(); return }
        isMonitoring = true
        lock.unlock()

        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in self?.apply(path) }
        monitor.start(queue: queue)
    }

    // MARK: - State

    /// Cheap synchronous read — a cached value, not a fresh probe.
    public var isConnected: Bool { lock.lock(); defer { lock.unlock() }; return connected }

    /// Cellular, personal hotspot, or another interface the user pays for.
    public var isExpensive: Bool { lock.lock(); defer { lock.unlock() }; return expensive }

    /// Low Data Mode is on for the current interface.
    public var isConstrained: Bool { lock.lock(); defer { lock.unlock() }; return constrained }

    /// The interface of the current connection, or `.offline`. `.unknown` until the first path update.
    public var networkType: A1NetworkType { lock.lock(); defer { lock.unlock() }; return networkTypeValue }

    // MARK: - Observation

    /// Observe connectivity. Fires immediately with the current value, then on every flip.
    ///
    /// The returned token cancels itself on deinit — store it in a property or the
    /// subscription dies at the end of the calling scope.
    @discardableResult
    public func observe(_ handler: @escaping (Bool) -> Void) -> A1ObservationToken {
        let key = UUID()

        lock.lock()
        observers[key] = handler
        let current = connected
        lock.unlock()

        deliver([handler], value: current)

        return A1ObservationToken { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.observers[key] = nil
            self.lock.unlock()
        }
    }

    // MARK: - Path handling

    private func apply(_ path: NWPath) {
        let isUp = path.status == .satisfied
        let isExpensive = path.isExpensive
        let type = Self.networkType(of: path)

        lock.lock()
        expensive = isExpensive
        constrained = path.isConstrained
        networkTypeValue = type
        // The system calls this handler repeatedly with an unchanged path; log a real change only.
        let shouldLog = isLoggingEnabled && type != lastLoggedType
        if shouldLog { lastLoggedType = type }
        // Observers hear about connectivity only: Wi-Fi to cellular on a live connection is
        // not a connectivity change.
        let connectivityChanged = isUp != connected
        connected = isUp
        let handlers = connectivityChanged ? Array(observers.values) : []
        lock.unlock()

        if shouldLog {
            analytics?.log(A1Event(
                .network_status_changed,
                parameters: [
                    "connected": isUp ? "yes" : "no",
                    "expensive": isExpensive ? "yes" : "no",
                    "user_state": type.isOnline ? "Online" : "Offline",
                    "network_type": type.description
                ]
            ))
        }

        deliver(handlers, value: isUp)
    }

    private static func networkType(of path: NWPath) -> A1NetworkType {
        guard path.status == .satisfied else { return .offline }
        if path.usesInterfaceType(.wifi) { return .wifi }
        if path.usesInterfaceType(.cellular) { return .cellular }
        if path.usesInterfaceType(.wiredEthernet) || path.usesInterfaceType(.other) { return .ethernet }
        return .unknown
    }

    private func deliver(_ handlers: [(Bool) -> Void], value: Bool) {
        guard !handlers.isEmpty else { return }
        if Thread.isMainThread {
            handlers.forEach { $0(value) }
        } else {
            DispatchQueue.main.async { handlers.forEach { $0(value) } }
        }
    }
}
