# Black Friday 2026 ("Blueberry Friday") — Email Campaign

Black Friday offer to **iOS free users**: 80% off the first year of Gud For Us Pro (annual
plan), through an App Store offer code. The pun: ~~Black~~ Blueberry Friday (our mascot is
a blueberry).

## Status

**Built, not sent.** Branch `email/black-friday`. Needs the founder's OK to merge into
`production`, deploy `send-pending-emails`, send a test, then queue.

## The offer (App Store Connect, created 27 Nov 2026)

- Product `yearly_v2` (full-price annual, group "Premium"), **not** `yearly_v2_offer`.
- Offer "Black Friday 2026 - 80% off yearly": pay up front for 1 year, then renews at the
  regular price. Eligible: new and expired subscribers. Brand-new users get the 3-day free
  trial first, then the offer price.
- Custom code `BLACKFRIDAY80`, 500 redemptions, Apple expiry **3 Dec 2026**. The copy says
  **"Ends Tuesday, 1 December"** for a buffer.
- Example prices: US $5.99 (regular $29.99), India ₹399 (₹1,999), UK £4.99 (£24.99). Some
  countries differ slightly (e.g. some euro countries may be €6.99, ~77% off), so the email
  never shows a price, only "80% off".
- **Redeemed only by link:**
  `https://apps.apple.com/redeem?ctx=offercodes&id=6755870992&code=BLACKFRIDAY80`.
  Custom codes can't be typed into the App Store and the app has no redeem sheet, so the
  email never asks anyone to enter the code. Every button and both images use this link.
  It must be opened on an iPhone.

## Template

- **Source**: `email.html`, built by `gud-for-us-app/email-campaigns/black-friday/build.py`
  (offer values are constants at its top; head and footer copied from `new_look`). Embedded
  in `shared/email-templates.ts` as `BLACK_FRIDAY_TEMPLATE`, rendered by
  `renderBlackFridayEmail`.
- **Subject**: `It's not Black Friday. It's Blueberry Friday.`
- **Preheader**: `80% off a year of Gud For Us Pro. One tap on your iPhone, no code needed.`
- **Variables**: `{{name}}` (intro), `{{unsubscribe_url}}` (footer).
- **Email type**: `black_friday`, gated on `newsletter_enabled` (it's an offer).

Layout: logo → hero image (dark card, "~~Black~~ Blueberry Friday.", the blueberry saying
"Boop me for 80% off!") → intro → offer card ("80% off Gud For Us Pro" / "Your first year
of Pro, annual plan" / **Claim 80% off on iPhone →** / no-code-needed line / "Ends Tuesday,
1 December." / small print) → what Pro gets you → closing image ("Serious face. Seriously
80% off.") → button again → standard footer.

## Assets

| URL | Size |
|---|---|
| `/email/black_friday/black_friday_1.jpg` — hero | 1200×1281, ~104 KB |
| `/email/black_friday/black_friday_2.jpg` — closing | 1200×567, ~41 KB |
| `/email/black_friday/blueberry_happy.png` — mascot, arms up, transparent | 640×591, ~285 KB |
| `/email/black_friday/blueberry_neutral.png` — mascot, straight face, transparent | 628×640, ~201 KB |

Set in the app's fonts (DM Serif Display, Outfit) and rendered from HTML with headless
Chromium (kit: `gud-for-us-app/email-campaigns/black-friday/art/`). The mascots are the
founder's transparent renders, also published as transparent PNGs (above) for reuse
in other emails and pages. The JPEG slices' corners are exactly `#F0EFEA`, so the slices stack with no
seams. **They must be live on gudforus.com before any send.**

## Audience (`queue.sql`)

- **iOS only.** There's no platform column, so it uses `auth.sessions.user_agent`:
  iOS = `darwin|cfnetwork|iphone`, Android = `okhttp|android`; anyone with an Android
  session is left out. Android gets no discount today (Play promo codes can't discount a
  subscription; that's a separate app update).
- **Free**: no live production subscription (same rule as `pro_50_off`).
- **Emailable**: `subscribed` + `newsletter_enabled`, no Apple private relay (the sender
  skips them), no `@example.com`, no internal test accounts, no existing `black_friday` row.
- 27 Nov 2026 preview: **209 people** — 87 at 19:25 IST on 27 Nov, 90 on 28 Nov (20:25),
  32 on 29 Nov (21:25).

## How to send

1. Merge `email/black-friday` into `production` (images + function source) and wait for
   Amplify; check both image URLs return `200 image/jpeg`.
2. Deploy from a clean `production` checkout:
   `supabase functions deploy send-pending-emails --project-ref ihichdejyaeignzbnfgb --no-verify-jwt --import-map supabase/functions/import_map.json --workdir <checkout>`
3. Test send to the founder (SOP step 7) with `email_type = 'black_friday'`; open it on an
   iPhone and tap the button.
4. Run the preview in `queue.sql`, then the insert once.
5. Monitor / pause with the queries at the bottom of `queue.sql`.

## Push nudge (after the emails are sent)

The app can't open https links from a push (`handleDeepLink` only handles `gudforus://`),
so the push just points people at their inbox. Only to users whose `black_friday` email
row is `sent`:

```sql
insert into public.notifications (user_id, title, body, data, notification_type, status, scheduled_for)
select e.user_id,
       'Black Friday: 80% off Pro 🖤',
       'Check your email to get your Black Friday offer. Ends 1 Dec.',
       jsonb_build_object('campaign', 'black_friday_2026_ios', 'deep_link', 'gudforus://dashboard'),
       'announcement', 'pending', now()
from public.email_events e
join public.profiles p on p.id = e.user_id and p.expo_push_token is not null
where e.email_type = 'black_friday' and e.status = 'sent'
  and not exists (select 1 from public.notifications n
                  where n.user_id = e.user_id and n.data->>'campaign' = 'black_friday_2026_ios');
```

Check the `notifications` status values `send-pending-notifications` picks up before
running it.
