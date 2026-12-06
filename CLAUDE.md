# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Ztaxi is a passenger/driver taxi app for Zamora, Ecuador, built on a fork of the MIT-licensed Elite Taxi Flutter app (see `IMPORTACION-ZTAXI.md`). The name "Ztaxi" is provisional. Android is the first target; iOS is not validated yet. It is not production-ready: real trips work in server mode but have not been tried with drivers on the street, and there is no subscription billing yet.

`PRODUCT.md` (decisions, including the business model), `MAPAS.md` (how to test, server mode, map stack, licenses) and `DESIGN.md` are the current source of truth. `PLAN-PASO-2.md` records what step 2 (real trips) implemented and the dilemmas still under discussion; its proposals are not decisions. `README.md`, `ARCHITECTURE.md`, `SETUP.md` and `CONTRIBUTING.md` describe the original Elite Taxi project. Treat them as historical.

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

firebase deploy --only firestore                        # rules + indexes, after editing them
cd tool/rules_test; npm test                            # rules against the emulator (needs JDK 21 on PATH)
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

Profiles live in `users/{uid}`. `firestore.rules` limits each account to its own document: passengers write only `name`, `contact_phone` and `active_trip`; phone accounts also write the registration fields. Any other field (for example a future subscription date) is admin-only. **Keep the text limits in the rules and in `DriverFieldLimits` in sync**, and the Zamora bounds in `inZamora()` in sync with `isInZamoraPreview()`. `trips/{id}` and `available_taxis/{uid}` are described below; every other collection is closed. Saved places use Firestore `GeoPoint` (`UserModel._coordinate` converts them). Run the emulator tests in `tool/rules_test` after any rules change.

### Trips (`lib/trips/`, `lib/driver/`)

Real trips work on the Spark plan, with no Cloud Functions, so all authorization is in `firestore.rules`.

- **Requests:** the passenger creates `trips/{id}` (`status: 'buscando'`) and sets `users/{uid}.active_trip` in one transaction. Rules allow one open trip per person.
- **Dispatch:** approved drivers listen to open requests. Each phone filters them by distance with a radius that grows with the request's age (`requestsFor`), so a waiting driver's position never reaches the server.
- **Accept:** the first driver to accept wins, in a transaction. Rules check that the driver card copied into the trip matches their approved registration.
- **Statuses:** stored in Spanish (`TripStatus.wire`). Each transition is limited to the passenger or the assigned driver.
- **Positions:** waiting drivers publish a position rounded to about 110 m to `available_taxis/{uid}` (`DriverShift`). The exact position is shared only on an accepted trip.
- **Writes:** transactions are used for request and accept so they fail offline instead of being queued. Status changes may be queued.
- **Abstractions:**
  - `PassengerTrips`, `DriverTrips` and `TaxiAvailability` have a Firestore implementation and an in-memory one (`InMemoryTripStore`, used by the demo and tests, mirroring the rules).
  - `HomeScreen` takes a `TripController`: `DemoTripController` (simulated) or `LiveTripController` (real).
  - The driver side is `DriverShift` plus `DriverHomeScreen`. The demo builds one with simulated requests (`demo_driver.dart`).

### Map layer (`lib/maps/`, `lib/trips/`)

See `MAPAS.md`. `ZamoraMap` is the only place MapLibre types may appear; it draws the trip's taxi plus other taxis as `TaxiMarker`s. `GeoCoordinate`, `TripSelection` and the route/address/location services have no SDK dependencies. The Zamora bounds appear in `isInZamoraPreview()` and in `cameraTargetBounds` in `zamora_map.dart`: keep them in sync. `HomeScreen` is the trip picker, or a single-point picker when `pointPickerTitle` is set.

## Constraints and known hazards

- **Map stack:** native MapLibre through `maplibre_gl` 0.27.1 (exact pin). Don't rewrite the app in React, embed web maps in a WebView, or bring Google Maps back. The map must look premium, never like default OSM.
- **Routes and addresses:** never draw a straight line and present it as a route. OSRM's demo server and Nominatim have usage limits (1 request/s, OSRM non-commercial); respect them and keep attribution visible.
- **Prices:** the app does not estimate or show fares. Drivers charge their usual fixed fare, paid in cash.
- **Firebase:** the API keys in `firebase_options.dart` are client keys, public by design; data is protected by the rules. Restrict the keys in Google Cloud rather than hiding them. Driver photos need the Blaze plan (see `MAPAS.md`).
- **Android:** release builds still sign with the debug config. Not acceptable for distribution.

## UI conventions (from `DESIGN.md` / `PRODUCT.md`)

- All user-facing text is in **Spanish** and kept simple. Errors are shown in text near the action, not hidden behind dialogs.
- The map is dark blue-grey with readable streets and useful references.
- Dark theme that continues the map. Colors live in `ZColors` (`lib/ui/ztaxi_theme.dart`); never hard-code new ones in screens. Taxi yellow `#ffc72c` is only for the main action, green `#34c77b` for pickup/online, coral `#ff8a5b` for destination.
- Shared pieces are in `lib/ui/`: `MapWithSheet`, `MapSheet`, `MapButton`, `MapPill`, `CenterPin` (points are chosen by moving the map under a fixed pin), `SheetHeading`, `NoticeCard`, `RadarPulse` and `BrandHeader`. See `DESIGN.md`.
- Use the platform font. Controls are at least 48 px. Screens must fit 320 × 640 and scroll on small phones. Map credits stay visible.
