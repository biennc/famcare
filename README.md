# FamCare — Sổ Sức Khỏe Gia Đình

Family health record MVP: upload PDF lab results, AI explains indicators in Vietnamese, trend charts, medication / re-examination reminders, family sharing.

Built outside work hours, brand-new code. No HeySheep / Pathomics code or data.

## Stack

- Flutter (app)
- Supabase (Postgres, Auth, Storage) — free tier, no card needed
- Gemini (AI extraction / explanation, week 2+)

## Week 1 — Supabase setup

1. Create a free Supabase project named `famcare`, region Singapore.
2. Run `supabase/supabase-schema.sql` in SQL Editor — 6 tables with Row Level Security:
   `families`, `family_members`, `lab_results`, `lab_indicators`, `medications`, `reminders`.
3. Create a private Storage bucket `lab-results`.
4. Copy `flutter-starter/` over a project created with `flutter create`, add a local `.env` with `SUPABASE_URL` and `SUPABASE_ANON_KEY`, then `flutter pub get` and `flutter run`.

Full steps: [docs/week1-checklist.md](docs/week1-checklist.md)

## Security

- Never commit `.env` or real Supabase keys. `.env` is git-ignored.
- RLS is the real boundary: a user only sees families they created or belong to.
- `lab_results` status flow: pending → processing → ready → verified. AI returns JSON, the user confirms before saving.

## Status

Week 1: Supabase schema + Flutter starter. Week 2: PDF upload, Gemini extraction, confirmation screen.
