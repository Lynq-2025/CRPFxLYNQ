# Manager Auth Flutter App (Supabase)

This is a Flutter Android-ready authentication starter for a **small set of manager users**.

## What is implemented

- Email + password sign-up/sign-in (no Google auth).
- `manager_login_keys` table for restricted onboarding.
- `manager_profiles` table containing:
  - manager name
  - member ID
  - profile image URL (required)
  - phone number
  - phone OTP enabled flag
- Storage bucket for profile images (`manager-profile-images`).
- RLS policies for profile isolation.
- `claim_manager_login_key` RPC to atomically:
  - validate login key
  - enforce email-to-key mapping
  - create/update manager profile
  - mark login key as used
- Optional phone OTP flow in-app (send + verify).

## Supabase project used

- Project ref: `oukptbvzxwclvykdxctt`
- URL: `https://oukptbvzxwclvykdxctt.supabase.co`

## Important dashboard settings

1. In Supabase Dashboard -> Auth -> Providers:
   - Email auth should be enabled.
   - Phone auth must be enabled for OTP.
2. Configure an SMS provider (Twilio/Vonage/etc.) for real phone OTP.
3. Rotate the seeded login keys before production.

## Local setup

Flutter CLI is not available in this environment, so run these on your machine:

1. Create Flutter scaffolding in this folder (if not already):
   - `flutter create .`
2. Install packages:
   - `flutter pub get`
3. Run on Android:
   - `flutter run --dart-define=SUPABASE_URL=https://oukptbvzxwclvykdxctt.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_viKvG_n77w-k7HNeoYrbzA_kkp7qCpH`

## Test flow

1. Sign up with one of the seeded emails:
   - `arrya.manager@example.com`
   - `member2@example.com`
2. Login and complete onboarding:
   - enter the login key
   - upload profile image
3. Confirm profile page shows:
   - name
   - member ID
   - profile image
4. (Optional) test OTP:
   - send OTP to phone
   - verify OTP code

## Seeded demo login keys

- `ARRYA-001-KEY` -> `arrya.manager@example.com`
- `MGR-002-KEY` -> `member2@example.com`

Replace these with your real manager login keys before release.
