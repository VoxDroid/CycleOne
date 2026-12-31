# CycleOne — Project Overview
> A privacy-first, one-time-purchase iOS period & cycle tracker.
> No subscriptions. No cloud. No account. Your data stays on your phone — forever.

---

## Table of Contents

1. [Project Identity](#1-project-identity)
2. [Market Opportunity](#2-market-opportunity)
3. [Product Philosophy](#3-product-philosophy)
4. [Tech Stack](#4-tech-stack)
5. [System Architecture](#5-system-architecture)
6. [Project Structure](#6-project-structure)
7. [Data Model](#7-data-model)
8. [Screens](#8-screens)
9. [Look](#9-look)
10. [Estimates](#10-estimates)
11. [Languages](#11-languages)
12. [Development](#12-development)
13. [Tests](#13-tests)
14. [CI](#14-ci)
15. [App Store Submission Checklist](#15-app-store-submission-checklist)
16. [Roadmap](#16-roadmap)

---

## 1. Project Identity

| Field | Value |
|---|---|
| App Name | CycleOne |
| Bundle ID | `drei.CycleOne` |
| Platform | iOS 17.0+ |
| Language | Swift |
| UI Framework | SwiftUI |
| Persistence | Core Data (on-device only) |
| Monetization | One-time purchase — $2.99 USD |
| Backend | None |
| Account required | No |
| Analytics/Tracking | None |
| Third-party SDKs | None |

---

## 2. Market Opportunity

The cycle-tracking app market is dominated by subscription-gated apps that have created a large, vocal base of frustrated users.

- **Flo** — $275M revenue in 2025, 77M active users, $39.99/year or $11.49/month
- **Clue** — subscription-gated premium features
- **Natural Cycles** — $99.99/year FDA-cleared app

The common complaint across all competitors is the same: *"Why am I paying every month just to see my own data?"*

Post-Roe v. Wade privacy concerns created a second wave of users abandoning cloud-connected period trackers. Users do not want their cycle data synced to remote servers or used for ad targeting.

**CycleOne's positioning is surgical:**
- No subscription — ever
- No cloud — ever
- No account — ever
- $2.99 once, use forever

This is not a feature gap. It is a trust gap. You are filling it.

---

## 3. Product Philosophy

### Three Rules That Cannot Be Broken

1. **Data never leaves the device.** No network calls. No analytics. No crash reporting SDKs that phone home. The app has no entitlement for network access in production.
2. **No dark patterns.** No "remind me to upgrade" alerts. No locked screens. No fake loading spinners. The app opens and works immediately.
3. **Scope discipline.** Every feature request gets evaluated against one question: *does this help someone track their cycle?* If the answer is no, it doesn't ship in the MVP.

### What CycleOne Is

A focused, beautiful tool for logging menstrual cycles, predicting future cycles, estimating ovulation windows, and logging daily symptoms, all stored locally on the user's iPhone.

### What CycleOne Is Not

- A fertility monitor (that requires medical device certification)
- A health advice platform
- A social app
- A subscription business

---

## 4. Tech Stack

| Layer | Technology |
|---|---|
| Language | Swift, built with Xcode 26 |
| UI | SwiftUI and Swift Charts |
| Persistence | Core Data, one SQLite file on the phone |
| Widgets | WidgetKit |
| Siri and Shortcuts | App Intents |
| Reminders | UserNotifications, local only |
| Lock | LocalAuthentication |
| Backups | CryptoKit (AES-GCM) and CommonCrypto (PBKDF2) |
| Tests | XCTest, unit and UI |
| Lint and format | SwiftLint and SwiftFormat |
| CI | GitHub Actions |

There are no third-party packages, and that's on purpose: nothing to audit, nothing to break after an Xcode update.

---

## 5. System Architecture

There are two targets. The app does all the work. The widget draws what the app left for it.

```
Views ──────► CycleStore ──────► LogRepository ──► Core Data (SQLite)
                  │
                  ├──► CycleEngine          cycles, averages, estimates
                  ├──► ReminderPlanner  ──► NotificationService ──► iOS
                  └──► WidgetSnapshot   ──► App Group storage  ──► widget
```

- **Views** read from `CycleStore` and call its methods. They never touch Core Data.
- **`CycleStore`** is the only shared state for logs. After every change it reloads the days, works out the cycles, and hands the result to reminders and widgets. If saving fails it says so and offers to try again, and the screen shows what's really stored.
- **`LogRepository`** is the only place that knows about managed objects. Everything it returns is a plain value such as `DayEntry`.
- **`CycleEngine`, `PatternFinder`, `HealthNotes` and `ReminderPlanner`** are pure functions. Give them values and they give values back, so they can be tested without a simulator screen.
- **`ImportService`** reads files from other apps and turns them into `DayEntry` values. `BackupService` does the same for backups. Nothing is written before the person has seen what's in the file.
- **`AppServices`** creates these objects once. The window and the Siri intents share them.

### Days, not dates

A log belongs to a calendar day. Version 1.0 stored midnight in the phone's time zone, so a flight could move a log to the day before. `CalendarDay` is a plain day number with no time and no zone, and all calculations use it. Old logs get their day number once, on the first launch.

### Never losing a log

`PersistenceController` never deletes a store. If a file can't be read at all, it's moved into a `CycleOne-kept-…` folder, the app starts a new one, and the user is told. The old files are listed under Your data in Settings, where they can be saved or removed. If the trouble may pass, like a full disk, nothing is touched.

### Editing a day

`LogView` works on a copy and writes only the fields that changed, so something added by Siri in the meantime stays. Every change made with one tap can be undone.

### Lock

The lock and the cover for the app switcher are a window of their own above everything, sheets included. The screens under them stay as they are, so nothing half typed gets lost.

---

## 6. Project Structure

```
CycleOne/                   the app
├── App/                    start-up, shared services, Siri intents
├── Core/
│   ├── Localization/       text and dates in the picked language
│   ├── Models/             plain types and the stored enums
│   ├── Persistence/        Core Data model, store and repository
│   ├── Settings/
│   ├── Testing/            sample log for UI tests, debug builds only
│   └── Theming/
├── LocalizationResources/  one folder for each language
├── Services/               estimates, patterns, reminders, files, lock
└── Views/                  Today, Calendar, Log, Insights, Settings, Shared
CycleOneShared/             ring, colors, calendar day, widget views
CycleOneWidget/             the widget target
CycleOneTests/              unit tests
CycleOneUITests/            UI tests
```

Folders on disk are the folders in Xcode. A new file is part of its target as soon as it's saved.

---

## 7. Data Model

The current model is `CycleOne 2.xcdatamodel`. Core Data upgrades version 1.0 stores by itself, and `PersistenceTests` checks that with a real version 1 store.

| Entity | What it holds |
|---|---|
| `DayLog` | One day: `dayNumber`, flow, pain, mood, energy, temperature and whether to ignore it, cervical fluid, ovulation and pregnancy test, sex, sleep, notes |
| `Symptom` | One symptom on one day, with its English name as a fallback |
| `CustomSymptom` | A symptom the user added. Removing it only archives it |
| `Medication` | Name, dose and reminder time. Removing it only archives it, so past ticks keep their name |
| `MedicationDose` | A tick on one day |
| `LifeStage` | From which day on the person is pregnant, trying to conceive and so on |
| `Contraception` | A birth control method, its start, schedule and reminder. Earlier ones are kept |
| `Cycle` | Rebuilt from the days after each change. Only `isExcluded` is the user's own |

Rules worth knowing:

- Enum raw values are in people's databases and backups. Never renumber them. Add new ones at the end.
- `mood` and `energyLevel` are -1 when nothing was picked. Version 1.0 saved "neutral" and "normal" there, and those can't be told apart from real answers any more.
- `date` is still written next to `dayNumber`, so an older build can read the store.

---

## 8. Screens

| Tab | What's there |
|---|---|
| **Today** | The ring, today's flow, mood and energy, birth control and pills, symptoms you often have around now, what's coming up. During a pregnancy, the weeks instead of the ring |
| **Calendar** | The month, the selected day, marking many period days at once, the whole year |
| **Insights** | One finding on top, then averages, notes, charts, history, search, comparison and the report |
| **Settings** | Situation, birth control, what to log, privacy, appearance, data and reading matter |

A new install starts with a few short steps: what the app is, what it's for right now, when the last period started, and whether to show the fertile window. Someone who comes from another app or phone can bring the log along on the first page.

`LogView` saves when it closes, when it moves to another day and when the app goes to the background. Parts of the log that are switched off can be opened from the bottom of the page for one day.

---

## 9. Look

The ring from the app icon is the center of the app. The top is day 1. Rose is the period, and the teal line swells toward ovulation the way it does in the icon.

- The icons are drawn for this app and live in `Assets.xcassets/Icons`: 28 by 28 points, round ends, and one line in each that swells the way the one in the logo does. A line layer and an accent layer are colored in the app. `SettingsTests` checks that each one the code asks for exists.
- Colors are in `CycleOneShared/Palette.swift`: warm paper, near-black ink, rose for bleeding, teal for fertile days. The accent color changes buttons only, so rose always means bleeding.
- Meaning never depends on color alone. Flow has dots, ovulation has a ring, and VoiceOver reads each day with its meaning.
- Text uses the system sizes. The contrast of every text color is checked in `SettingsTests`.
- No emojis, in the app or in its texts. `LocalizationTests` checks that.

---

## 10. Estimates

See [predictions.md](predictions.md) for the rules, their sources and what the app must never claim.

---

## 11. Languages

English, Filipino, Japanese, Korean, Simplified Chinese and Traditional Chinese. `L10n["key"]` looks a text up in the language picked in Settings, so it changes without a restart. System texts, like the Face ID question, follow the phone's language.

---

## 12. Development

See the [README](../README.md) for setup and `make` commands. The lint and format rules are in `.swiftlint.yml` and `.swiftformat`, and `.pre-commit-config.yaml` runs both.

UI tests start the app with `-ui-testing`, which fills it with seven made-up cycles. The other options are at the top of `UITestSetup.swift`. You can add them to a scheme to look at the app with data in it. It has storage and settings of its own, so your log stays as it is, and it isn't in release builds.

---

## 13. Tests

- **Unit tests** cover the logic with an in-memory store and fake versions of notifications and Face ID.
- **UI tests** use the app the way a person would and check what it shows afterwards.
- `ScreenshotTour` walks through every screen in light, dark, large text, Japanese and Filipino, and keeps a picture of each.

`make coverage` merges both and lists each line that didn't run. See [coverage-command.md](coverage-command.md).

---

## 14. CI

`.github/workflows/ci.yml` runs on every push to macOS runners: the unit tests, then six groups of UI tests side by side, then one job that merges their coverage and fails when a line of the app isn't covered. A UI test that fails gets two more tries, because these Macs sometimes stall for half a minute. One that fails three times fails the run.

---

## 15. App Store Submission Checklist

Work through this list before submitting to App Store Connect.

### Legal & Privacy

- [ ] `PrivacyInfo.xcprivacy` file is present and declares zero data collection
- [ ] Privacy policy is bundled as a local HTML file (no external URL needed)
- [ ] App description includes "your data never leaves your device"
- [ ] No network entitlement in `CycleOne.entitlements`
- [ ] App Group `group.drei.CycleOne` and the bundle ID `drei.CycleOne.Widget` are registered for the team
- [ ] Export compliance is answered in App Store Connect. The app encrypts backups with Apple's own AES and PBKDF2
- [ ] No `NSAppTransportSecurity` exceptions in `Info.plist`
- [ ] No third-party analytics, crash reporting, or advertising SDKs

### Technical

- [ ] Deployment target is iOS 17.0
- [ ] All device orientations handled (portrait primary, landscape optional)
- [ ] Dark Mode works and looks correct
- [ ] Dynamic Type tested at all accessibility sizes
- [ ] VoiceOver tested — all interactive elements have accessibility labels
- [ ] No `force_cast` violations in release build (`make lint`)
- [ ] No `force_try` violations in release build
- [ ] All unit tests pass (`make test`)
- [ ] Release build compiles clean with zero warnings
- [ ] No `print()` statements in release build (caught by SwiftLint custom rule)

### App Store Connect

- [ ] App icon (1024×1024 PNG, no alpha channel, no rounded corners)
- [ ] Screenshots for all required device sizes:
  - 6.9" (iPhone 16 Pro Max)
  - 6.5" (iPhone 11 Pro Max / 12 Pro Max)
  - 5.5" (iPhone 8 Plus)
  - 12.9" iPad Pro (only if iPad is supported)
- [ ] App preview video (optional but improves conversion)
- [ ] App description (max 4000 characters)
- [ ] Subtitle (max 30 characters) — "Track your cycle. Pay once."
- [ ] Keywords (max 100 characters) — "period tracker, cycle, ovulation, no subscription, private"
- [ ] What's new text for first version (can be brief)
- [ ] Age rating set correctly (12+ for health and reproductive content)
- [ ] Pricing: $2.99 one-time purchase
- [ ] Category: Health & Fitness (primary), Medical (secondary)

### Review Notes for Apple

Include in the "Notes for Reviewer" field in App Store Connect:

> This app is a period and cycle tracker. It stores all user data locally on-device using Core Data and makes no network requests. There is no account, no backend, no analytics, and no advertising. The app requires no special permissions beyond local notifications (which are entirely optional and only requested when the user enables reminders in Settings). The app is fully functional without granting any permissions.

---

## 16. Roadmap

### Done in 2.0

- [x] Widget, on the Home and Lock Screen
- [x] Cycle comparison
- [x] Sharing the coming dates with a partner, as calendar events
- [x] Temperature tracking
- [x] Pill and medication reminders
- [x] Symptoms of your own
- [x] Trend charts
- [x] PDF report for a doctor
- [x] Birth control, pregnancy, the time after a birth, perimenopause and trying to conceive
- [x] Import from Clue, Flo, drip and Apple Health

### Not done

- [ ] iCloud sync, off by default. It goes against "Data never leaves the device" in section 3, so it's a decision about the product before it's a feature. The encrypted backup covers moving to a new phone.
- [ ] A direct link to Apple Health. It needs the HealthKit capability on the developer account. Importing the file Health exports works without it.
- [ ] Logging from the widget itself. The widget can only read what the app left for it, and that's deliberate: the log isn't in the shared folder.
- [ ] Apple Watch app
- [ ] iPad layout beyond a readable width

**Reminder:** The $2.99 price point is the product. Don't bloat the app to justify a higher one.
