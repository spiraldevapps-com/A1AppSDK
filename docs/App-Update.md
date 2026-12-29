# App update prompts

`AppUpdateAdapter` shows two kinds of update alert, driven by Remote Config:

- **Force update:** a blocking alert for versions below `minVersion`. The user can't use the app until they update.
- **Optional update:** an alert for versions below `stableVersion`, with "Maybe Later". Shown at most once per session.

The app fetches Remote Config; the SDK never fetches for this. API reference: section 12 of [`Integration-Guide.md`](Integration-Guide.md).

## 1. Create the Remote Config parameter

| Field | Value |
|---|---|
| Name | `version_config` (or your own, via `A1Configuration.versionConfigKey`) |
| Data type | JSON |
| Description | `Update prompts for A1AppSDK AppUpdateAdapter. Below minVersion: blocking update alert (forceEnabled turns it off). Below stableVersion: optional alert once per session. Optional titles, messages per language, and appStoreURL.` |

```json
{
  "minVersion": "1.0.47",
  "stableVersion": "1.0.50",
  "forceEnabled": true,
  "forceTitle":   { "en": "Update required", "es": "Actualización necesaria" },
  "forceMessage": { "en": "This version has a problem that is fixed in the latest update. Please update to continue." },
  "optionalTitle":   "New version available",
  "optionalMessage": "Update to get the latest features and fixes.",
  "appStoreURL":  "https://apps.apple.com/app/id1234567890"
}
```

Only `minVersion` and `stableVersion` are needed; every other key is optional.

## 2. What each key does in the app

The SDK compares each version with the app's version (`CFBundleShortVersionString`, the "Version" field in Xcode).

| Key | Type | If missing or invalid | What it does |
|---|---|---|---|
| `minVersion` | String | No force prompt | Users on a lower version get the blocking alert. Users on this version or higher see nothing. |
| `stableVersion` | String | No optional prompt | Users on a lower version (and not blocked by `minVersion`) get the optional alert, once per session. |
| `forceEnabled` | Bool | `true` | Kill switch for the force prompt. `false`: nobody is blocked, whatever `minVersion` says, and a force alert already on screen goes away. The optional prompt still follows `stableVersion`. |
| `forceTitle`, `forceMessage` | String or language map | The SDK's default text | Title and message of the force alert. |
| `optionalTitle`, `optionalMessage` | String or language map | The SDK's default text | Title and message of the optional alert. |
| `appStoreURL` | String, `https` URL | The app's own URL | Where "Update Now" goes. An invalid value is ignored, so a typo can't leave a button that opens nothing. |

A bad value in one key never discards the others.

**Comparing versions.** Numbers are compared part by part, so `1.0.10` is higher than `1.0.9`. Write versions with the same number of parts as the app's version: `minVersion` `1.1.0` blocks an app whose version is `1.1`.

**Text in several languages.** A text key takes a plain string, used for every language, or a map such as `{ "en": "…", "es": "…", "pt-BR": "…" }`. The SDK picks the user's app language, then its base language (`pt-BR` → `pt`), then `en`, then any value.

## 3. Connect the app

Register the module. `A1SDK.standardModules()` already includes it; apps that list their modules add `AppUpdateAdapter()` after `RemoteConfigAdapter()`.

**After every Remote Config fetch**, and with the last activated values when a fetch fails, pass the payload. This shows or removes the force alert straight away, on any screen. Calling it on a failed fetch means going offline can't skip a forced update.

```swift
if let version: VersionConfig = A1SDK.shared.module(RemoteConfigAdapter.self)?
    .decode(forKey: A1SDK.shared.configuration.versionConfigKey) {
    A1SDK.shared.module(AppUpdateAdapter.self)?.apply(version, appStoreURL: "https://apps.apple.com/app/id1234567890")
}
```

**On the home screen**, show the optional alert when it's due. Call it after a short delay, when nothing else is presented, so it doesn't collide with a paywall, the rating sheet or an ad:

```swift
A1SDK.shared.module(AppUpdateAdapter.self)?.checkForUpdate()
```

Before showing your own alerts, you can check that no update alert is on screen:

```swift
guard A1SDK.shared.module(AppUpdateAdapter.self)?.isPromptShowing != true else { return }
```

**App Store URL.** Set `A1Configuration.appStoreURL` or pass it to `apply`. Without any URL, "Update Now" opens nothing and the SDK reports `a1sdk_app_update_configuration_error`.

## 4. Default text

Without the text keys, the alerts use these localization keys. Each has an English default; override them in the app's `Localizable.strings`:

`FORCE_TITLE`, `FORCE_MESSAGE`, `OPTIONAL_TITLE`, `OPTIONAL_MESSAGE`, `UPDATE_NOW`, `MAYBE_LATER`.

## What users see

**Force update**
- The alert sits in its own window above everything else in the app, with one button: "Update Now".
- "Update Now" opens the App Store, and the alert comes straight back. The app stays blocked until the user installs a version at or above `minVersion`.
- If the last payload blocked the app, the alert shows at the next launch before any fetch, even offline.
- When a new payload no longer blocks the version (you lowered `minVersion` or set `forceEnabled` to `false`), the alert goes away without a restart.

**Optional update**
- Two buttons: "Update Now" opens the App Store; "Maybe Later" closes the alert.
- Shown at most once per session, and never while the force alert is showing.

## Common changes

| You want to | Set |
|---|---|
| Block versions with a serious bug | `minVersion` to the first fixed version |
| Suggest the latest version | `stableVersion` to the latest version |
| Turn off blocking at once | `forceEnabled: false` |
| Change the alert text | `forceTitle` / `forceMessage` / `optionalTitle` / `optionalMessage` |
| Test on your devices only | The new value under a Remote Config condition for test devices |
| Stop all prompts | Empty `minVersion` and `stableVersion`, or delete the parameter and pass `VersionConfig()` |

Release the new version in the App Store **before** raising `minVersion` to it, and wait until it's available in every country. Otherwise users are blocked with nothing to update to.

## Apps with three flat parameters

Apps that keep `ios_minimum_version` (String), `force_update_message` (String) and `force_update_enabled` (Boolean) instead of `version_config` call `applyFlat`. The behaviour is the same.

```swift
let rc = RemoteConfig.remoteConfig()
let enabled = rc["force_update_enabled"]
A1SDK.shared.module(AppUpdateAdapter.self)?.applyFlat(
    minimumVersion: rc["ios_minimum_version"].stringValue,
    forceMessage: rc["force_update_message"].stringValue,
    // An unset parameter reads as false; nil means "enabled".
    forceEnabled: enabled.source == .static ? nil : enabled.boolValue)
```

## Events

| Event | When |
|---|---|
| `event_force_update_pop_up_loaded` | The force alert is about to show |
| `event_force_update_pop_up_shown` | The force alert is on screen |
| `event_force_update_now_clicked` | "Update Now" on the force alert |
| `event_optional_update_pop_up_loaded` | The optional alert is about to show |
| `event_optional_update_pop_up_shown` | The optional alert is on screen |
| `event_optional_update_now_clicked` | "Update Now" on the optional alert |
| `event_optional_update_later_clicked` | "Maybe Later" on the optional alert |
| `a1sdk_app_update_configuration_error` | A prompt is due but there is no App Store URL (non-fatal, once per launch) |
