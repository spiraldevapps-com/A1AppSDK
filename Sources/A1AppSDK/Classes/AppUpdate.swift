//
//  AppUpdate.swift
//  A1Office
//
//  Created by Navnidhi Sharma on 19/01/24.
//

import UIKit

// Prerequisits
// The host app fetches Firebase Remote Config and hands the payload over with
// `AppUpdateAdapter.apply(_:appStoreURL:)`; the SDK never fetches for this feature.
// app store url must be set before checking update
public class AppUpdate {
    public static var shared = AppUpdate()
    private var isOptionalUpdateShown = false
    public var versionConfig: VersionConfig?
    public var appStoreURL: String?

    /// The optional alert currently on screen, if any. Weak: when the alert goes — by a
    /// button, or torn down with a presenter the app dismissed under it — the reference
    /// clears itself.
    private weak var optionalAlert: UIAlertController?

    // Force prompt. It lives in a window of its own above everything the app shows, and is
    // held strongly until the force condition is gone.
    private var forceWindow: UIWindow?
    private var forceAlert: UIAlertController?
    /// The app's key window before the force window took over, handed back on teardown.
    private weak var previousKeyWindow: UIWindow?
    /// A re-present is already scheduled; stops a burst of checks from queueing several.
    private var isForceRepresentScheduled = false

    /// `true` while an update alert is on screen. For the force prompt this stays true for
    /// the whole time it blocks — including the instant between "Update Now" closing the
    /// alert and the re-present — so the foreground re-check never stacks a second one.
    public var isPopupShowing: Bool { isForcePromptShowing || optionalAlert?.presentingViewController != nil }

    /// `true` while the force window is up.
    public var isForcePromptShowing: Bool { forceWindow != nil }

    public func configureAppUpdate(url: String, config: VersionConfig) {
        appStoreURL = url
        versionConfig = config
    }

    /// The installed version, `CFBundleShortVersionString`.
    static var installedVersion: String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    /// `true` when the current payload blocks the installed version.
    public var isForceUpdateRequired: Bool {
        versionConfig?.requiresForceUpdate(appVersion: Self.installedVersion) == true
    }

    /**
     Shows whichever prompt is due: force first; the optional prompt only when no force
     prompt is needed, and at most once per session.
     */
    public func checkUpdate(canCheckOptionalUpdate: Bool = true) {
        guard let config = versionConfig else { return }
        if !checkForceUpdateNeeded(config: config), canCheckOptionalUpdate {
            _ = checkOptionalUpdateNeeded(config: config)
        }
    }

    /// Brings the force prompt in line with the current payload: shows it when the installed
    /// version is blocked, removes it when it no longer is. Never touches the optional prompt.
    /// Main thread only.
    public func refreshForcePrompt() {
        guard let config = versionConfig else {
            tearDownForcePrompt()
            return
        }
        _ = checkForceUpdateNeeded(config: config)
    }

    // MARK: - Force

    /// Shows (or keeps) the force prompt when needed, removes it otherwise. Returns whether
    /// the installed version is blocked.
    private func checkForceUpdateNeeded(config: VersionConfig) -> Bool {
        guard config.requiresForceUpdate(appVersion: Self.installedVersion) else {
            onMain { self.tearDownForcePrompt() }
            return false
        }
        onMain {
            if self.forceWindow != nil {
                // Already blocking: make sure the alert is actually up (it may have been
                // closed by "Update Now" or lost with a scene), with no new impression.
                self.ensureForceAlertPresented()
                return
            }
            sdkDebugPrint("force version is newer than app version")
            EventManager.shared.logEvent(title: AppUpdateKey.event_force_update_home_pop_up_loaded.rawValue)
            guard self.makeForceWindow() else { return }   // no scene yet; next foreground retries
            if self.presentForceAlert() {
                EventManager.shared.logEvent(title: AppUpdateKey.event_force_update_home_pop_up_shown.rawValue)
            }
        }
        return true
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    /// The scene the user is looking at: foreground-active first, then foreground-inactive
    /// (launch, Control Center pulled down), then any.
    private static func targetScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
    }

    private func makeForceWindow() -> Bool {
        guard let scene = Self.targetScene() else { return false }
        previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        let root = UIViewController()
        root.view.backgroundColor = .clear
        window.rootViewController = root
        window.makeKeyAndVisible()
        forceWindow = window
        return true
    }

    /// Follow the user to the active scene (iPad multi-window) and re-present a closed alert.
    private func ensureForceAlertPresented() {
        guard let window = forceWindow else { return }
        if let active = Self.targetScene(), window.windowScene !== active,
           active.activationState == .foregroundActive || window.windowScene == nil {
            window.windowScene = active
        }
        window.isHidden = false
        _ = presentForceAlert()
    }

    /// Presents the force alert in the force window. Retries on the next turns while a
    /// dismissal is still animating. Returns whether the alert was presented now.
    @discardableResult
    private func presentForceAlert(attempt: Int = 0) -> Bool {
        guard let window = forceWindow, let root = window.rootViewController else { return false }
        if let presented = root.presentedViewController, !presented.isBeingDismissed {
            return false   // already up
        }
        if root.presentedViewController != nil || root.isBeingPresented {
            // "Update Now" is still closing the old alert: try again shortly.
            guard attempt < 20 else { return false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.presentForceAlert(attempt: attempt + 1)
            }
            return false
        }

        let config = versionConfig
        let title = config?.forceTitle?.resolved() ?? Localization.forceTitle
        let message = config?.forceMessage?.resolved() ?? Localization.forceMessage
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: Localization.updateNow, style: .default) { [weak self] _ in
            EventManager.shared.logEvent(title: AppUpdateKey.event_force_update_home_update_now_clicked.rawValue)
            if let urlString = self?.appStoreURL, !urlString.isEmpty {
                Utility.openAppStore(urlString: urlString)
            }
            // The alert closes with its only button. Put it straight back — whether or not
            // the store opened — so the user is never in the app unblocked.
            self?.scheduleForceRepresent()
        })
        forceAlert = alert
        root.present(alert, animated: true)
        return true
    }

    private func scheduleForceRepresent() {
        guard !isForceRepresentScheduled else { return }
        isForceRepresentScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isForceRepresentScheduled = false
            // The payload may have changed while the alert was up.
            guard self.isForceUpdateRequired else {
                self.tearDownForcePrompt()
                return
            }
            self.ensureForceAlertPresented()
        }
    }

    private func tearDownForcePrompt() {
        guard let window = forceWindow else { return }
        forceWindow = nil
        forceAlert = nil
        window.rootViewController?.dismiss(animated: false)
        window.isHidden = true
        window.rootViewController = nil
        if let previous = previousKeyWindow, previous.windowScene != nil {
            previous.makeKey()
        }
        previousKeyWindow = nil
    }

    // MARK: - Optional

    private func checkOptionalUpdateNeeded(config: VersionConfig) -> Bool {
        guard isOptionalUpdateShown == false, config.offersOptionalUpdate(appVersion: Self.installedVersion) else {
            return false
        }
        sdkDebugPrint("optional version is newer than app version")
        EventManager.shared.logEvent(title: AppUpdateKey.event_optional_update_home_pop_up_loaded.rawValue)
        let handler: (UIAlertAction) -> () = { [weak self] (alert) in
            self?.isOptionalUpdateShown = true
            EventManager.shared.logEvent(title: AppUpdateKey.event_optional_update_home_may_be_later_clicked.rawValue)
        }
        let handler1: (UIAlertAction) -> () = { [weak self] (alert) in
            self?.isOptionalUpdateShown = true
            EventManager.shared.logEvent(title: AppUpdateKey.event_optional_update_home_update_now_clicked.rawValue)
            if let urlString = self?.appStoreURL {
                Utility.openAppStore(urlString: urlString)
            }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isPopupShowing else { return }
            let title = config.optionalTitle?.resolved() ?? Localization.optionalTitle
            let message = config.optionalMessage?.resolved() ?? Localization.optionalMessage
            self.optionalAlert = Utility.showAlert(title: title, message: message, defaultTitle: Localization.maybeLater, defaultHandler: handler, isCancel: true, cancelTitle: Localization.updateNow, cancelHandler: handler1)
            if self.optionalAlert != nil {
                EventManager.shared.logEvent(title: AppUpdateKey.event_optional_update_home_pop_up_shown.rawValue)
            }
        }
        return true
    }
}
