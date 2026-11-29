# Changelog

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
