//
//  AppIconAdapter.swift
//  A1AppSDK
//
//  Campaign app icons from Remote Config (`app_icon_config`): shows a bundled alternate icon
//  between two dates, then puts the default icon back. The user's own choice always wins.
//
//  iOS only switches between icons already in the app bundle, and always shows the user an
//  alert when the icon changes. So the SDK changes the icon only when it has to, only while
//  the app is active, and never undoes an icon it did not set.
//

import Foundation
import UIKit

public enum AppIconError: Error, Equatable {
    /// The device or the app does not support alternate icons.
    case notSupported
    /// The app does not bundle an alternate icon with this name.
    case iconNotFound(String)
}

public final class AppIconAdapter: A1Module {

    /// After Remote Config, so the last activated `app_icon_config` can be read.
    public var phase: A1BootPhase { .custom(after: .remoteConfig) }

    private enum StorageKey {
        static let sdkAppliedIcon = "a1sdk.appIcon.sdkAppliedIcon"
        static let userHasChosenIcon = "a1sdk.appIcon.userHasChosenIcon"
        static let declinedCampaignID = "a1sdk.appIcon.declinedCampaignID"
    }

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var analytics: AnalyticsProvider?
    private var configKey = "app_icon_config"
    private var isLoggingEnabled = false
    /// The payload passed to `apply`. Until then, the last activated Remote Config value.
    private var appliedConfig: AppIconConfig?
    private var activationObserver: NSObjectProtocol?
    /// Main thread only.
    private var isChangingIcon = false
    /// Main thread only. `a1sdk_app_icon_missing` once per icon per launch, not per activation.
    private var reportedMissingIcons: Set<String> = []

    public init() {
        defaults = .standard
    }

    /// For tests: keeps the SDK's records out of the app's defaults.
    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    // MARK: - A1Module

    public func configure(context: A1ModuleContext) {
        analytics = context.analytics
        lock.lock()
        configKey = context.configuration.appIconConfigKey
        isLoggingEnabled = context.configuration.isLoggingEnabled
        lock.unlock()

        // Every return to the foreground re-checks the dates, so the icon resets on the first
        // launch after `end_date`. Observed directly: the host need not forward the callback.
        if activationObserver == nil {
            activationObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.scheduleRefresh()
            }
        }
    }

    deinit {
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
    }

    // MARK: - Public API

    /// Apply a freshly fetched payload and re-check the icon.
    ///
    /// Optional: without it the module reads the last activated `app_icon_config` each time
    /// the app becomes active. Call it after a Remote Config fetch to act on the new values
    /// in this session.
    public func apply(_ config: AppIconConfig) {
        lock.lock()
        appliedConfig = config
        lock.unlock()
        scheduleRefresh()
    }

    /// `enable_app_icon_section_in_setting`: whether the app shows its App Icon section in
    /// Settings. False when there is no payload.
    public var isIconSectionEnabled: Bool {
        currentConfig?.isSettingSectionEnabled ?? false
    }

    /// The icon showing now: nil is the default icon. Main thread.
    public var currentIcon: String? {
        UIApplication.shared.alternateIconName
    }

    /// The alternate icons the app bundles, from Info.plist `CFBundleAlternateIcons`
    /// (iPhone and iPad), sorted by name.
    public var availableIcons: [String] {
        Self.bundledIcons().sorted()
    }

    /// Set the icon the user picked in the app's Settings; nil is Default.
    ///
    /// The app's icon screen must call this instead of `setAlternateIconName`, so the SDK
    /// knows the choice is the user's:
    /// - Any icon other than Default is kept from then on: a campaign never replaces it, and
    ///   the end of a campaign never resets it.
    /// - Default during a campaign turns that campaign down. A later campaign still applies.
    ///
    /// `completion` runs on the main thread, with nil on success.
    public func setIcon(_ name: String?, completion: ((Error?) -> Void)? = nil) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.setIcon(name, completion: completion) }
            return
        }
        let name = name?.isEmpty == true ? nil : name
        guard UIApplication.shared.supportsAlternateIcons else {
            completion?(AppIconError.notSupported)
            return
        }
        if let name, !Self.bundledIcons().contains(name) {
            completion?(AppIconError.iconNotFound(name))
            return
        }

        let recordChoice = { [weak self] in
            guard let self else { return }
            self.defaults.removeObject(forKey: StorageKey.sdkAppliedIcon)
            if name != nil {
                self.defaults.set(true, forKey: StorageKey.userHasChosenIcon)
            } else {
                self.defaults.removeObject(forKey: StorageKey.userHasChosenIcon)
                if let config = self.currentConfig,
                   case .success = AppIconScheduler.campaignIcon(for: self.state(config: config)) {
                    self.defaults.set(AppIconScheduler.campaignID(for: config),
                                      forKey: StorageKey.declinedCampaignID)
                }
            }
            self.analytics?.log(.app_icon_user_selected, parameters: ["icon": name ?? "default"])
        }

        // Asking for the icon already showing would raise the system alert for nothing.
        if UIApplication.shared.alternateIconName == name {
            recordChoice()
            completion?(nil)
            return
        }

        UIApplication.shared.setAlternateIconName(name) { [weak self] error in
            DispatchQueue.main.async {
                if let error {
                    self?.reportFailure(error, icon: name, action: "user")
                } else {
                    recordChoice()
                }
                completion?(error)
            }
        }
    }

    /// Re-check the icon now. The module already does this whenever the app becomes active.
    public func refresh() {
        scheduleRefresh()
    }

    // MARK: - Decision

    private var currentConfig: AppIconConfig? {
        lock.lock()
        let applied = appliedConfig
        let key = configKey
        lock.unlock()
        return applied ?? A1SDK.shared.module(RemoteConfigAdapter.self)?.decode(AppIconConfig.self, forKey: key)
    }

    /// Main thread.
    private func state(config: AppIconConfig?, now: Date = Date()) -> AppIconState {
        AppIconState(config: config,
                     now: now,
                     bundledIcons: Self.bundledIcons(),
                     currentIcon: UIApplication.shared.alternateIconName,
                     sdkAppliedIcon: defaults.string(forKey: StorageKey.sdkAppliedIcon),
                     userHasChosenIcon: defaults.bool(forKey: StorageKey.userHasChosenIcon),
                     declinedCampaignID: defaults.string(forKey: StorageKey.declinedCampaignID))
    }

    /// A short delay after activation: calls made while the app is still settling (launch,
    /// returning from a system prompt) can fail or be dropped.
    private func scheduleRefresh() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.evaluate()
        }
    }

    /// Main thread.
    private func evaluate() {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        // Not now: the app is in the background or behind a system prompt, or another
        // change is under way. The next activation tries again.
        guard UIApplication.shared.applicationState == .active, !isChangingIcon else { return }
        // Don't stack the icon alert on a force or optional update prompt.
        if A1SDK.shared.module(AppUpdateAdapter.self)?.isPromptShowing == true { return }

        let config = currentConfig
        var state = state(config: config)

        // The app replaced the SDK's icon itself: the SDK no longer owns what is showing.
        if let applied = state.sdkAppliedIcon, applied != state.currentIcon {
            defaults.removeObject(forKey: StorageKey.sdkAppliedIcon)
            state.sdkAppliedIcon = nil
        }

        if case .failure(.missing) = AppIconScheduler.campaignIcon(for: state),
           let iconName = config?.iconName {
            reportMissingOnce(iconName)
        }

        switch AppIconScheduler.action(for: state) {
        case .keep:
            return
        case .apply(let iconName):
            change(to: iconName) { [weak self] in
                self?.defaults.set(iconName, forKey: StorageKey.sdkAppliedIcon)
                self?.analytics?.log(.app_icon_changed, parameters: [
                    "icon": iconName,
                    "start_date": config?.startDate ?? "",
                    "end_date": config?.endDate ?? ""
                ])
            }
        case .reset(let reason):
            let previous = state.currentIcon ?? ""
            change(to: nil) { [weak self] in
                self?.defaults.removeObject(forKey: StorageKey.sdkAppliedIcon)
                self?.analytics?.log(.app_icon_reset, parameters: ["icon": previous, "reason": reason.rawValue])
            }
        }
    }

    /// Main thread. `onSuccess` runs on the main thread.
    private func change(to iconName: String?, onSuccess: @escaping () -> Void) {
        isChangingIcon = true
        debugLog("Changing app icon to \(iconName ?? "default")")
        UIApplication.shared.setAlternateIconName(iconName) { [weak self] error in
            DispatchQueue.main.async {
                self?.isChangingIcon = false
                if let error {
                    self?.reportFailure(error, icon: iconName, action: iconName == nil ? "reset" : "apply")
                } else {
                    onSuccess()
                }
            }
        }
    }

    // MARK: - Reporting

    private func reportMissingOnce(_ iconName: String) {
        guard reportedMissingIcons.insert(iconName).inserted else { return }
        debugLog("app_icon_config names \"\(iconName)\", which the app does not bundle. Default icon kept.")
        analytics?.log(.app_icon_missing, parameters: ["icon": iconName])
    }

    private func reportFailure(_ error: Error, icon: String?, action: String) {
        debugLog("Changing app icon failed: \(error.localizedDescription)")
        analytics?.reportError(.app_icon_change_failed,
                               message: error.localizedDescription,
                               parameters: ["icon": icon ?? "default", "action": action])
    }

    private func debugLog(_ message: @autoclosure () -> String) {
        lock.lock()
        let enabled = isLoggingEnabled
        lock.unlock()
        guard enabled else { return }
        print("[A1SDK][AppIcon] \(message())")
    }

    // MARK: - Bundle

    /// Alternate icon names from Info.plist. Xcode writes them there from the asset catalog
    /// when "Include All App Icon Assets" is on, or for the names in "Alternate App Icon Sets".
    static func bundledIcons(in bundle: Bundle = .main) -> Set<String> {
        var names = Set<String>()
        for key in ["CFBundleIcons", "CFBundleIcons~ipad"] {
            guard let icons = bundle.object(forInfoDictionaryKey: key) as? [String: Any],
                  let alternates = icons["CFBundleAlternateIcons"] as? [String: Any] else { continue }
            names.formUnion(alternates.keys)
        }
        return names
    }
}
