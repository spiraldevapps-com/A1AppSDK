//
//  AppUpdateAdapter.swift
//  A1AppSDK
//
//  Force and optional update prompts, replacing the copy of `AppManager` each host app
//  carried. The version comparison stays in the legacy `AppUpdate`; this module owns the
//  wiring — App Store URL, the remote payload, and re-blocking on return to the foreground.
//

import Foundation
import UIKit

public final class AppUpdateAdapter: A1Module, A1LifecycleObserving {

    /// Boots with Remote Config: the payload must have landed, and a force prompt has to be
    /// able to block the UI before the user gets anywhere.
    /// Immediately AFTER remote config, not alongside it.
    ///
    /// This module reads Remote Config during `configure`, and sharing phase 300 with
    /// `RemoteConfigAdapter` made correctness depend on registration order rather than on the
    /// declared ordering — which is exactly the kind of implicit coupling phases exist to remove.
    public var phase: A1BootPhase { .custom(after: .remoteConfig) }

    private let lock = NSLock()
    private var didReportMissingStoreURL = false
    private var analytics: AnalyticsProvider?
    private var sceneActivationObserver: NSObjectProtocol?
    /// The app's own URL (`A1Configuration.appStoreURL`, or the last one passed to `apply`):
    /// the fallback whenever the Remote Config payload carries no valid `appStoreURL`.
    private var hostStoreURL: String?

    public init() {}

    // MARK: - A1Module

    public func configure(context: A1ModuleContext) {
        analytics = context.analytics
        lock.lock()
        hostStoreURL = context.configuration.appStoreURL
        lock.unlock()
        AppUpdate.shared.appStoreURL = context.configuration.appStoreURL

        // Best effort seed from the last activated payload, so a force prompt can block on
        // launch instead of waiting for this launch's fetch. `apply` overrides it.
        if let cached = A1SDK.shared.module(RemoteConfigAdapter.self)?
            .decode(VersionConfig.self, forKey: context.configuration.versionConfigKey) {
            AppUpdate.shared.versionConfig = cached
            AppUpdate.shared.appStoreURL = storeURL(for: cached, passed: nil)
        }

        // A scene becoming active covers the launch block (the window scene may not exist
        // yet during `configure`) and the return from the App Store, even when the host
        // does not forward `applicationDidBecomeActive`.
        if sceneActivationObserver == nil {
            sceneActivationObserver = NotificationCenter.default.addObserver(
                forName: UIScene.didActivateNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.checkForceUpdate()
            }
        }

        // Launch after a force-quit: block from the cached payload straight away, without
        // waiting for this launch's fetch or for the host's home screen.
        if AppUpdate.shared.isForceUpdateRequired {
            DispatchQueue.main.async { [weak self] in self?.checkForceUpdate() }
        }
    }

    deinit {
        if let sceneActivationObserver { NotificationCenter.default.removeObserver(sceneActivationObserver) }
    }

    // MARK: - Prompts

    /// Apply a freshly fetched payload.
    ///
    /// "Update Now" opens the payload's `appStoreURL` when it has a valid one; otherwise
    /// `appStoreURL` passed here, otherwise `A1Configuration.appStoreURL`.
    ///
    /// Call it after every Firebase Remote Config fetch the app makes, and with the last
    /// activated values when a fetch fails. The force prompt is checked right away — shown
    /// when the payload blocks the installed version, removed when it no longer does — so
    /// the gate also covers splash, onboarding and paywall screens. The optional prompt
    /// still waits for `checkForUpdate()`.
    public func apply(_ config: VersionConfig, appStoreURL: String? = nil) {
        AppUpdate.shared.configureAppUpdate(url: storeURL(for: config, passed: appStoreURL) ?? "",
                                            config: config)
        checkForceUpdate()
    }

    /// `apply` for apps that keep three flat Remote Config parameters
    /// (`ios_minimum_version`, `force_update_message`, `force_update_enabled`) instead of the
    /// `version_config` JSON. The host reads the values after its own fetch.
    public func applyFlat(minimumVersion: String,
                          forceMessage: String?,
                          forceEnabled: Bool?,
                          stableVersion: String = "",
                          appStoreURL: String? = nil) {
        apply(VersionConfig(minimumVersion: minimumVersion, forceMessage: forceMessage,
                            forceEnabled: forceEnabled, stableVersion: stableVersion),
              appStoreURL: appStoreURL)
    }

    /// Remote Config first, then the app's URL. A URL passed to `apply` replaces the app's
    /// fallback for later payloads too, as it did before 3.0.6.
    private func storeURL(for config: VersionConfig, passed: String?) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let passed, !passed.isEmpty { hostStoreURL = passed }
        return config.appStoreURL ?? hostStoreURL
    }

    /// Show or remove the force prompt to match the current payload. Never shows the optional
    /// prompt. Hops to the main thread itself.
    public func checkForceUpdate() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.checkForceUpdate() }
            return
        }
        if AppUpdate.shared.isForceUpdateRequired { reportMissingStoreURLOnce() }
        // The force prompt brings its own window, so only a window scene is needed; with
        // none yet, the next scene activation retries.
        AppUpdate.shared.refreshForcePrompt()
    }

    /// Show whichever prompt is due. Force wins; the optional prompt appears at most once per
    /// session. No-ops silently until a payload has been applied.
    public func checkForUpdate(canShowOptional: Bool = true) {
        // `connectedScenes` and the presenter are main-thread only; an app calling this from
        // a fetch completion on another queue must not have to know that.
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.checkForUpdate(canShowOptional: canShowOptional) }
            return
        }
        // Force first, in its own window: it needs a scene, not an app window.
        if AppUpdate.shared.isForceUpdateRequired {
            checkForceUpdate()
            return
        }
        AppUpdate.shared.refreshForcePrompt()   // removes a force prompt the payload no longer needs
        guard canShowOptional, canPresent else { return }
        reportMissingStoreURLOnce()
        AppUpdate.shared.checkUpdate(canCheckOptionalUpdate: true)
    }

    /// `true` while an update alert is on screen. Tracks the alert itself, so an alert torn
    /// down with its presenter counts as gone and the foreground re-check keeps working.
    ///
    /// The presenter runs inside a `DispatchQueue.main.async`, so this only turns true on the
    /// run loop turn after `checkForUpdate` — read it later, not on the same turn.
    public var isPromptShowing: Bool { AppUpdate.shared.isPopupShowing }

    // MARK: - A1LifecycleObserving

    /// "Update Now" re-presents the force prompt itself; this is the safety net for a launch
    /// with no scene yet and for a prompt lost with a scene. Force only — the optional prompt
    /// stays a once-per-session nudge.
    public func applicationDidBecomeActive(_ application: UIApplication) {
        checkForceUpdate()
    }

    // MARK: - Presentation

    /// Nothing to present into yet (no window): skip this check, the next foreground retries.
    private var canPresent: Bool {
        UIApplication.shared.connectedScenes.contains { scene in
            (scene as? UIWindowScene)?.windows.contains { $0.rootViewController != nil } == true
        }
    }

    /// An empty URL leaves "Update Now" doing nothing — a silent misconfiguration worth one report.
    private func reportMissingStoreURLOnce() {
        // Only worth reporting when there is a version requirement that a prompt would act on.
        // An app that never configured force-update must get an inert module, not a non-fatal
        // on every launch — that noise reached Crashlytics and AppMetrica in Scanner.
        guard let config = AppUpdate.shared.versionConfig,
              !(config.minVersion.isEmpty && config.stableVersion.isEmpty),
              AppUpdate.shared.appStoreURL?.isEmpty != false else { return }
        lock.lock()
        let alreadyReported = didReportMissingStoreURL
        didReportMissingStoreURL = true
        lock.unlock()

        guard !alreadyReported else { return }
        analytics?.reportError(.app_update_configuration_error,
                               message: "No App Store URL — the update prompt cannot open the store.",
                               parameters: nil)
    }
}
