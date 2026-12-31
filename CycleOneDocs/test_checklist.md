# Test checklist

`make check` runs everything. `make coverage` shows what isn't covered.

## What the unit tests hold down

| File | What it protects |
|---|---|
| `PersistenceTests` | A 1.0 store opens with every entry intact. Damaged stores are kept |
| `LogRepositoryTests` | Saving, clearing, merging double logs, failed saves |
| `CalendarDayTests` | Days don't move with time zones or clock changes |
| `CycleEngineTests`, `OvulationTests` | How days become cycles and estimates |
| `CycleStoreTests`, `StoreChangeTests` | What the screens, widgets and reminders get after each change, and what happens when saving fails |
| `SituationTests` | Pregnancy, the other situations and birth control |
| `ImportTests` | Files from other apps, broken ones too |
| `InsightTests` | Patterns, and the limits behind the doctor notes |
| `ReminderTests` | Which reminders are planned, and what they say |
| `ExportTests`, `ReportTests`, `BackupTests` | The files, including wrong passwords and formulas in notes |
| `LocalizationTests` | Every language has every text, with the same placeholders and no emojis |
| `SettingsTests` | Choices are remembered, 1.0 choices too. Text contrast |
| `ScreenLogicTests` | The small calculations and sentences inside the screens |
| `AppLockTests`, `WidgetAndAppTests` | Lock, widgets, Siri intents, and what the app shows when storage fails |

## What the UI tests walk through

| File | What it does |
|---|---|
| `WelcomeTests` | The first minute, for each kind of start |
| `TodayTests` | The dial, one-tap logging, undo, situations, storage that fails |
| `LogTests` | Every section of the log, deleting, other days, leaving the app halfway |
| `CalendarTests` | Months, the year, marking and clearing periods |
| `InsightsTests` | Charts, history, search, comparison, the report |
| `SettingsPagesTests`, `DataPagesTests` | Every page under Settings |
| `UnusualLogTests` | Late periods, long cycles, fevers and other logs that don't fit |
| `ScreenshotTour` | A picture of each screen in light, dark, large text, Japanese and Filipino |

## What needs a person

Face ID, real notifications, widgets on a real Home Screen, VoiceOver, and the sound of the translations. They're in the [release list](cycleone_checklist.md#before-a-release).
