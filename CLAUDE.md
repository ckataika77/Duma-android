# DumaBuy apps

Two separate Flutter apps (Flutter 3.41, Dart 3.11) with no shared package:

- `swivt_app`: the customer app, shown as "DumaBuy". Food delivery in Malawi.
- `swivt_rider`: the rider app. All demo data, no API calls yet. Its `theme/`
  and `widgets/` started as copies of the customer app's, so a fix in one does
  not reach the other.

The name is DumaBuy in anything people see; `swivt` stays in package names and
code. The `docs/PLAN.md` files are the original plans and are out of date
(dark only, all fake data). Trust the code.

## Commands

Run inside `swivt_app` or `swivt_rider`, not the repo root:

```bash
flutter analyze
flutter test
flutter test test/trip_test.dart   # one file
adb reverse tcp:8000 tcp:8000      # lets a USB phone reach the local API
flutter run
```

- `swivt_rider/test/flow_test.dart` has one known failure ("a full job runs
  offer to delivered"), which stops on "Seal the bag before you leave".
- `swivt_app/test/session_test.dart` skips its live sign-up test unless given
  `SESSION_TEST=true` and an `API_URL`. It creates a real account, so never
  point it at production.
- Before any `adb` tap, swipe or screenshot, pass `-s <serial>` and check that
  `com.swivt.swivt_app` is the app in front.

## API

- The Laravel API is a separate repo (`../Duma_api`) owned by another
  developer. Read it to learn routes and response shapes, never edit it. If it
  lacks something a screen needs, report the gap.
- The address is `apiUrl` in `swivt_app/lib/data/api.dart`, by default
  `http://localhost:8000`. Override it with `--dart-define=API_URL=https://...`
  and never hardcode it in a screen. The hosted API is production: no test
  accounts or test data there.
- Amounts arrive in minor units (`*_minor`, 100 = MK 1) and times in UTC.

## Customer app structure

- `lib/data/store.dart`: `AppStore`, a `ChangeNotifier` holding all app state,
  read with `context.store`. Screens go through it. No state-management package.
- `lib/data/api.dart` sends requests, `catalog.dart` turns replies into models,
  `vault.dart` is secure storage (token, profile).
- Real, from the API: accounts, restaurants, menus, cuisines, delivery quotes.
  Still simulated in `AppStore`: placed orders, their progress and the rider.
- `lib/widgets/ui.dart` holds the shared widgets (`SwCard`, `SwButton`,
  `SwField`, `EmptyState`, `showSwSheet`, `toast`, `go`). Look there first.
- Colours come from `Sw` and text styles from `T` (`lib/theme/theme.dart`).
  Both light and dark must work.

## Maps (customer app)

- Google Maps. The key is `MAPS_API_KEY` in `android/local.properties` (or the
  environment), and in `ios/Flutter/Secrets.xcconfig` on iOS. Both files are
  gitignored; never commit the key. Dart reads it over the `swivt/config`
  channel.
- `lib/data/geocode.dart` does address lookup, search and routes: Google first,
  then OpenStreetMap services if Google refuses.
- `MapArt` (`lib/widgets/map.dart`) draws a trip from the restaurant's API
  location (`Restaurant.at`). Bundled restaurants have none, so `tripFor` uses a
  stand-in. The rider's position is simulated.
- The rider app uses `flutter_map` with OpenStreetMap tiles and a fixed demo
  route instead. Those tile servers are not for production use.

## Product rules

- Food delivery only. Restaurant, operations, work and catering dashboards
  belong in the desktop app.
- Open on the food. Ask for sign-in only when an action needs an account.
- No made-up data (ratings, offers, hygiene grades). Show an empty state, and
  let a feature wait for its API. The only bundled restaurants are KFC, Kips,
  Amaryllis, Starbucks and Steers.

## Design rules (customer app, `swivt_app`)

- **Every navbar is blurred.** Top bars are clear at rest and turn to frosted
  glass once content scrolls under them; the bottom nav pill is always frosted.
  - Pushed screens: `BarPage(bar: TopBar(...), builder: (_, top) => ...)`, with
    `top` as the list's top padding so content starts below the bar.
  - Tab pages: `FrostPage`. Any other top bar: build it on `FrostBar`.
  - Never put a `TopBar` in a plain `Column`, where nothing can pass under it.
- **Snackbars (`toast`) sit at the bottom**, just above the nav pill when there
  is one, otherwise at the normal bottom position. Wrap anything new that is
  pinned to the bottom of a screen in `ToastClear` so they sit above it too
  (`BottomCta` already does).
