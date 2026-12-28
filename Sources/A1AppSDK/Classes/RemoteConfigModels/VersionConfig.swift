//
//  VersionConfig.swift
//  A1AppSDK
//
//  The `version_config` Remote Config payload for the update prompts.
//
//  Created by Navnidhi on 01/01/24.
//  Copyright © 2024 A1Apps. All rights reserved.
//

import Foundation

/// The update gate, read from the Firebase Remote Config JSON parameter `version_config`
/// (`A1Configuration.versionConfigKey`). The host app fetches Remote Config and hands the
/// decoded value to `AppUpdateAdapter.apply(_:appStoreURL:)`; the SDK never fetches it.
///
/// ```json
/// {
///   "minVersion": "1.0.47",
///   "stableVersion": "1.0.47",
///   "forceEnabled": true,
///   "forceTitle":   { "en": "Update required" },
///   "forceMessage": { "en": "Please update to continue." },
///   "appStoreURL":  "https://apps.apple.com/app/id1234567890"
/// }
/// ```
///
/// Only `minVersion` and `stableVersion` existed before 3.0.6. Every other field is optional,
/// and a missing or malformed field falls back to its default instead of failing the decode.
public struct VersionConfig: Codable {
    /// Kill switch for the force prompt. `false` never forces, whatever `minVersion` says;
    /// the optional prompt still follows `stableVersion`. Missing in the payload = `true`.
    public let forceEnabled: Bool
    /// Installed versions below this get the blocking prompt. Empty = no force prompt.
    public let minVersion: String
    /// Installed versions below this get the once-per-session optional prompt. Empty = none.
    public let stableVersion: String
    /// Copy for the prompts: a plain string or a per-language map. `nil` or empty uses the
    /// SDK's localized defaults (`FORCE_TITLE`, `FORCE_MESSAGE`, `OPTIONAL_TITLE`, `OPTIONAL_MESSAGE`).
    public let forceTitle: LocalizedText?
    public let forceMessage: LocalizedText?
    public let optionalTitle: LocalizedText?
    public let optionalMessage: LocalizedText?
    /// Where "Update Now" goes, e.g. `https://apps.apple.com/app/id1234567890`. When present
    /// and valid it wins over the URL the app passes; missing or invalid falls back to it.
    public let appStoreURL: String?

    enum CodingKeys: String, CodingKey {
        case  forceEnabled, minVersion, stableVersion
        case forceTitle, forceMessage, optionalTitle, optionalMessage
        case appStoreURL
    }

    public init() {
        self.init(minVersion: "", stableVersion: "")
    }

    public init(minVersion: String, stableVersion: String) {
        self.init(forceEnabled: true, minVersion: minVersion, stableVersion: stableVersion)
    }

    public init(forceEnabled: Bool,
                minVersion: String,
                stableVersion: String,
                forceTitle: LocalizedText? = nil,
                forceMessage: LocalizedText? = nil,
                optionalTitle: LocalizedText? = nil,
                optionalMessage: LocalizedText? = nil,
                appStoreURL: String? = nil) {
        self.forceEnabled = forceEnabled
        self.minVersion = minVersion
        self.stableVersion = stableVersion
        self.forceTitle = forceTitle
        self.forceMessage = forceMessage
        self.optionalTitle = optionalTitle
        self.optionalMessage = optionalMessage
        self.appStoreURL = Self.validStoreURL(appStoreURL)
    }

    /// For apps that keep three flat Remote Config parameters instead of `version_config`:
    /// `ios_minimum_version` (String), `force_update_message` (String, plain text or a JSON
    /// language map) and `force_update_enabled` (Boolean). The host reads them after its own
    /// fetch and passes them here; the result behaves exactly like the JSON payload.
    /// `appStoreURL` can come from a fourth parameter (e.g. `ios_app_store_url`).
    ///
    /// ```swift
    /// let rc = RemoteConfig.remoteConfig()
    /// let enabled = rc["force_update_enabled"]
    /// let config = VersionConfig(minimumVersion: rc["ios_minimum_version"].stringValue,
    ///                            forceMessage: rc["force_update_message"].stringValue,
    ///                            // unset reads as false; nil means "enabled"
    ///                            forceEnabled: enabled.source == .static ? nil : enabled.boolValue)
    /// ```
    public init(minimumVersion: String,
                forceMessage: String?,
                forceEnabled: Bool?,
                stableVersion: String = "",
                appStoreURL: String? = nil) {
        self.init(forceEnabled: forceEnabled ?? true, minVersion: minimumVersion.trimmingCharacters(in: .whitespacesAndNewlines),
                  stableVersion: stableVersion.trimmingCharacters(in: .whitespacesAndNewlines),
                  forceMessage: forceMessage.flatMap(LocalizedText.init(rawValue:)),
                  appStoreURL: appStoreURL)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // `try?` per field: one bad value must not throw away the whole gate.
        forceEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .forceEnabled)) ?? true
        minVersion = (try? container.decodeIfPresent(String.self, forKey: .minVersion)) ?? ""
        stableVersion = (try? container.decodeIfPresent(String.self, forKey: .stableVersion)) ?? ""
        forceTitle = (try? container.decodeIfPresent(LocalizedText.self, forKey: .forceTitle)) ?? nil
        forceMessage = (try? container.decodeIfPresent(LocalizedText.self, forKey: .forceMessage)) ?? nil
        optionalTitle = (try? container.decodeIfPresent(LocalizedText.self, forKey: .optionalTitle)) ?? nil
        optionalMessage = (try? container.decodeIfPresent(LocalizedText.self, forKey: .optionalMessage)) ?? nil
        appStoreURL = Self.validStoreURL((try? container.decodeIfPresent(String.self, forKey: .appStoreURL)) ?? nil)
    }

    /// A trimmed `https` / `http` URL with a host, or nil — so a typo in the console falls
    /// back to the app's own URL instead of a button that opens nothing. `itms-apps` is left
    /// out: `canOpenURL` refuses it unless the app lists the scheme in its Info.plist.
    static func validStoreURL(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              url.host?.isEmpty == false else { return nil }
        return trimmed
    }

    // MARK: Gate

    /// Whether `appVersion` must be blocked. Numeric compare, so "1.0.10" > "1.0.9".
    public func requiresForceUpdate(appVersion: String?) -> Bool {
        guard forceEnabled, !minVersion.isEmpty, let appVersion, !appVersion.isEmpty else { return false }
        return minVersion.compare(appVersion, options: .numeric) == .orderedDescending
    }

    /// Whether `appVersion` should be offered the optional update.
    public func offersOptionalUpdate(appVersion: String?) -> Bool {
        guard !stableVersion.isEmpty, let appVersion, !appVersion.isEmpty else { return false }
        return stableVersion.compare(appVersion, options: .numeric) == .orderedDescending
    }
}
