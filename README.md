# A1AppSDK

A Swift package that owns the third-party frameworks the A1 apps share: Firebase, Meta, AppMetrica, Clarity, Adapty, AdMob and UMP consent, Intercom, StoreKit 2, Apple Search Ads attribution, App Tracking Transparency, reachability, the rating prompt and the update prompt. An app supplies its keys, registers the modules it wants, and calls `A1SDK.shared`. All vendor setup, ordering and re-identification happen inside the package.

Version 3.0.8. iOS 15 and later. Swift tools 5.10. Release notes in `CHANGELOG.md`.

## Documentation

- `docs/Integration-Guide.md`: setup, the configuration reference, every public method with its signature and a usage snippet, migration from 1.0.x and troubleshooting.
- `docs/App-Update.md`: force and optional update prompts from Remote Config: setup, what each `version_config` key does, alert text and what users see.
- `docs/App-Icon-Campaigns.md`: seasonal app icons from Remote Config: setup, what each `app_icon_config` key does, the Settings screen and what users see.
- `docs/Architecture.md`: how the SDK is structured, what each of the nineteen modules does, and the mechanisms they share.

## Quick start

```swift
import A1AppSDK

// AppDelegate, application(_:didFinishLaunchingWithOptions:)
A1SDK.shared.register(A1SDK.standardModules())

A1SDK.shared.configure(with: A1Configuration(
    appMetricaAPIKey: "<YOUR_APPMETRICA_KEY>",
    clarityProjectID: "<YOUR_CLARITY_PROJECT_ID>",
    subscriptionAPIKey: "<YOUR_ADAPTY_KEY>",
    prefetchedPlacements: [A1Placement("<YOUR_PLACEMENT_ID>")],
    support: .init(apiKey: "<YOUR_INTERCOM_API_KEY>", appID: "<YOUR_INTERCOM_APP_ID>"),
    isNetworkStatusLoggingEnabled: true,   // logs a1sdk_network_status_changed; off by default
    initialEntitlement: MyAppDefaults.isPro,
    appStoreURL: "https://apps.apple.com/app/id<YOUR_APP_STORE_ID>"
))

A1SDK.shared.application(application, didFinishLaunchingWithOptions: launchOptions)
```

Forward the remaining UIKit callbacks: `didRegisterForRemoteNotifications(deviceToken:)` from the AppDelegate, and `applicationDidBecomeActive(_:)` and `application(_:open:options:)` from the SceneDelegate in a scene-based app. The Integration Guide shows the complete wiring.

Two rules every integrator needs:

- Every `observe` call returns an `A1ObservationToken` that cancels the subscription when it is released. Store it in a property.
- On a first launch the user id is empty until anonymous sign-in resolves. The SDK re-identifies every vendor itself when the id arrives; app code observes `A1SDK.shared.identity` rather than reading it once.


## App update (force / optional)

Remote Config key `version_config` blocks versions below `minVersion` with an update alert, and offers versions below `stableVersion` an optional update once per session. The app passes the payload after every fetch; the SDK never fetches.

```json
{
  "minVersion": "1.0.47",
  "stableVersion": "1.0.50",
  "forceEnabled": true,
  "appStoreURL": "https://apps.apple.com/app/id1234567890"
}
```

Setup, what each key does, alert text in several languages and what users see: [`docs/App-Update.md`](docs/App-Update.md).

## App icon campaigns

Remote Config key `app_icon_config` shows a seasonal icon bundled in the app between two dates, then puts the default icon back. The user's own pick in Settings always wins.

```json
{
  "enable_icon": true,
  "enable_app_icon_section_in_setting": true,
  "icon_name": "app_icon_christmas",
  "start_date": "2026-12-20",
  "end_date": "2027-01-05"
}
```

Setup, what each key does, the Settings screen and testing: [`docs/App-Icon-Campaigns.md`](docs/App-Icon-Campaigns.md).
