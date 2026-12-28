//
//  AppIconScheduler.swift
//  A1AppSDK
//
//  Decides which icon the app should show. Pure: no UIKit, no storage, no clock of its own,
//  so every case can be checked with plain values.
//

import Foundation

/// Why the campaign icon is not wanted right now. Sent as the `reason` of `a1sdk_app_icon_reset`.
enum AppIconInactiveReason: String, Error, Equatable {
    case noConfig = "no_config"
    case disabled
    case noIconName = "no_icon_name"
    case invalidDates = "invalid_dates"
    case notStarted = "not_started"
    case expired
    /// The user picked Default while this campaign was running.
    case declined
    /// `icon_name` is not one of the app's bundled alternate icons.
    case missing
}

/// What the adapter should do.
enum AppIconAction: Equatable {
    /// Leave the icon as it is.
    case keep
    /// Show the campaign icon.
    case apply(String)
    /// Put back the default icon the SDK replaced.
    case reset(AppIconInactiveReason)
}

/// Everything the decision depends on.
struct AppIconState: Equatable {
    var config: AppIconConfig?
    var now: Date
    var calendar: Calendar = .current
    /// Alternate icon names the app bundles (Info.plist `CFBundleAlternateIcons`).
    var bundledIcons: Set<String>
    /// `UIApplication.alternateIconName`: nil is the default icon.
    var currentIcon: String?
    /// The icon the SDK itself last set, if it is still showing.
    var sdkAppliedIcon: String?
    /// The user picked an icon other than Default in the app's Settings. Their icon is kept,
    /// during and after any campaign.
    var userHasChosenIcon: Bool
    /// `campaignID` of a campaign the user turned down by picking Default while it ran.
    var declinedCampaignID: String?
}

enum AppIconScheduler {

    /// The icon wanted now, or why the default icon is wanted instead.
    static func campaignIcon(for state: AppIconState) -> Result<String, AppIconInactiveReason> {
        guard let config = state.config else { return .failure(.noConfig) }
        guard config.isIconEnabled else { return .failure(.disabled) }
        guard let iconName = config.iconName else { return .failure(.noIconName) }
        guard let window = config.window(in: state.calendar) else { return .failure(.invalidDates) }
        if state.now < window.start { return .failure(.notStarted) }
        if state.now >= window.end { return .failure(.expired) }
        if let declined = state.declinedCampaignID, declined == campaignID(for: config) {
            return .failure(.declined)
        }
        guard state.bundledIcons.contains(iconName) else { return .failure(.missing) }
        return .success(iconName)
    }

    static func action(for state: AppIconState) -> AppIconAction {
        // The user's own icon always wins.
        if state.userHasChosenIcon { return .keep }

        switch campaignIcon(for: state) {
        case .success(let iconName):
            if state.currentIcon == iconName { return .keep }
            // A non-default icon the SDK did not set was set by the app itself: treat it as
            // the user's and leave it.
            if let current = state.currentIcon, current != state.sdkAppliedIcon { return .keep }
            return .apply(iconName)

        case .failure(let reason):
            // Only undo the SDK's own change; the default icon needs nothing.
            guard let current = state.currentIcon, current == state.sdkAppliedIcon else { return .keep }
            return .reset(reason)
        }
    }

    /// Identifies one campaign, so turning it down does not also turn down the next one.
    static func campaignID(for config: AppIconConfig) -> String {
        [config.iconName ?? "", config.startDate ?? "", config.endDate ?? ""].joined(separator: "|")
    }
}
