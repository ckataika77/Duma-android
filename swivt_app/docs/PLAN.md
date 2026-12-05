# Swivt Customer App: UI Plan (fake data, real process flow)

Status: plan only. No app code written yet (only the empty `flutter create` scaffold).
Scope: files inside `D:\CLIENT` only.

## 1. Goal
Build the UI for the **customer** side of Swivt, a Malawi food-delivery marketplace. Data is fake and in memory. The **process flow must be real**: state changes, validation and order status transitions behave as they would against an API.

Sources studied:
- eFood Flutter user app (`User app and web`, 401 Dart files) and delivery-man app (107 files). Web-only parts ignored.
- `swivt mind map draft.pptx` (customer, restaurant, rider, admin roles, shared features, extra opportunities).
- evens_app design rules (dark-only theme and conventions, from its CLAUDE.md).

## 2. Design rules (carried over from evens_app)
- Dark only. Tokens: bg `#0B0B0A`, accent warm lime `#DCFF50`, `onAccent` near-black, surface1/2/3, text1-4, separator, star amber, success, danger.
- Fonts: Geist for UI, Instrument Serif Italic for one hero word per screen.
- 20px page padding. Body top inset 60, bottom inset 130 (floating pill nav). Cards radius 20-26, pills 999.
- `withValues(alpha:)`, never `withOpacity`. Material Icons only. No state-management package: `ChangeNotifier` + `InheritedNotifier`, local `setState`.
- Every empty list uses an animated `EmptyState`. Staggered slide-up entrances, 180-250ms micro-interactions.
- Secondary + primary buttons side by side: flex 5 / 9.
- Prices in MK (Malawi Kwacha). English labels, Chichewa as a language choice.

## 3. Architecture
```
lib/
  main.dart                 app + theme + route entry
  theme/swivt_theme.dart    colors, text, ThemeData, editorial font helper
  widgets/                  SwCard, SwButton, SwChip, EmptyState, BackChip, SectionLabel,
                            FoodImage (seeded gradient placeholder), QrView (painter), QtyStepper
  data/models.dart          Restaurant, MenuItem, Option, CartLine, Order, OrderStatus, Address,
                            Coupon, WalletTx, Notification, Ticket, ChatMessage, Reservation
  data/fake_data.dart       ~12 restaurants, ~80 dishes, categories, coupons, banners, FAQs
  data/store.dart           AppStore (ChangeNotifier): session, cart, orders, wallet, loyalty,
                            favourites, addresses, tickets; order simulation timers
  screens/                  one file per screen group (see section 5)
```
Rule: screens call only `AppStore` methods. Swapping in an API later means replacing `store.dart` and `fake_data.dart` only.

## 4. Process flows to simulate
1. **Auth:** splash → language → onboarding → login (phone / Google / guest) → OTP (validates a 4-6 digit code, resend timer) → location → home.
2. **Cart rules:** one restaurant per cart (prompt to clear if switching), minimum order, availability check, free-delivery progress, coupon validation (min spend, expiry, invalid code error).
3. **Checkout:** delivery vs pickup, address required for delivery, ASAP vs scheduled slot (+ optional repeat), payment choice, wallet partial pay, insufficient balance error. Mobile-money payments show an "approve on your phone" wait step.
4. **Order lifecycle (timer-driven):** pending → confirmed → cooking → ready → out for delivery → arrived → delivered. Pickup skips the delivery steps. Cancel allowed only while pending/confirmed. Failed/returned reachable.
5. **Handover:** when the rider arrives the app shows a delivery QR + 4-digit OTP; a demo-only "simulate rider scan" button completes the order.
6. **After delivery:** loyalty points credited, rate order + rider, reorder, report a problem (ticket with status).
7. **Wallet:** top up by mobile money, spend, refunds from cancellations, history.
8. **Group order:** share link, participants join over time and add items, organiser places the combined order.

## 5. Screens (about 35)
**Entry:** splash, language, onboarding, welcome/login, OTP, location permission.
**Shell:** floating pill nav (Discover, Search, Orders, Profile) plus a floating "view cart" bar.
**Discover/Browse:** home (banners, categories, today's deals, order again, popular, near you, new on Swivt), category list, search + filters + sort, favourites, restaurant detail (info, hygiene/verified badge, menu sections), item sheet (size, extras, allergens, note, qty).
**Ordering:** cart, coupons, checkout, payment sheet, schedule sheet, payment-processing dialog, order success.
**Orders:** orders list (active / past / bookings), order details, tracking (stepper, route map painter, rider card, handover QR/OTP), cancel dialog, rate & review, report a problem, ticket detail, chat (rider / restaurant / support).
**Account:** profile, edit profile, addresses, add address (map-style picker), wallet, top up, loyalty, refer & earn, notifications, notification preferences, support/FAQ, legal pages, language.
**Extra (from PPT):** group order, table reservation (date, time, party size, confirmation).

## 6. What we copy, adapt, add
- **Copy from eFood:** onboarding/auth/OTP, home blocks, search, item sheet, cart (coupon, cutlery, instructions, frequently bought, free-delivery bar), checkout skeleton, status stepper, tracking, rate/review, wishlist, addresses, wallet, loyalty, refer & earn, notifications, support chat.
- **Adapt:** Airtel Money / TNM Mpamba first in payments; QR+OTP handover; complaint types (missing item, wrong order, delay, refund) with ticket status; verified + hygiene badges; deals rows; MK currency; Malawi districts.
- **Add (not in eFood):** group ordering, scheduled and recurring orders, table reservations, "order again".
- **Skip:** web screens, force-update, maintenance, 404, single-restaurant set-menu assumptions, eFood's light template styling.

## 7. Build order (each step runnable)
1. Dependencies (`google_fonts` only), theme, shared widgets, models, fake data, `AppStore`.
2. Entry flow + shell + home.
3. Restaurant detail + item sheet + cart + coupons.
4. Checkout + payment + order success.
5. Order simulation + tracking + handover + orders list/details.
6. Rate, report problem, tickets, chat, support.
7. Account screens: addresses, wallet, loyalty, refer, notifications, profile.
8. Group order and reservations.
9. Polish: empty states, entrance animations, `flutter analyze` clean, run on an emulator and click through every flow.

## 8. Verification
- `flutter analyze` with no warnings.
- Manual walkthrough on an emulator: login → order → track → handover → rate; cancel path; coupon failure; insufficient wallet; empty cart/orders/favourites.
- No raw `Color()` outside the theme, no `withOpacity`.

## 9. Out of scope (later passes)
Restaurant side: restaurants have their **own web version, which is not part of these apps**. No restaurant screens or mode here. Restaurant actions (accept, cook, ready) are only simulated by timers in the order flow.

Also out of scope: admin, real backend, real maps, real payments, real i18n strings, push notifications.

## 10. App split
Two apps in `D:\CLIENT`: `swivt_app` (customer, this plan) and `swivt_rider` (rider, planned separately). Theme, widgets and models are kept in their own folders so they can become a shared package later.

## 11. Open decisions
- Confirm project name `swivt_app` and location `D:\CLIENT\swivt_app`.
