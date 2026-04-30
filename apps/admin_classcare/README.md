# admin_classcare

ClassCare Admin portal (Flutter) for reviewing reports, triage updates, and case resolution.

## 🚀 QUICK START - DEFAULT LOGIN CREDENTIALS

> ⚠️ **IMPORTANT** - PLEASE READ ⚠️

### 📧 Admin Account
```
Email:    admin3@classcare.com
Password: 123456
```

**👉 Use these credentials to log in to the admin portal.**

---

## Overview

This workspace contains:

1. Admin login page for authenticated staff.
2. Dashboard summary for overall report metrics.
3. New Reports queue with filters and priority flags.
4. Report detail modal with AI reanalyze and status update actions.
5. Edge function source in `indes.ts` and entry proxy in `index.ts`.

## Main Features

1. Real-time report stream from Supabase.
2. Segmented queues: Action Required, In Review, Auto Closed by AI.
3. AI-assisted reanalysis from report detail modal.
4. Admin status updates: Submitted, In Review, Resolved, Closed.
5. Optional admin comments when finalizing a case.

## Repository Structure

1. `lib/admin/` admin UI pages and modal components.
2. `lib/services/ai_service.dart` admin-side reanalyze client.
3. `lib/main.dart` app bootstrap and routes.
4. `indes.ts` moderation edge logic source.
5. `index.ts` edge entry alias for standard deployments.

## Requirements

1. Flutter SDK (stable channel).
2. Supabase project with `reports` table.
3. Supabase Edge Function named `moderate-report`.
4. LLM API-compatible provider for moderation logic.

## Configuration

`lib/main.dart` supports compile-time values via `--dart-define`:

1. `MY_SUPABASE_URL`
2. `MY_SUPABASE_KEY`

Example:

```bash
flutter run \
	--dart-define=MY_SUPABASE_URL=https://your-project.supabase.co \
	--dart-define=MY_SUPABASE_KEY=your-anon-key
```

## Edge Function Secrets

Set these before deploying moderation:

1. `MY_SUPABASE_URL`
2. `MY_SUPABASE_KEY`
3. `MY_LLM_API_KEY`
4. `MY_LLM_MODEL` (optional)
5. `MY_LLM_BASE_URL` (optional)

## Local Development

```bash
flutter pub get
flutter run
```

## Quality Checks

```bash
flutter analyze
flutter test
```

## Operational Notes

1. `index.ts` imports `indes.ts` so deployments expecting `index.ts` still work.
2. AI reanalyze updates urgency and summary; final status is controlled by admin.
3. Auto-closed cases are visible as a dedicated section in New Reports.

## Production Hardening Checklist

1. Restrict admin auth with role validation (not just sign-in success).
2. Move fallback Supabase credentials out of source code.
3. Add audit log table for status transitions and moderator identity.
4. Add rate limits for reanalyze calls.
5. Add integration tests for status workflow boundaries.

## References

1. Flutter docs: https://docs.flutter.dev/
2. Supabase docs: https://supabase.com/docs
