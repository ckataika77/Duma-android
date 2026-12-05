# Swivt Rider: plan

The rider app for Swivt. It pairs with the customer app in `D:\CLIENT\swivt_app`. Restaurants use their own web version, which is not part of either app. Here, anything the restaurant does is simulated.

UI only, with fake data, but the process flow is real: validation, state changes and the rules are enforced the way a live app would enforce them.

## Design

The design is the same system as the customer app: tokens in `lib/theme/theme.dart`, widgets in `lib/widgets/ui.dart`, and art drawn in code in `lib/widgets/art.dart`. These are copies for now, so both apps can later share one package.

- **Product:** Swivt riders take nearby orders, carry them from the kitchen pass to the customer's door, and see what they earned.
- **Character:** steady, exact, fair.
- **World:** the road at night, a phone on the handlebar.
- **Moments:** the live route map and the earnings week.
- **Signature:** the thin route line with a dot, the same one customers see, used only where a job moves.

## Flows

1. **Entry:** splash, sign in with phone and code, or "Become a rider": an application (name, vehicle, plate, national ID, area, payout number), then the application under review, then approval (simulated).
2. **Shift:** go online (asks for location the first time) and offline. You can't go offline or sign out during a job.
3. **Offer:** while online and free, an order request arrives with the restaurant, distances, payout and whether there is cash to collect. You have 30 seconds to accept or decline. A missed or declined offer counts against your acceptance rate.
4. **Cash limit:** once cash in hand reaches MK 50,000, no more cash orders are offered until you deposit some.
5. **Job:**
   1. Ride to the restaurant on the map, then mark "Arrived" (only once you're there).
   2. Show the order number at the counter. Tick off every item. "Picked up" unlocks only when the kitchen marks the order ready.
   3. Ride to the customer. Mark "Arrived".
   4. Verify the handover with the customer's 4-digit code or by scanning their QR code.
   5. On cash orders, confirm the cash collected.
   6. The job completes and shows what it paid.
   - **Problems along the way:**
     - Customer not answering: starts a wait timer and a message.
     - Wrong address.
     - Kitchen delay.
     - Cancel before pickup, with a reason.
     - Contact support.
6. **Earnings:**
   - Balance, cash in hand and the week's chart.
   - Cash out to Airtel Money or TNM Mpamba (minimum MK 5,000, no more than the balance).
   - Deposit cash, and the ledger.
7. **Jobs:** history for today, this week or everything, and the detail of each job.
8. **Account:** profile and rating, vehicle, documents with their status, notifications, language, help chat and sign out.

## Taken from the eFood delivery-man app

- Online toggle.
- Order request card with timer.
- Slide to confirm.
- Order details and delivery statistics.
- Order history.
- Chat.
- Profile.
- Language.

## Improved over eFood

- Handover by code or QR scan.
- Item checklist at pickup.
- Cash limit and deposit.
- Problem flows.
- Mobile-money payouts.
- Document expiry.
