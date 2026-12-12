# Profile Email Privacy Implementation Plan

> **For agentic workers:** Required sub-skill: use executing-plans task by task, with tests first and independent review.

**Goal:** Tìm bạn shows only display name, photo and class; another account cannot read email from Firebase.

**Architecture:** Owner-only canonical `profiles/{uid}` retains email and private legacy fields. Authenticated `publicProfiles/{uid}` is a strict mirror of `uid`, `displayName`, optional `avatarId`, optional `className`; private fields never copied. Canonical creation remains transactional, followed by projection repair. Shared-field edits update both paths atomically and final-state Rules reject stale mirrors.

**Tech Stack:** Flutter/Dart, Firebase Auth, Firebase Realtime Database Rules, Firebase emulator, Node offline migration.

**Spec:** User's screenshot and instruction to show name/photo/class and keep email private. Historical room privacy spec remains under `docs/members/tv3/specs/2026-12-05-private-room-discovery.md`.

## Global constraints
- Preserve existing private-room admission/discovery policy and unrelated dirty work.
- No TV1 sending-email backend, billing, commit/push, or production changes in this phase.
- No full canonical rewrite; keep optional legacy fields and photo limits (140000 base64 characters).
- Existing display names are not rewritten from guesses about provenance. New automatic missing-name fallback is `Sinh viên`, not email local part.
- Flutter tests and Rules emulator must pass in a normal user terminal before production deployment. Agent environment may reject local WebSocket or fail emulator startup.

## Review focus
- Missing public projection: owner can repair it, strangers cannot read canonical fallback.
- Stale concurrent projection: Rules reject the whole atomic write; bounded reread/retry.
- Optional legacy avatar/class absent: migration preserves absence exactly.
- Contact preflight/QR/search/chat/room profile reads never request another user's canonical path.
- Unknown fields or private email/bio/description on public node fail, including nested and parent writes.

## Tasks
- [x] **Owner/private boundary:** add public store methods, safe projection serializer, canonical transaction then repair, mirrored profile/photo updates; update repository owner-vs-peer reads, public contacts and name-only search. Tests: `test/auth_contacts/repository_test.dart`, `test/app/tv1_integration_test.dart`.
- [x] **Consumers and legacy editors:** TV2/app and TV3 cross-user readers use public nodes. Legacy editors derive allowlisted projection from owner raw snapshot, patch canonical intended children and public node in one root write, retry once after permission-denied. Tests: `test/realtime_chat/profile_privacy_test.dart`, `test/app/legacy_profile_projection_test.dart`, `test/study_community/firebase_room_gateway_projection_test.dart`.
- [x] **Rules and migration source:** owner-only canonical reads, strict public mirror rules; offline additive fail-closed planner only. Tests: `test/emulator/profile_privacy.test.mjs`, `test/emulator/profile_privacy_migration.test.mjs`, auth and room regression suites.
- [ ] **Runtime/release gate:** run full Flutter tests and emulator authorization suites in user terminal; fresh full-root backup, controlled-write backfill, verify projection coverage and canonical equality, compatible client rollout, publish exact tested Rules only with explicit authorization. No production Firebase changes yet.

## Release order
1. Back up fresh verified live root; keep exports outside repo. Confirm current shared Rules/private-room baseline.
2. Run offline planner on complete root export; inspect counts and allowlisted additive patch. Stop on malformed/conflicting records.
3. With controlled writes, apply only missing public projections, then fresh export to verify exact coverage/no private fields and no canonical subtree mutation.
4. Distribute compatible client; old clients that read global canonical `/profiles` will fail closed after restrictive Rules.
5. Publish only tested shared Rules after explicit approval and emulator success; smoke own email, other-user list, contacts/chat and private rooms.

The existing canonical name may itself be a user-chosen email-like string; no automatic rename can safely infer intent. New defaults never derive from email. The separate email delivery/OTP service remains TV1's responsibility.
