# Study Chat system fixes implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans; use test-first cycles and review each slice.

**Goal:** Verify and complete authorized room/chat actions and responsive message/email interactions on existing `fix-syterm`.

**Architecture:** Preserve existing branch fixes. Add app-shaped emulator tests at RTDB boundary; patch only demonstrated client/rules mismatches. Independently audit UI and auth request state.

**Tech Stack:** Flutter/Dart 3.47.7; Firebase Auth/RTDB emulator; Node 24; GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-14-system-fixes-design.md`

## Global constraints
- Keep canonical membership and author/owner/deputy checks; never grant global read/write.
- No live Firebase or Functions deployment, APK release, migration, secrets or personal data access.
- Do not overwrite existing branch work or stage `lib/features/auth_contacts/evidence/`.

## Review focus
- Atomic root PATCH can deny an otherwise-valid vote/close/pin when activity leaf fails; test rollback.
- Legacy `closed:false` and `recalled:false` differ from absent flags; test true/false/absent.
- Legacy canonical membership without reverse mirror can deny role changes; test without auto-migrating live data.
- Long-press on narrow scaled screen may hide controls; test visible/reachable copy/delete/recall capabilities.
- Concurrent slow email replies may overwrite newer state; test delayed/out-of-order responses.

### Task 1: Preserve baseline and guard release
**Files:** `.github/workflows/android-release.yml`; `test/workflows/android_release_guard.test.mjs` if needed.
- [ ] Verify branch baseline/status and workflow triggers.
- [ ] Write a failing workflow guard test against branch push signing.
- [ ] Remove branch-push signed release trigger, gate job to tag/manual only.
- [ ] Run guard test; inspect workflow diff.

### Task 2: Test authorization paths
**Files:** `test/emulator/chat.test.mjs`, `test/emulator/room_admission.test.mjs`, optionally focused new test file; client files only for proven failures.
- [ ] Add app-shaped atomic vote/close/pin tests for authorized roles, outsiders, rollback and legacy flags; run against isolated emulator in CI if local environment blocks.
- [ ] Add discovery private→public→private and role/mirror legacy test; preserve denials.
- [ ] Fix only reproduced client mismatch with narrowly scoped failing test first, then rerun.

### Task 3: Refine message controls
**Files:** `lib/features/realtime_chat/presentation/message_actions.dart`, `chat_screen.dart`, targeted widget tests.
- [ ] Characterize current 320px/text-scale-2 long press, bubble and copy behavior in failing widget tests.
- [ ] Ensure labeled bounded action sheet, copy distinct from text selection, lighter outgoing blue fill/dark border.
- [ ] Run scoped widget tests, format changed Dart only.

### Task 4: Protect email requests
**Files:** `lib/features/auth_contacts/data/http_account_email_gateway.dart`, relevant presentation/backend files and targeted tests.
- [ ] Characterize slow/duplicate registration, reset and verification paths with controlled futures and malformed replies.
- [ ] Fix only demonstrated stale or duplicate request behavior; maintain timeout, rate limits and security.
- [ ] Run scoped Dart/backend tests; report provider latency uncertainty.

### Task 5: Review and verify branch
**Files:** existing `.github/workflows/fix-syterm.yml` if test inclusions required; report artifact.
- [ ] Run local static/backend/Flutter checks where supported, inspect failures honestly.
- [ ] Obtain code/security review and resolve important issues.
- [ ] Commit scoped changes, push normal fast-forward `fix-syterm`; observe exact SHA CI via browser UI.
- [ ] Record evidence, remaining gaps and separate Rules deployment decision.
