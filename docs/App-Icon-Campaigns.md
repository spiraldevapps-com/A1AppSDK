# App icon campaigns

`AppIconAdapter` shows a seasonal icon between two dates set in Remote Config, then puts the default icon back. iOS can only switch to icons already in the app, so Remote Config chooses among icons you shipped; a new icon needs an app update.

## 1. Add the icons to the app

1. In the asset catalog, add each icon as an **App Icon** set (not an Image set), for example `app_icon_christmas`.
2. In the app target's build settings, set **Include All App Icon Assets** to Yes, or list the names in **Alternate App Icon Sets**.
3. Ship that app version before the campaign starts.

## 2. Create the Remote Config parameter

| Field | Value |
|---|---|
| Name | `app_icon_config` (or your own, via `A1Configuration.appIconConfigKey`) |
| Data type | JSON |

```json
{
  "enable_icon": true,
  "enable_app_icon_section_in_setting": true,
  "icon_name": "app_icon_christmas",
  "start_date": "2026-12-20",
  "end_date": "2027-01-05"
}
```

## 3. What each key does in the app

| Key | Type | If missing or invalid | What it does |
|---|---|---|---|
| `enable_icon` | Bool | `false` | Turns the campaign on or off. `true`: the icon changes when today is inside the dates. `false`: no campaign runs, and an icon the SDK set goes back to the default the next time the user opens the app. Use it to end a campaign early. |
| `icon_name` | String | No campaign | The App Icon set to show, matched exactly (case-sensitive). If the app doesn't bundle it, the default icon stays and `a1sdk_app_icon_missing` is logged. |
| `start_date` | String, `yyyy-MM-dd` | No campaign | First day of the campaign, from 00:00 in the user's time zone. |
| `end_date` | String, `yyyy-MM-dd` | No campaign | Last day of the campaign, included until 23:59. On the first app open after it, the icon resets. An end date before the start date means no campaign. |
| `enable_app_icon_section_in_setting` | Bool | `false` | Only shows or hides the App Icon section in your Settings, through `isIconSectionEnabled`. It has no effect on the campaign. |

A bad value in one key never discards the others. Use only `yyyy-MM-dd`: `12-01-2027` is rejected rather than guessed.

## 4. Connect the app

Register the module. `A1SDK.standardModules()` already includes it; apps that list their modules add `AppIconAdapter()` after `AppUpdateAdapter()`.

After each Remote Config fetch, next to `version_config`, pass the payload so a new campaign applies in the same session. Without this call the module still reads the last activated values each time the app becomes active.

```swift
if let config: AppIconConfig = A1SDK.shared.module(RemoteConfigAdapter.self)?
    .decode(forKey: A1SDK.shared.configuration.appIconConfigKey) {
    A1SDK.shared.module(AppIconAdapter.self)?.apply(config)
}
```

## 5. The App Icon screen in Settings

```swift
let icons = A1SDK.shared.module(AppIconAdapter.self)
icons?.isIconSectionEnabled            // show the section (enable_app_icon_section_in_setting)
icons?.currentIcon                     // icon showing now; nil is the default
icons?.availableIcons                  // alternate icons the app bundles
icons?.setIcon("app_icon_dark") { error in /* nil on success */ }
icons?.setIcon(nil)                    // back to the default icon
```

Change the icon only with `setIcon`, never with `UIApplication.setAlternateIconName`: that is how the SDK knows the choice is the user's. Let the user pick the default icon even when a campaign icon is showing that your screen doesn't list.

## What users see

- The icon changes about a second after the app opens or returns to the foreground, never in the background. iOS shows its own "You have changed the icon" alert, once at the start and once at the end of a campaign.
- If the user doesn't open the app after `end_date`, the campaign icon stays on their Home Screen until they do.
- An icon the user picks in Settings is kept during and after every campaign. Picking the default during a campaign turns that campaign down; the next campaign still applies.
- The SDK waits while an update prompt is on screen.

## Common changes

| You want to | Set |
|---|---|
| Run a campaign | `enable_icon: true`, `icon_name`, both dates |
| End it early | `enable_icon: false` |
| Test on your devices only | The campaign value under a Remote Config condition for test devices |
| Hide the Settings section | `enable_app_icon_section_in_setting: false` |

## Events

The SDK logs these to every analytics tool the app has turned on. The app doesn't need to log anything.

| Event | When | Parameters |
|---|---|---|
| `a1sdk_app_icon_changed` | The SDK applied the campaign icon | `icon`, `start_date`, `end_date` |
| `a1sdk_app_icon_reset` | The SDK put the default icon back | `icon` (the icon removed), `reason` (below) |
| `a1sdk_app_icon_missing` | `icon_name` isn't one of the app's icons, so the default stays. Once per launch | `icon` |
| `a1sdk_app_icon_user_selected` | The user picked an icon through `setIcon` | `icon` (`default` for the default icon) |
| `a1sdk_app_icon_change_failed` | iOS refused a change. Reported as a non-fatal error with iOS's message | `icon`, `action`: `apply` (campaign start), `reset` (campaign end) or `user` (the user's pick) |

`reason` on `a1sdk_app_icon_reset`:

| Value | Meaning |
|---|---|
| `expired` | `end_date` has passed |
| `disabled` | `enable_icon` is `false` |
| `not_started` | `start_date` was moved later than today |
| `missing` | `icon_name` changed to an icon the app doesn't have |
| `invalid_dates` | A date is missing or not `yyyy-MM-dd`, or the end is before the start |
| `no_icon_name` | `icon_name` is empty |
| `no_config` | The `app_icon_config` parameter was removed |
| `declined` | The user turned this campaign down by picking the default icon |

**Firebase setup:** to see the parameters in Firebase reports, register `icon`, `reason` and `action` as event-scoped custom dimensions. Without them the events are still counted, and the parameters still reach BigQuery and AppMetrica.

API reference and App Review notes: section 13 of [`Integration-Guide.md`](Integration-Guide.md).
