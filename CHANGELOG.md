# Changelog

## 3.0.8

Vendor SDK updates, one new event, one renamed event and two new parameters on the network
event. No source change is needed in the apps, but read "Before shipping an app" below.

### Vendor SDKs

| SDK | From | To | Notes |
|---|---|---|---|
| Firebase | 13.2.0 | 13.3.0 | Fixes only: Messaging crashes, Auth, Crashlytics, Remote Config after a device restore. |
| Meta | 18.0.3 | 19.1.0 | 19.1.0 drops the arm64e slices that could stop apps launching on iOS 17–18 after an App Store update (facebook-ios-sdk #3997), which kept the SDK on 18.0.3. Package URL moved to `github.com/meta/facebook-ios-sdk`. Minimum iOS 15. |
| AppMetrica | 6.7.1 | 7.1.0 | Major version. Every API the SDK calls is unchanged. Minimum iOS 15; deprecated error aliases and AppMetricaIDSync removed. |
| Intercom | 19.12.0 | 19.14.1 | Fixes. 19.14.0 changes `loginUser` (below). |
| Google Mobile Ads | 11.2.0 | 13.13.0 | Swift names lost the `GAD` prefix; the SDK is updated. Banners now take the adaptive ad's height. |
| Google UMP | 2.6.0 (unpinned) | 3.1.0 | Now pinned. Google Mobile Ads accepts 1.1.0..<4.0.0, so apps could resolve UMP 3, whose renamed types (`ConsentInformation.shared`, `RequestParameters`, `ConsentForm`) broke `ConsentManager`. Apps that call UMP directly need the same renames. |

### Events

- **New: `clarity_configuration_successful`.** Logged once per launch after
  `ClaritySDK.initialize` succeeds. Not logged without a `clarityProjectID`; a failed start
  still logs `a1sdk_clarity_init_failed`.
- **Renamed: `a1sdk_adapty_integration_identifier_error` → `a1sdk_adapty_integration_identifier_err`.**
  The old name was 41 characters, so Firebase and Meta dropped it; it has no history to lose.
- **`a1sdk_network_status_changed` gains `user_state` and `network_type`.** Still off unless
  `A1Configuration.isNetworkStatusLoggingEnabled` is `true`.

  | Parameter | Values |
  |---|---|
  | `connected` | `yes`, `no` (unchanged) |
  | `expensive` | `yes`, `no` (unchanged) |
  | `user_state` | `Online`, `Offline` |
  | `network_type` | `Offline`, `WiFi`, `Cellular`, `Ethernet/VPN`, `Unknown` |

  It is now logged once at launch and on every change of network type (Wi-Fi to cellular
  included), not only when connectivity flips. `ReachabilityAdapter.observe(_:)` still fires
  on connectivity flips only.

### New API

- `A1NetworkType` (`.offline`, `.wifi`, `.cellular`, `.ethernet`, `.unknown`; `description`,
  `isOnline`)
- `ReachabilityAdapter.networkType`

### App icon campaigns

New module `AppIconAdapter`, registered in `standardModules()`. It reads the Remote Config key
`app_icon_config` (`A1Configuration.appIconConfigKey`), shows a bundled alternate icon between
`start_date` and `end_date` (`yyyy-MM-dd`, device time zone, both days included), and puts the
default icon back on the first launch after the end date. Without the payload it does nothing.

- An icon the app does not bundle leaves the default icon and logs `a1sdk_app_icon_missing`.
- The SDK resets only an icon it set. An icon the user picks through `setIcon` is kept during
  and after every campaign; Default during a campaign turns that campaign down.
- `enable_app_icon_section_in_setting` only drives `isIconSectionEnabled`, for the app's
  Settings.
- API: `AppIconConfig`, `apply(_:)`, `isIconSectionEnabled`, `currentIcon`,
  `availableIcons`, `setIcon(_:completion:)`, `refresh()`, `AppIconError`.
- Events: `a1sdk_app_icon_changed`, `a1sdk_app_icon_reset`, `a1sdk_app_icon_missing`,
  `a1sdk_app_icon_user_selected`, `a1sdk_app_icon_change_failed`.

Setup and App Review notes: section 13 of the Integration Guide.

### Before shipping an app

1. **Intercom login.** Since 19.14.0, `loginUser` for a different user without `logout` logs
   the previous user out. The SDK logs in an unidentified user first and upgrades to the
   identified user when sign-in resolves. On a fresh install, open a conversation before
   sign-in and check it is still there after.
2. **Meta data collection.** Meta 19 adds screen titles and AppLink URLs to events (from
   31 Oct 2026) and sends sampled app layout data. To opt out, set `FBSDKAutoLogMetaDataEnabled`
   and `FBSDKAutoLogProductImprovementEnabled` to `false` in Info.plist. Review the App Store
   privacy details either way.
3. **`AdSupport`.** Meta 19 no longer imports `AdSupport` for you. App files that use
   `ASIdentifierManager` need their own `import AdSupport`.
4. **Network event.** An app that still runs its own reachability helper logging
   `event_app_network_state_change` should not also turn on `isNetworkStatusLoggingEnabled`,
   or every change is logged twice.
5. **App icon.** An app that already changes its icon with `setAlternateIconName` must call
   `AppIconAdapter.setIcon` instead, or a campaign can replace the user's choice.

### Known deprecation

`Messaging.token(completion:)` and `messaging(_:didReceiveRegistrationToken:)` are deprecated
in Firebase 13.3 in favour of `register(completion:)`, which identifies the device by its
Firebase Installation ID instead of an FCM token. Not migrated: it changes what the push
backend stores. `MessagingAdapter.currentToken(completion:)` behaves as before.

## 3.0.7

Replaces deprecated vendor APIs. No behaviour change.

- Intercom: `setDeviceToken(_:completion:)`. On failure the cached token is cleared so it is
  retried, and `a1sdk_intercom_push_token_error` is reported as before.
- Clarity: the user id is set with `ClaritySDK.setCustomUserId` after a successful
  `initialize`, instead of the deprecated `ClarityConfig` `userId`.
- `TrackingViewModel`: `ATTrackingManager.trackingAuthorizationStatus == .authorized` replaces
  `isAdvertisingTrackingEnabled`.

## 3.0.6

Force / optional app update (Firebase Remote Config version gate). Apps that send only
`minVersion` / `stableVersion` keep today's behaviour, except that the force prompt is now
harder to escape (below).

The SDK still never fetches, activates or configures Firebase Remote Config for this feature.
The host fetches (expiration 0, every launch), and after every fetch — and with the last
activated values when a fetch fails — decodes `version_config` and calls
`AppUpdateAdapter.apply(_:appStoreURL:)`.

### New `version_config` fields (all optional)

| Field | Type | Missing / empty |
|---|---|---|
| `forceEnabled` | Bool | `true`. `false` never shows the force prompt; the optional prompt still follows `stableVersion`. |
| `forceTitle`, `forceMessage` | String or `{"<lang>": String}` | SDK copy (`FORCE_TITLE`, `FORCE_MESSAGE`) |
| `optionalTitle`, `optionalMessage` | String or `{"<lang>": String}` | SDK copy (`OPTIONAL_TITLE`, `OPTIONAL_MESSAGE`) |
| `appStoreURL` | String (`https` URL) | the app's URL: `apply(_:appStoreURL:)`, else `A1Configuration.appStoreURL` |

"Update Now" opens the Remote Config `appStoreURL` when the payload has a valid one, so the
URL can be managed in Firebase with no app change. An invalid value is ignored, and the app's
own URL is used instead.

Language pick: `Bundle.main.preferredLocalizations.first`, then its base language
(`pt-BR` → `pt`), then `en`, then any value. A malformed field falls back to its default
instead of failing the whole payload; a missing `minVersion` / `stableVersion` now decodes
as `""` (no prompt) instead of failing.

```json
{
  "minVersion": "1.0.47",
  "stableVersion": "1.0.47",
  "forceEnabled": true,
  "forceTitle":   { "en": "Update required" },
  "forceMessage": { "en": "This version has a problem that is fixed in the latest update. Please update to continue." },
  "appStoreURL":  "https://apps.apple.com/app/id1234567890"
}
```

### Behaviour

- **Checked as soon as a payload arrives.** `apply` shows the force prompt right away (or
  removes one the new payload no longer requires) — on splash, onboarding or paywall too, with
  no `checkForUpdate()` call. The optional prompt still waits for `checkForUpdate()`.
- **Launch block.** At the end of `configure`, a cached payload that blocks the installed
  version shows the prompt as soon as a window scene exists (retried on scene activation and
  `applicationDidBecomeActive`).
- **Non-dismissible.** "Update Now" opens the App Store and puts the alert straight back on the
  next run-loop turn, whether or not the store opened (empty or bad URL included).
- **Always on top.** The force alert lives in its own `UIWindow` (`windowLevel = .alert + 1`) in
  the foreground scene, above any paywall, sheet or other alert. The window is removed only when
  the force condition is gone (`apply` with a lower `minVersion`, an empty one, or
  `forceEnabled: false`).
- Optional prompt unchanged: once per session, Maybe Later / Update Now, never while the force
  prompt shows.

### New API

- `VersionConfig.forceEnabled`, `.forceTitle`, `.forceMessage`, `.optionalTitle`, `.optionalMessage`
- `VersionConfig.appStoreURL`
- `VersionConfig.init(forceEnabled:minVersion:stableVersion:forceTitle:forceMessage:optionalTitle:optionalMessage:appStoreURL:)`
- `VersionConfig.init(minimumVersion:forceMessage:forceEnabled:stableVersion:appStoreURL:)` and
  `AppUpdateAdapter.applyFlat(minimumVersion:forceMessage:forceEnabled:stableVersion:appStoreURL:)`
  for apps with three flat parameters (`ios_minimum_version`, `force_update_message` as text or a
  JSON language map, `force_update_enabled`).
- `VersionConfig.requiresForceUpdate(appVersion:)`, `.offersOptionalUpdate(appVersion:)`
- `LocalizedText` (string or language map, `resolved(preferredLocalizations:)`)
- `AppUpdateAdapter.checkForceUpdate()`; `AppUpdate.isForcePromptShowing`,
  `.isForceUpdateRequired`, `.refreshForcePrompt()`

### Events

| Event | When |
|---|---|
| `event_force_update_pop_up_loaded` | A payload blocks the installed version and the force prompt starts showing |
| `event_force_update_pop_up_shown` | Force prompt on screen: once per appearance, not for the re-present after "Update Now" |
| `event_force_update_now_clicked` | Each "Update Now" tap on the force prompt |
| `event_optional_update_pop_up_loaded` | `stableVersion` is above the installed version and no force update is due |
| `event_optional_update_pop_up_shown` | Optional prompt on screen, at most once per session |
| `event_optional_update_now_clicked` | "Update Now" on the optional prompt |
| `event_optional_update_later_clicked` | "Maybe Later" on the optional prompt |

All names fit Firebase Analytics' 40-character limit. The `AppUpdateKey` cases were renamed to
match (the 3.0.5 `..._home_...` names are gone).

### Manual checks (need a running app with a scene)

1. `minVersion` above the installed version → alert on launch, over a presented sheet / other alert.
2. "Update Now" → store opens; back in the app the alert is already there. Same with an empty URL.
3. Force-quit, relaunch offline → alert from the cached values.
4. Change `minVersion` below the installed version (or `forceEnabled: false`), fetch, `apply` → alert goes.
5. A Remote Config condition (app version, test device) serving a blocking value to some users → only they see it.
