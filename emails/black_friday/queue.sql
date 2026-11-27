-- Black Friday 2026 ("Blueberry Friday") — queue the iOS-only free audience into email_events.
-- Run the PREVIEW (bottom, read-only) first, then the INSERT once. Safe to re-run: anyone who
-- already has a black_friday row is skipped (that includes test recipients).
--
-- Audience
--   * iOS only: the App Store offer code can't be used on Android. There is no platform column,
--     so platform comes from auth.sessions.user_agent: iOS = darwin / cfnetwork / iphone,
--     Android = okhttp / android. Users with any Android session are left out.
--   * Free: no live production subscription (same rule as pro_50_off). Apple's offer is for new
--     and expired subscribers only, so current subscribers couldn't redeem it anyway.
--   * Emailable: subscribed + newsletter_enabled (it's an offer), not @example.com, not Apple
--     private relay (the sender would skip them), not internal test accounts.
--
-- Stagger (DAILY_SEND_CAP = 95 over a rolling 24 h, shared with welcome emails)
--   * day 0 (now): 90 minus whatever was sent in the last 24 h
--   * then up to 90 every 25 h after that, until everyone is queued
--   25 h keeps each batch clear of the previous one's 24 h window (a batch takes ~45 min to send).

with params as (
  select now() as day0_at,
         interval '25 hours' as step,
         greatest(0, 90 - (select count(*) from public.email_events
                           where status = 'sent' and sent_at > now() - interval '24 hours'))::int as day0_count,
         90 as per_day
),
platforms as (
  select s.user_id,
         bool_or(s.user_agent ~* '(darwin|cfnetwork|iphone)') as has_ios,
         bool_or(s.user_agent ~* '(okhttp|android)') as has_android
  from auth.sessions s
  group by s.user_id
),
audience as (
  select u.id as user_id, u.email as recipient,
         row_number() over (order by p.last_seen_at desc nulls last, u.created_at, u.id) as rn
  from auth.users u
  join public.profiles p on p.id = u.id and p.deleted_at is null
  join platforms pl on pl.user_id = u.id and pl.has_ios and not pl.has_android
  left join public.email_preferences ep on ep.user_id = u.id
  where coalesce(trim(u.email), '') <> ''
    and u.deleted_at is null
    and lower(u.email) not like '%@example.com'
    and lower(trim(u.email)) not like '%@privaterelay.appleid.com'
    and coalesce(ep.subscribed, true)
    and coalesce(ep.newsletter_enabled, true)
    and lower(u.email) not in ('8mayday8@googlemail.com', 'testaddress198@gmail.com', 'test@123.com')  -- internal test accounts
    and not exists (
      select 1 from public.subscriptions s
      where s.user_id = u.id and s.environment = 'production'
        and s.status in ('active', 'trial', 'canceled') and s.current_period_end > now()
    )
    and not exists (
      select 1 from public.email_events e where e.user_id = u.id and e.email_type = 'black_friday'
    )
),
batched as (
  select a.*,
         case when a.rn <= params.day0_count then 0
              else ceil((a.rn - params.day0_count) / params.per_day::numeric)::int end as batch_day
  from audience a cross join params
)
insert into public.email_events (user_id, email_type, recipient, status, scheduled_for, metadata)
select b.user_id, 'black_friday', b.recipient, 'pending',
       params.day0_at + b.batch_day * params.step,
       jsonb_build_object('campaign', 'black_friday', 'batch_day', b.batch_day)
from batched b cross join params;


-- ─── PREVIEW (read-only): per-batch counts with send times in IST ───────────────
-- Replace everything from "insert into" down with:
--
-- select b.batch_day,
--        to_char((params.day0_at + b.batch_day * params.step) at time zone 'Asia/Kolkata', 'DD Mon HH24:MI') || ' IST' as send_from,
--        count(*) as emails
-- from batched b cross join params group by 1, 2 order by 1;

-- ─── MONITOR ───────────────────────────────────────────────────────────────────
-- select metadata->>'batch_day' as day, status, last_error, count(*)
-- from public.email_events where email_type = 'black_friday'
-- group by 1, 2, 3 order by (metadata->>'batch_day')::int nulls first, 2, 3;

-- ─── PAUSE the rest ────────────────────────────────────────────────────────────
-- update public.email_events set status = 'skipped', last_error = 'paused'
-- where email_type = 'black_friday' and status = 'pending';
