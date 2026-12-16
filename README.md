# Horizon

Inventory, procurement, progress reports, and equipment booking for the Horizon rocketry team. The Android app is built with Flutter. Supabase provides authentication, PostgreSQL, and private photo storage.

## Download Horizon v2.0.0

- [Universal APK](https://github.com/kavishraval8-RKT/Horizon_app/releases/download/v2.0.0/Horizon.apk) for most Android devices
- [ARM64 APK](https://github.com/kavishraval8-RKT/Horizon_app/releases/download/v2.0.0/Horizon-arm64.apk) for 64-bit ARM devices

Both APKs are signed. See the [v2.0.0 release notes](https://github.com/kavishraval8-RKT/Horizon_app/releases/tag/v2.0.0) for update and sign-in details.

## Run Horizon

1. Create a Supabase Free project. In the SQL Editor, run the [Horizon schema migration](supabase/migrations/20261130000000_horizon.sql) against a fresh project.
2. In **Authentication → Users**, create a user with email and password and confirm the email. New users have no app access until a project admin activates their profile. In the SQL Editor, replace the example address and run:

   ```sql
   update public.profiles
   set name = 'Horizon Admin', role = 'admin', active = true
   where id = (select id from auth.users where email = 'you@example.com');
   ```

   For team members, use `role = 'member'`. Set `active = false` to revoke Horizon access.

3. Copy your project URL and **publishable** key from the Supabase Connect panel into `horizon_app/supabase.local.json`. The file is ignored by Git.

   ```json
   {
     "SUPABASE_URL": "https://your-project.supabase.co",
     "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_your_key"
   }
   ```

4. From `horizon_app`, run:

   ```bash
   flutter pub get
   flutter run --dart-define-from-file=supabase.local.json
   ```

   In Android Studio, put `--dart-define-from-file=supabase.local.json` in the Flutter run configuration’s additional run args.

## What it does

| Tab | Members | Admins |
|---|---|---|
| Inventory | Search, check out, return, and report damage | Add, edit, archive, and restock parts |
| Progress | Submit and view their own reports | Review reports from the team |
| Requests | Ask for purchases and track status | Update procurement status |
| More → Ledger | | See stock activity and private photos |
| More → Team members | | Create a login, optionally assign an RFID card, and manage profile status |
| Home | Edit their profile and review personal attendance, checked-out items, recent requests, and progress | View the team attendance summary and record check-ins and check-outs |
| More → Services | Book shared equipment and cancel their own reservations | Manage equipment and cancel any reservation |
| More → Account | Edit display name, change password, and choose appearance | |

Stock changes and their ledger entries commit in one transaction. The stock function locks the affected items before checking availability and holdings. PostgreSQL rejects overlapping time slots for the same equipment. Row-level security and restricted database grants enforce membership and admin permissions.

Attendance uses Horizon accounts and Supabase. Apply the [attendance migration](supabase/migrations/20261216000000_attendance.sql) after the base schema. Admins can record attendance from the app. Existing [Attendee](https://github.com/kavishraval8-RKT/attendee-v2) records require a readable MongoDB export and a mapping to Horizon member accounts. Use the [Attendee terminal connection guide](hardware/attendance_reader/README.md#connect-an-existing-attendee-v2-terminal) to reuse the installed firmware.

Use the [attendance reader bench test](hardware/attendance_reader/README.md) to wire the original NodeMCU and verify that the RC522 can read a card.

Apply the [team member creation](supabase/migrations/20261218000000_team_member_creation.sql) and [profile status](supabase/migrations/20261218010000_team_profile_status.sql) migrations after the attendance cards migration, then deploy the [add-team-member Edge Function](supabase/functions/add-team-member/index.ts). Admins create a login under **More → Team members → Add team member**. Horizon displays the initial password on the confirmation screen for the administrator to share privately. Admins can change **Profile active** from the team list and assign cards later under **Home → Manage attendance → Cards**. Inactive members lose Horizon access and their assigned cards stop recording attendance until the profile is active again.

Apply the [ledger photo migration](supabase/migrations/20261216010000_ledger_photo_limits.sql) before deploying the matching app. The private bucket accepts up to 5 MiB per photo. Each member can reserve up to 20 photo paths per rolling 24 hours and have up to 20 unfinished photos at a time. A reservation lasts 30 minutes. Admins can remove unattached uploads older than 24 hours from the Ledger.

## Verify

- Run `flutter test` and `flutter analyze` from `horizon_app`.
- Run [stock and booking checks](supabase/tests/stock_and_bookings.sql) in a test project with the schema applied. The checks create temporary fixtures inside a transaction and roll them back.

The former PocketBase server files in `backend/` are retained for reference. Its automatic progress reminder emails require a separate Supabase email job.
Keep any legacy PocketBase database and credential backups offline and outside the repository. They can contain member records and authentication material.

## Release Android

1. Increase the release version and Android build code in `horizon_app/pubspec.yaml`. Use the same build code for both APKs and keep it above the code of every published variant.
2. Run `bash horizon_app/build_release.sh` from the repo root. It uses your local Supabase configuration and the existing release keystore.
3. Create a matching GitHub release tag and attach `horizon_app/dist/Horizon.apk` and `horizon_app/dist/Horizon-arm64.apk`. Members using a previous build will need the update and a Supabase account.

Android release builds require `horizon_app/android/key.properties` and the release keystore it points to. Keep both files outside version control.

[Android releases](https://github.com/kavishraval8-RKT/Horizon_app/releases)
