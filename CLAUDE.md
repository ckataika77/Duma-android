# DumaBuy apps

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
