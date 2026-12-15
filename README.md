<div align="center">
  <img src="docs/screenshots/app-icon.png" width="120" height="120" alt="Spendly app icon" />

  # Spendly

  **An offline-first expense tracker for iOS** — SwiftUI, SwiftData, and a hand-rolled sync engine. No third-party sync SDK, no floating-point money, no silent data loss.

  [![CI](https://github.com/manishj9/spendly-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/manishj9/spendly-ios/actions/workflows/ci.yml)
  ![Swift](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
  ![Platform](https://img.shields.io/badge/iOS-17.0%2B-000000?logo=apple&logoColor=white)
  ![License](https://img.shields.io/badge/license-MIT-blue)

</div>

<br/>

<table>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/01-expenses.png" width="100%"/><br/><sub><b>Expenses</b></sub></td>
<td align="center" width="25%"><img src="docs/screenshots/02-expense-detail.png" width="100%"/><br/><sub><b>Expense detail</b></sub></td>
<td align="center" width="25%"><img src="docs/screenshots/03-edit-expense.png" width="100%"/><br/><sub><b>Add / edit expense</b></sub></td>
<td align="center" width="25%"><img src="docs/screenshots/04-summary.png" width="100%"/><br/><sub><b>Summary &amp; insights</b></sub></td>
</tr>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/05-budget.png" width="100%"/><br/><sub><b>Budgets</b></sub></td>
<td align="center" width="25%"><img src="docs/screenshots/06-account.png" width="100%"/><br/><sub><b>Account</b></sub></td>
<td align="center" width="25%"><img src="docs/screenshots/07-recurring.png" width="100%"/><br/><sub><b>Recurring expenses</b></sub></td>
<td width="25%"></td>
</tr>
</table>

## Overview

Spendly is a personal expense tracker built to be fast under bad network conditions, not just "offline-capable" as an afterthought. Every read and write hits a local [SwiftData](https://developer.apple.com/documentation/swiftdata) store first — the UI never waits on a network call — while a small, purpose-built sync engine reconciles with Firestore in the background and resolves conflicts deterministically, on the server's clock rather than the device's.

The business logic lives in a Firebase-free Swift package (`SpendlyCore` + `SpendlyUI`), so the part that actually matters — the sync and money logic — is unit-tested without a simulator, a network connection, or a Firebase project in sight.

## Engineering highlights

A few decisions worth calling out, because they're the kind of detail that's easy to get wrong in an "offline-first" app:

- **Conflicts resolve on server time, not device time.** `updatedAt` starts as a local, device-clock guess the moment you save offline, then gets overwritten with Firestore's own `serverTimestamp()` as soon as the write is confirmed (see [`SyncEngine.swift`](Sources/SpendlyCore/Sync/SyncEngine.swift)). That's what stops a phone with a wrong clock from winning — or losing — a conflict it has no business being in.
- **A stale in-flight write can't clobber a newer edit.** `pushPending()` remembers the exact `updatedAt` it sent for each row. If the user edits that row again before the request returns, the response is checked against the version that was *actually sent* — a mismatch leaves the row queued for the next sync instead of being marked synced by mistake.
- **Deletes are tombstones, not row removals.** `isDeleted` is a synced field like any other, so a delete on one device correctly propagates to every other device instead of quietly resurrecting the row on the next pull.
- **Money is an `Int`, always.** Amounts are stored and transmitted in minor units (paise/cents) and only ever touch `Decimal` at the formatting boundary — there's no floating-point arithmetic anywhere near a balance. Parsing (`Money.minorUnits(from:)`) rejects anything that isn't a clean positive number before it ever becomes currency.
- **Account deletion is ordered for failure safety.** Delete wipes the Firestore copy, revokes the Apple token, deletes the Firebase user, and *only then* clears the local SwiftData cache — in that order, deliberately, so a failure partway through never strands a signed-out device still holding data for an account that technically still exists.
- **The Firebase-aware code is a thin shell.** `SpendlyUI.RootView` takes its Account tab as a generic parameter, so the UI package itself never imports Firebase — `App/` is the only target that knows Firebase exists at all. `SpendlyCore` and `SpendlyUI` build and test as a plain Swift package, no Xcode project required.
- **The Home Screen widget reads the same store, not a duplicate.** `SpendlyWidgetExtension` opens the same SwiftData container through an App Group and computes its own snapshot with the exact `MonthlySummary` type the app uses — one source of truth, not two implementations to keep in sync.

## Features

**Expense tracking**
- Log expenses with amount, category, date, and an optional note; swipe to delete
- Full-text search and category filtering, with a running count and total that track the active filter
- A dedicated detail screen per expense, with inline edit

**Budgets & insights**
- Per-category monthly budgets with an `ok` / `warning` / `over` status, flagged at 80% of the limit
- A 6-month spend trend, a by-category breakdown, and a daily spend view, built on [Swift Charts](https://developer.apple.com/documentation/charts)
- Multi-currency aware: expenses can be logged in any of 8 supported currencies; monthly totals stay scoped to the home currency instead of silently summing currencies together at a made-up exchange rate — foreign-currency entries are still recorded and shown correctly, just kept outside those totals

**Recurring expenses**
- Rules that auto-generate a real `Expense` on a given day of every month, clamped to that month's actual length, with a same-day local reminder

**Sync & offline support**
- The app is fully usable offline; a visible sync indicator reflects pending / syncing / synced state
- Pull-to-refresh and automatic background sync, with the conflict resolution described above

**Notifications & widget**
- A local notification the instant a category newly crosses over budget — once per crossing, not on every subsequent save
- A Home Screen widget showing the month-to-date total and top categories

**Account**
- Sign in with Email/Password or Sign in with Apple
- Full, irreversible account deletion — reauthenticates, wipes every remote expense, revokes the Apple token, deletes the Firebase user, then clears local data

## Tech stack

| Layer | Choice |
|---|---|
| Language | Swift 6, strict concurrency |
| UI | SwiftUI, a custom animated tab bar (`matchedGeometryEffect`), Swift Charts |
| Persistence | SwiftData |
| Backend | Firebase Auth + Firestore |
| State | Swift `Observation` (`@Observable`) |
| Notifications | `UserNotifications`, local only — nothing is pushed from a server |
| Widget | WidgetKit, sharing SwiftData through an App Group |
| Testing | `swift test` (Swift Testing + XCTest) — no Xcode project required |
| CI | GitHub Actions ([`ci.yml`](.github/workflows/ci.yml)) |

## Architecture

```
Package.swift            Swift package — no Firebase dependency, fully unit-testable
├── Sources/SpendlyCore   Models, SwiftData repositories, the sync engine, notifications
├── Sources/SpendlyUI     SwiftUI screens and the design system, built on SpendlyCore
└── Tests/SpendlyCoreTests

App/                      Thin Firebase-aware app target — entry point, auth, Firestore
├── Firebase/              AuthService, AuthView, AccountView, FirestoreRemoteStore
└── Fonts/                 Lato, the app's one typeface, in five documented type-scale tiers

SpendlyWidget/            Home Screen widget extension; reads the same SwiftData store via an App Group

Spendly.xcodeproj         Wires App/ + the local package + the Firebase SPM dependency + the widget
firebase/                 Firestore security rules
```

`SpendlyCore` has one job: be correct without needing a UI or a network to prove it. Every model is a plain `@Model` / DTO pair, every piece of business logic (`SyncEngine`, `BudgetStatus`, `MonthlySummary`, `Money`) is a pure, synchronously-testable type, and the remote store is a protocol — `FirestoreRemoteStore` is the only thing in the entire codebase that knows Firestore exists, and it lives in `App/`, outside the package entirely.

## Getting started

1. Open `Spendly.xcodeproj` in Xcode 16 or later.
2. Create a Firebase project. Enable **Email/Password** and **Sign in with Apple** under Authentication, and enable **Firestore**.
3. Download the project's `GoogleService-Info.plist` and add it to the `App` target in Xcode — it's gitignored, so a real config never lands in source control. `App/GoogleService-Info.example.plist` shows the expected shape.
4. Deploy `firebase/firestore.rules` to your project.
5. Update `PRODUCT_BUNDLE_IDENTIFIER` in the target's build settings to match the bundle ID registered in Firebase, and set your own signing team.
6. Build and run on a simulator or device running iOS 17+.

## Running tests

```bash
swift test
```

Runs all 42 tests in `SpendlyCoreTests` — sync conflict resolution, recurring-expense generation, budget status, and currency parsing/formatting — with no Xcode project, Firebase config, or network access required. The same command runs in CI on every push and pull request against `main`.

## Roadmap

A few things that are deliberately out of scope today:

- Sync `Budget` and `RecurringExpense` across devices — currently per-device by design, until there's a conflict-resolution story for them worth shipping
- Real exchange rates, so a trip abroad can fold into the home-currency total instead of sitting beside it
- CSV / PDF export

## License

MIT — see [LICENSE](LICENSE).

<br/>

<div align="center">
<sub>Built by <a href="https://github.com/manishj9">Manish Jawale</a></sub>
</div>
