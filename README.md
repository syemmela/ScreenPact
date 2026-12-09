# ScreenPact

Friends hold each other accountable for phone usage, using Apple's Screen Time APIs (FamilyControls / ManagedSettings / DeviceActivity) plus Firebase for accounts, friend graphs, and push notifications.

Rename later: the bundle ID prefix (`com.prakrittech.screenpact`) and App Group (`group.com.prakrittech.screenpact`) are centralized in `project.yml` — change them there and re-run `xcodegen generate`.

## Project layout

```
ScreenPact/                        Main app (SwiftUI, MVVM)
  Sources/App/                     App entry, AppDelegate (Firebase/APNs/BGTask setup), RootView
  Sources/Models/                  Firestore-facing Codable models
  Sources/Services/                ScreenTimeService (real) / MockScreenTimeService (Simulator),
                                    FirestoreService, SyncService, AppGroupStore (Shared/)
  Sources/ViewModels/              One per screen area: Limits, Friends, FriendProgress, Auth, UnlockRequests
  Sources/Views/                   Onboarding, MyLimits, Friends, FriendDetail, UnlockRequests

Shared/                            Compiled into the app AND every extension: AppGroupStore,
                                    AppGroupModels (TrackedGroup, ProgressStep, UnlockRequestDraft)

DeviceActivityMonitorExtension/    Applies/clears shields at usage thresholds, resets at midnight
ShieldConfigurationExtension/      Custom block screen + "Request time from a friend" button
ShieldActionExtension/             Handles that button — queues a request in the App Group
DeviceActivityReportExtension/     Renders my own usage chart (stays inside Apple's privacy sandbox)

CloudFunctions/                    Firebase Cloud Functions (TypeScript) — push notifications only
firestore/firestore.rules          Security rules
project.yml                        xcodegen spec — regenerate the .xcodeproj with `xcodegen generate`
```

The `.xcodeproj` itself is generated, not checked in. Install xcodegen (`brew install xcodegen`) and run `xcodegen generate` after cloning or after editing `project.yml`.

## Architecture notes (why it's shaped this way)

- **Tokens never leave the device.** `ApplicationToken`/`CategoryToken` are opaque and device-specific, so a friend can never pick apps on your phone. You sort your own apps into named groups (e.g. "Social") on your device; Firestore only ever sees the group *name* and *minute limit* (`groups/{uid}/items/{groupId}`), never the underlying selection.
- **Progress is coarse by design.** Raw usage data can't leave the `DeviceActivityReport` extension's privacy sandbox. Instead, `DeviceActivityMonitorExtension` schedules threshold events every 15 minutes (15/30/45/.../limit) per group. Each threshold write goes to the shared App Group; the main app uploads that coarse step (`progress/{uid}/daily/{date}`) to Firestore. Friends see "45+ min" steps, never exact minutes.
- **Extensions stay thin.** They only touch `ManagedSettingsStore` and the App Group (`UserDefaults(suiteName:)`). All Firestore/network work happens in the main app, triggered by: app foreground, a `BGAppRefreshTask` every ~15 min, and Firestore snapshot listeners while foregrounded.
- **Remote limit changes need the device to notice.** When a friend with "set" permission changes `groups/{uid}/items/{groupId}.dailyLimitMinutes`, `LimitsViewModel` has a live Firestore listener that reconciles it into the local `TrackedGroup` (keeping the local app-token selection untouched) and reschedules `DeviceActivityCenter`. A Cloud Function (`onGroupChangedByFriend`) also sends a silent + visible push so the owner's app wakes up in the background and picks up the change even when not foregrounded.
- **Unlock requests ("+15 min")**: tapping the shield's secondary button writes a draft to the App Group (extensions can't do networking). The main app drains that queue into `unlockRequests/{fromUid}/requests/{id}` once you pick which friend to ask. When they approve, `LimitsViewModel` clears the shield and gives that one group a one-time higher effective limit for the rest of the day (not persisted — it heals back to the normal limit the next time the app is foregrounded).

## Xcode setup

1. `brew install xcodegen` (if you don't have it), then from the repo root: `xcodegen generate`.
2. Open `ScreenPact.xcodeproj`.
3. For every target (ScreenPact + the 4 extensions): **Signing & Capabilities** → set your Team. `CODE_SIGN_STYLE` is Automatic, so Xcode should provision them once a team is set.
4. Confirm the **App Groups** capability shows `group.com.prakrittech.screenpact` checked for all 5 targets (xcodegen writes this from `project.yml`; if Xcode's UI doesn't reflect it, toggle the capability off/on once with your team selected so Xcode registers the group in your developer account).
5. Confirm **Family Controls** capability is present on the main app target (also written by xcodegen).

## Firebase setup

1. Create a Firebase project at console.firebase.google.com.
2. Add an iOS app with bundle ID `com.prakrittech.screenpact`.
3. Download `GoogleService-Info.plist` and place it at `ScreenPact/Resources/GoogleService-Info.plist` (gitignored — never commit it).
4. Enable **Authentication → Sign in with Apple**.
5. Enable **Firestore** (production mode) and **Cloud Messaging**.
6. Deploy security rules: `firebase deploy --only firestore:rules` (requires `firebase-tools`: `npm install -g firebase-tools`, then `firebase use <your-project-id>`).
7. Deploy Cloud Functions: `cd CloudFunctions && npm install && cd .. && firebase deploy --only functions`.
8. In Apple Developer, under **Certificates, Identifiers & Profiles → Keys**, create an APNs key and upload it to Firebase Console → Project Settings → Cloud Messaging, so Firebase can relay pushes to APNs.
9. If Firestore complains about a missing index for the `requests` collection-group query (`onDocumentCreated`/incoming unlock requests), follow the console link it prints — that's the only query in this schema likely to need one.

## Family Controls entitlement (read before you ship)

The Family Controls capability works for **development on a real device** with just your personal team — no extra approval needed to test.

**App Store distribution is different**: Apple gates the `com.apple.developer.family-controls` entitlement behind a manual request. Submit the request at the [Family Controls entitlement request form](https://developer.apple.com/contact/request/family-controls-distribution) well before you plan to ship — approval isn't instant. Without it, App Store builds will have the capability silently stripped and `AuthorizationCenter.requestAuthorization` will fail.

## Testing

- **Screen Time APIs (FamilyControls/ManagedSettings/DeviceActivity) do not work in the Simulator** — there's no Screen Time daemon. `ScreenTimeServiceFactory.make()` returns `MockScreenTimeService` automatically when `#if targetEnvironment(simulator)`, which fakes authorization and generates random progress so you can build and test the account/friends/progress-sharing/unlock-request UI entirely in the Simulator.
- For the real shielding flow (FamilyActivityPicker, actual shields, the ShieldConfiguration/ShieldAction extensions), you need a physical device signed into iCloud with Screen Time available, and your Apple ID added as a test device in your developer team.
- To test "friend sets my limit" and unlock requests end-to-end, run the app under two different Apple IDs (two devices, or a device + Simulator for the non-Screen-Time side of the interaction, e.g. approving an unlock request doesn't require Screen Time APIs at all — only the requester's device does).

## Known limitations (intentional, noted in code with `ponytail:` comments)

- Streaks (`progress/{uid}/daily/{date}.streak`) are provisional until the day ends — a late limit hit can still drop a streak to 0 on the next sync. There's no server-side midnight finalize job; exact historical streaks would need one.
- A friend-approved unlock request bumps that group's effective limit for the rest of the day without persisting the bump — the schedule heals back to the normal limit the next time the app is foregrounded, not automatically at midnight server-side. If the app is never reopened the next day, the bump could linger until it is.
