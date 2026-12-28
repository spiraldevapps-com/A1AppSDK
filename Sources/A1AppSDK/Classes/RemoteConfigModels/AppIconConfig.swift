//
//  AppIconConfig.swift
//  A1AppSDK
//
//  The `app_icon_config` Remote Config payload for `AppIconAdapter`.
//

import Foundation

/// The `app_icon_config` payload (`A1Configuration.appIconConfigKey`) for `AppIconAdapter`.
///
/// ```json
/// {
///   "enable_icon": true,
///   "enable_app_icon_section_in_setting": true,
///   "icon_name": "app_icon_christmas",
///   "start_date": "2026-12-12",
///   "end_date": "2027-01-12"
/// }
/// ```
///
/// - `enable_icon`: turns the campaign icon on or off. Off resets the icon the SDK set.
/// - `enable_app_icon_section_in_setting`: only shows or hides the App Icon section in the
///   app's Settings. The SDK passes it through and does nothing else with it.
/// - `icon_name`: an alternate icon set in the app's asset catalog, matched exactly
///   (case-sensitive). An icon the app does not bundle leaves the default icon in place.
/// - `start_date` / `end_date`: `yyyy-MM-dd`, read in the device's time zone. The campaign
///   runs from the start of `start_date` to the end of `end_date`.
///
/// Every field decodes on its own: a bad value is treated as missing and never discards the
/// rest of the payload. A missing or unreadable date means no campaign.
public struct AppIconConfig: Codable, Equatable {
    public let isIconEnabled: Bool
    public let isSettingSectionEnabled: Bool
    public let iconName: String?
    /// `yyyy-MM-dd`, as sent. Turned into a time window by `window(in:)`.
    public let startDate: String?
    public let endDate: String?

    enum CodingKeys: String, CodingKey {
        case isIconEnabled = "enable_icon"
        case isSettingSectionEnabled = "enable_app_icon_section_in_setting"
        case iconName = "icon_name"
        case startDate = "start_date"
        case endDate = "end_date"
    }

    public init(isIconEnabled: Bool = false,
                isSettingSectionEnabled: Bool = false,
                iconName: String? = nil,
                startDate: String? = nil,
                endDate: String? = nil) {
        self.isIconEnabled = isIconEnabled
        self.isSettingSectionEnabled = isSettingSectionEnabled
        self.iconName = Self.trimmed(iconName)
        self.startDate = Self.trimmed(startDate)
        self.endDate = Self.trimmed(endDate)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isIconEnabled: (try? container.decodeIfPresent(Bool.self, forKey: .isIconEnabled)) ?? false,
            isSettingSectionEnabled: (try? container.decodeIfPresent(Bool.self, forKey: .isSettingSectionEnabled)) ?? false,
            iconName: (try? container.decodeIfPresent(String.self, forKey: .iconName)) ?? nil,
            startDate: (try? container.decodeIfPresent(String.self, forKey: .startDate)) ?? nil,
            endDate: (try? container.decodeIfPresent(String.self, forKey: .endDate)) ?? nil
        )
    }

    /// The campaign as a time window in `calendar`'s time zone: the start of `start_date` to
    /// the start of the day after `end_date`. Nil when a date is missing or unreadable, or
    /// when the end date is before the start date.
    public func window(in calendar: Calendar = .current) -> DateInterval? {
        guard let startDate, let endDate,
              let first = Self.day(startDate, in: calendar),
              let last = Self.day(endDate, in: calendar),
              let end = calendar.date(byAdding: .day, value: 1, to: last),
              first < end else { return nil }
        return DateInterval(start: first, end: end)
    }

    /// The start of a `yyyy-MM-dd` day. Parsed field by field so the user's locale and
    /// calendar setting (Buddhist, Japanese) cannot change the meaning.
    static func day(_ text: String, in calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let components = DateComponents(year: year, month: month, day: day)
        // Rejects 2027-02-30 rather than rolling it over to March.
        guard components.isValidDate(in: gregorian) else { return nil }
        return gregorian.date(from: components)
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
