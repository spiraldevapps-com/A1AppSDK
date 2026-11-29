//
//  FirebaseHandler.swift
//  A1Apps
//
//  Created by Navnidhi on 01/01/24.
//  Copyright © 2024 A1Apps. All rights reserved.
//
import Foundation

// MARK: - AdConfig
public struct AdsConfiguration: Codable {
    public let interInterval: Int
    public let adsEnabled, interEnabled: Bool
    public let interID: String
    public let appOpenEnabled: Bool
    public let appOpenID: String
    public let bannerEnabled: Bool
    public let bannerID: String
    public let appOpenInterval, appOpenInterInterval: Int
    public let interClickInterval: Int
    public var rewardedEnabled: Bool
    public var rewardedID: String
    public var rewardedInterstitialID: String = ""
    public var nativeID: String = ""
    public var nativeEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case interInterval = "inter_interval"
        case adsEnabled = "ads_enabled"
        case interEnabled = "inter_enabled"
        case interID = "inter_id"
        case appOpenEnabled = "app_open_enabled"
        case appOpenID = "app_open_id"
        case bannerEnabled = "banner_enabled"
        case bannerID = "banner_id"
        case appOpenInterval = "app_open_interval"
        case appOpenInterInterval = "app_open_inter_interval"
        case interClickInterval = "inter_click_interval"
        case rewardedEnabled = "rewarded_enabled"
        case rewardedID = "rewarded_id"
        case nativeID = "native_id"
        case nativeEnabled = "native_enabled"

    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        self.interInterval = try container.decodeIfPresent(Int.self, forKey: .interInterval) ?? 0
        self.adsEnabled = try container.decodeIfPresent(Bool.self, forKey: .adsEnabled) ?? false
        self.interEnabled = try container.decodeIfPresent(Bool.self, forKey: .interEnabled) ?? false
        self.interID = try container.decodeIfPresent(String.self, forKey: .interID) ?? ""
        self.appOpenEnabled = try container.decodeIfPresent(Bool.self, forKey: .appOpenEnabled) ?? false
        self.appOpenID = try container.decodeIfPresent(String.self, forKey: .appOpenID) ?? ""
        self.bannerEnabled = try container.decodeIfPresent(Bool.self, forKey: .bannerEnabled) ?? false
        self.bannerID = try container.decodeIfPresent(String.self, forKey: .bannerID) ?? ""
        self.appOpenInterval = try container.decodeIfPresent(Int.self, forKey: .appOpenInterval) ?? 0
        self.appOpenInterInterval = try container.decodeIfPresent(Int.self, forKey: .appOpenInterInterval) ?? 0
        self.interClickInterval = try container.decodeIfPresent(Int.self, forKey: .interClickInterval) ?? 0
        
        // Provide default values for potentially missing fields
        self.rewardedEnabled = try container.decodeIfPresent(Bool.self, forKey: .rewardedEnabled) ?? false
        self.rewardedID = try container.decodeIfPresent(String.self, forKey: .rewardedID) ?? ""
        self.nativeID = try container.decodeIfPresent(String.self, forKey: .nativeID) ?? ""
        self.nativeEnabled = try container.decodeIfPresent(Bool.self, forKey: .nativeEnabled) ?? false
        self.rewardedInterstitialID = ""

    }
    
    /// Fallback used before Remote Config resolves. Every switch is deliberately false and the
    /// unit IDs are Google's public test units — do not swap them for production IDs.
    public init() {
        self.init(interInterval: 10, adsEnabled: false, interEnabled: false,
                  interID: "ca-app-pub-3940256099942544/4411468910",
                  appOpenEnabled: false, appOpenID: "ca-app-pub-3940256099942544/9257395921",
                  bannerEnabled: false, bannerID: "ca-app-pub-3940256099942544/2934735716",
                  appOpenInterval: 10, appOpenInterInterval: 10, interClickInterval: 2,
                  rewardedEnabled: false, rewardedID: "ca-app-pub-3940256099942544/1712485313",
                  nativeID: "ca-app-pub-3940256099942544/3986624511", nativeEnabled: false)
        // The initialiser below takes no `rewardedInterstitialID`, so it is set here.
        rewardedInterstitialID = "ca-app-pub-3940256099942544/6978759866"
    }
    
    public init(interInterval: Int, adsEnabled: Bool, interEnabled: Bool, interID: String, appOpenEnabled: Bool , appOpenID: String, bannerEnabled: Bool, bannerID: String, appOpenInterval: Int, appOpenInterInterval: Int, interClickInterval: Int, rewardedEnabled: Bool, rewardedID: String, nativeID: String, nativeEnabled: Bool) {
        self.interInterval = interInterval
        self.adsEnabled = adsEnabled
        self.interEnabled = interEnabled
        self.interID = interID
        self.appOpenEnabled = appOpenEnabled
        self.appOpenID = appOpenID
        self.bannerEnabled = bannerEnabled
        self.bannerID = bannerID
        self.appOpenInterval = appOpenInterval
        self.appOpenInterInterval = appOpenInterInterval
        self.interClickInterval = interClickInterval
        self.rewardedEnabled = rewardedEnabled
        self.rewardedID = rewardedID
        self.nativeID = nativeID
        self.nativeEnabled = nativeEnabled
    }
}

// MARK: - VersionConfig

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

// MARK: - LocalizedText

/// Remote copy given either as one string (`"Update now"`) or per language
/// (`{"en": "Update now", "es": "Actualiza ahora"}`).
public struct LocalizedText: Codable, Equatable {
    /// Language code (as written in the payload) → text. A plain string is stored under `""`.
    public let values: [String: String]

    public init(_ text: String) { values = ["": text] }
    public init(_ values: [String: String]) { self.values = values }

    /// A flat Remote Config string: a JSON object is read as a language map, anything else
    /// as plain text. Returns nil for empty input.
    public init?(rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            self.init(map)
        } else {
            self.init(trimmed)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            values = ["": text]
        } else {
            values = try container.decode([String: String].self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if values.count == 1, let text = values[""] {
            try container.encode(text)
        } else {
            try container.encode(values)
        }
    }

    /// The text for the app's language: the preferred localization, then its base language
    /// (`pt-BR` → `pt`), then `en`, then any non-empty value. nil when every value is empty.
    public func resolved(preferredLocalizations: [String] = Bundle.main.preferredLocalizations) -> String? {
        var byKey: [String: String] = [:]
        for (key, text) in values {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            byKey[Self.normalize(key)] = text
        }
        guard !byKey.isEmpty else { return nil }
        if let plain = byKey[""] { return plain }

        var candidates: [String] = []
        if let preferred = preferredLocalizations.first.map(Self.normalize), !preferred.isEmpty {
            candidates.append(preferred)
            if let base = preferred.split(separator: "-").first.map(String.init), base != preferred {
                candidates.append(base)
            }
        }
        candidates.append("en")
        for key in candidates {
            if let text = byKey[key] { return text }
        }
        // Any value, picked deterministically.
        return byKey.keys.sorted().first.flatMap { byKey[$0] }
    }

    /// `pt_BR`, `PT-br` → `pt-br`.
    private static func normalize(_ code: String) -> String {
        code.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-").lowercased()
    }
}
