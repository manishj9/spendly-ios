# Spendly

[![CI](https://github.com/<owner>/<repo>/actions/workflows/ci.yml/badge.svg)](https://github.com/<owner>/<repo>/actions/workflows/ci.yml)

Offline-first expense tracker for iOS. SwiftUI, SwiftData, Firebase, and a custom sync engine.

> Replace `<owner>/<repo>` above with this repo's path once it's pushed, so the badge resolves.

## Features

- **Works offline, syncs when it can.** Every read and write goes through a local SwiftData
  store first; a custom last-write-wins sync engine reconciles with the backend in the
  background, queuing changes made while offline.
- **Firebase backend.** Auth (email/password and Sign in with Apple) and Firestore, with
  security rules that scope each user to their own data.
- **Full account lifecycle.** Sign in, sign out, and delete account — which reauthenticates,
  wipes cloud data, revokes the Apple token, deletes the Firebase user, and clears local data,
  in that order.
- **Testable core.** The sync/model logic lives in a Firebase-free Swift package
  (`SpendlyCore` + `SpendlyUI`), so it's fully unit-tested without touching the network.

## Architecture

```
Package.swift        Swift package: no Firebase dependency, fully unit-testable
├── Sources/SpendlyCore   Models, local repository (SwiftData), sync engine
├── Sources/SpendlyUI     SwiftUI screens built on SpendlyCore
└── Tests/SpendlyCoreTests

App/                  Thin Firebase-aware app target (SpendlyApp entry point, auth, Firestore)
Spendly.xcodeproj     Wires App/ + the local package + the Firebase SPM dependency
firebase/             Firestore security rules
```

`SpendlyUI`'s `RootView` takes its Account tab as a parameter, so the package itself never
links Firebase — only the app target does.

## Getting started

1. Open `Spendly.xcodeproj` in Xcode 16 or later.
2. Create a Firebase project, enable Email/Password and Sign in with Apple under
   Authentication, and enable Firestore.
3. Download its `GoogleService-Info.plist` and add it to the `App` group in Xcode (it's
   gitignored, so your real config never lands in source control). `App/GoogleService-Info.example.plist`
   shows the expected shape.
4. Deploy `firebase/firestore.rules` to your project.
5. Update `PRODUCT_BUNDLE_IDENTIFIER` in the target's build settings to match the bundle ID
   registered in your Firebase project, and set your own signing team.
6. Build and run on a simulator or device.

## Running tests

```bash
swift test
```

Runs `SpendlyCoreTests` — no Xcode project, Firebase config, or network access required.

## License

See [LICENSE](LICENSE).
