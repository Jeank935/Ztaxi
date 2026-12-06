# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Ztaxi is a passenger/driver taxi app for Zamora, Ecuador, built on a fork of the MIT-licensed Elite Taxi Flutter app (see `IMPORTACION-ZTAXI.md`). The name "Ztaxi" is provisional. Android is the first target; iOS is not validated yet. It is not production-ready: there are no real trips, dispatch or payments yet.

`PRODUCT.md` (decisions, including the business model), `MAPAS.md` (how to test, server mode, map stack, licenses) and `DESIGN.md` are the current source of truth. `PLAN-PASO-2.md` holds proposals for real trips that are still under discussion; it is not a decision record. `README.md`, `ARCHITECTURE.md`, `SETUP.md` and `CONTRIBUTING.md` describe the original Elite Taxi project. Treat them as historical.

The Dart package is `ztaxi` (`package:ztaxi/...`). The Android `applicationId`/`namespace` (`com.example.elite_taxi_app`) and the iOS bundle ID (`com.example.eliteTaxiApp`) are provisional and registered that way in the Firebase test project. They change when the app has a final name, before publishing.

## Commands

```powershell
flutter pub get
flutter run -d chrome                                   # demo (phone 0990000000, code 123456)
flutter run -d <device-id> --dart-define=ZTAXI_DEMO=false   # server mode, Android/iOS only

flutter test                                            # all tests
flutter test test/entry_route_test.dart                 # one file
flutter test --plain-name "asks for no photos"          # one test by name substring
flutter analyze lib test

# Release APK for the team's phones. Android builds need JDK 21.
flutter build apk --release --dart-define=ZTAXI_DEMO=false

firebase deploy --only firestore:rules                  # after editing firestore.rules
node tool/build_map_style.js assets/zamora-night.json   # regenerate the map style
dart run build_runner build --delete-conflicting-outputs   # lib/gen/assets.gen.dart
```

Toolchain: Flutter 3.50 / Dart 3, Android AGP 9.3.1, Gradle 9.5.0, Kotlin 2.4.20, JDK 21. The iOS minimum is 15 because of Firebase. The team tests by installing the APK on a phone; Chrome only checks the UI through MapLibre GL JS and says nothing about native behaviour.

## Architecture

### Two entry modes (`lib/main.dart`)

`const demoMode = bool.fromEnvironment('ZTAXI_DEMO', defaultValue: true)`:

- **Demo (default):** `MapDemoLogin` (simulated phone access) → `HomeScreen(demoMode: true)`. Firebase is **never initialized** and no SMS is sent. The map menu's «Ingresar como taxista» opens the driver registration with an in-memory repository. Keep demo code free of Firebase calls: widget tests pump `MyApp()` with no Firebase setup.
- **Server (`ZTAXI_DEMO=false`):** initializes Firebase from `lib/firebase_options.dart` (project `taxi-zamora-pruebas`, no `google-services` Gradle plugin) and shows `LiveEntry`, which calls `AuthController.openSession()`. Navigation here uses GetX (`Get.offAll`/`Get.to`).

### Access (`lib/auth/`, `lib/controller/auth_controller.dart`)

- **Passengers** get an anonymous Firebase account with no login screen. They give a name and, optionally, an unverified contact phone (`PassengerProfileScreen`).
- **Drivers** sign in with their phone and an SMS code (`PhoneLoginScreen` + `FirebasePhoneAuthService`). Any non-anonymous account is a driver.
- `entryRouteFor` is a pure function that picks the first screen from the account type and `users/{uid}`: passenger onboarding/home, or for drivers registration → pending (`driver_status: 'pendiente'`) → approved (`'aprobado'`). `AuthController` also listens to the profile, so a driver's screen changes by itself when an administrator approves them.

### Driver registration (`lib/driver/`)

- `DriverApplication.create` validates the data (plate as `ABC-1234`, year, required cooperative and unit number, maximum lengths in `DriverFieldLimits`) with no Firebase or UI dependency.
- `DriverRepository`: `InMemoryDriverRepository` for the demo, `FirestoreDriverRepository` for server mode. `acceptsPhotos` decides whether the screen asks for photos. It is `false` in Firestore because Cloud Storage needs the Blaze plan.
- Only an administrator approves a driver, from the Firebase console. `firestore.rules` lets the app write `driver_status` only as `'pendiente'`.

### Persistence and rules

Profiles live in `users/{uid}`. `firestore.rules` limits each account to its own document: passengers write only `name` and `contact_phone`; phone accounts also write the registration fields. Any other field (for example a future subscription date) is admin-only. **Keep the text limits in the rules and in `DriverFieldLimits` in sync.** Every other collection is closed until trips are designed. Saved places use Firestore `GeoPoint` (`UserModel._coordinate` converts them).

### Map layer (`lib/maps/`, `lib/trips/`)

See `MAPAS.md`. `ZamoraMap` is the only place MapLibre types may appear. `GeoCoordinate`, `TripSelection` and the route/address/location services have no SDK dependencies. The Zamora bounds appear in `isInZamoraPreview()` and in `cameraTargetBounds` in `zamora_map.dart`: keep them in sync. `HomeScreen` is the trip picker, or a single-point picker when `pointPickerTitle` is set.

## Constraints and known hazards

- **Map stack:** native MapLibre through `maplibre_gl` 0.27.1 (exact pin). Don't rewrite the app in React, embed web maps in a WebView, or bring Google Maps back. The map must look premium, never like default OSM.
- **Routes and addresses:** never draw a straight line and present it as a route. OSRM's demo server and Nominatim have usage limits (1 request/s, OSRM non-commercial); respect them and keep attribution visible.
- **Prices:** the app does not estimate or show fares. Drivers charge their usual fixed fare, paid in cash.
- **Firebase:** the API keys in `firebase_options.dart` are client keys, public by design; data is protected by the rules. Restrict the keys in Google Cloud rather than hiding them. Driver photos need the Blaze plan (see `MAPAS.md`).
- **Android:** release builds still sign with the debug config. Not acceptable for distribution.

## UI conventions (from `DESIGN.md` / `PRODUCT.md`)

- All user-facing text is in **Spanish** and kept simple. Errors are shown in text near the action, not hidden behind dialogs.
- The map is dark blue-grey with readable streets and useful references.
- Color tokens: surface `#f8faf8`, text `#17251f`, primary action `#214e39`, muted text `#52615a`.
- Use the platform font. Controls are at least 48 px. Screens must fit 320 × 640 and scroll on small phones. Map credits stay visible.
