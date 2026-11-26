# OfferCheck – rates Uber Eats & Deliveroo offers (no subscription)

Reads the offer card on your screen, scores it against **your** £/mile and £/hour
minimums (separate peak and off-peak standards), and shows the verdict on a floating
Picture-in-Picture card over your driver app. It can also read the verdict out loud.
Also includes shift tracking, your last 500 offers with daily averages, and a papers
vault with expiry reminders. Everything stays on your phone: screen frames are read
on-device and never saved or uploaded.

## What you need
- **A Mac with Xcode 15 or newer.** iPhone apps can only be built on a Mac. If you
  don't have one, a rented cloud Mac (e.g. MacinCloud) works.
- An Apple ID. A **free** account can install the app, but it expires every 7 days
  (just press Run again). If Xcode won't let a free account use **App Groups**, you'll
  need the paid Apple Developer Program (£79/yr).
- iPhone on iOS 16+.

## Build it
1. `brew install xcodegen`
2. In this folder, open `project.yml` and change:
   - `BASE_BUNDLE_ID` → something unique, e.g. `com.yoursurname.offercheck`
   - `APP_GROUP` → `group.com.yoursurname.offercheck`
3. Run `xcodegen`, then open `OfferCheck.xcodeproj`.
4. For **both** targets (OfferCheck and OfferReader): Signing & Capabilities → choose
   your Team. Make sure App Groups shows your group ticked on both.
5. Plug in your iPhone, pick it as the destination, press ▶ Run.
6. On the phone: Settings → General → VPN & Device Management → trust your developer
   profile (first time only).

## Using it on shift
1. Open OfferCheck → **Live** tab.
2. **Start** shift tracking (allow location "Always" – this keeps the app awake).
3. Tap the **broadcast button** → choose *OfferCheck Reader* → Start Broadcast.
4. Tap **Float** (or just switch apps – the card floats on its own).
5. Open Uber Eats / Deliveroo. When an offer pops up you get stars + a verdict.
6. Stop the broadcast from the red status-bar pill or Control Centre when you finish.

Set your minimums in the **Standards** tab. Swipe offers in the **Offers** tab to
correct "Taken / Passed" if the app guessed wrong.

## Files
| File | What it does |
|---|---|
| `Shared/OfferParser.swift` | Pulls fare, miles and time out of the screen text. **Tweak here if Uber/Deliveroo change their layout.** |
| `OfferReader/SampleHandler.swift` | Screen-broadcast extension: on-device text reading, detects offers and accept/pass. |
| `App/Scorer.swift` | Star rules. |
| `App/PiPController.swift` | The floating card. |
| `App/OfferMonitor.swift` | Glue: receives offers, rates, saves, speaks. |
| `App/DocumentsStore.swift` | Papers vault, reads expiry dates, reminders. |

## Things to know
- **First build:** I couldn't compile this on a Mac, so expect to fix a couple of
  small errors on the first build. Paste them to Claude and they're quick fixes.
- **Accept/pass detection is a guess.** It looks for "head to / pick up / navigate"
  screens after an offer. You can correct it with a swipe.
- **Deliveroo often doesn't show a time**, so time is estimated from your average
  speed and wait per stop (Standards tab). Estimated times show "≈" / "(est)".
- If the reader stops working mid-shift, iOS may have killed it for memory. Change
  `.accurate` to `.fast` in `SampleHandler.swift`.
- Uber and Deliveroo don't officially allow third-party tools that read their apps,
  so using one carries a small risk to your account (the same applies to the paid apps).
- Don't look at the phone while you drive. Leave the voice on and glance only when
  you've stopped.
