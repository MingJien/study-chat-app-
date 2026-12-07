# Private Room Admission Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Require owner approval for self-join/member invitations and permit direct acceptance only of a current owner's invitation.

**Architecture:** Add separate `roomJoinRequests` and `roomInvitations` RTDB records, shared by TV2/TV3 clients. A request/invitation is not membership. Enforce every state transition in RTDB Rules with authenticated identity and atomic updates where membership changes.

**Tech Stack:** Flutter/Dart, Firebase Auth + Realtime Database, Node built-in test runner and Firebase emulators.

**Spec:** `docs/members/tv3/specs/2026-12-05-private-room-admission.md`

## Global Constraints

- Keep real `study-chat-5da04` RTDB deny-all pending verified emulator security tests and independent review; do not deploy, commit, push, install a new backend or enable billing.
- Preserve pre-existing local changes and old admitted members. The emulator remains the default launch mode.
- Existing room directory/basic metadata remain visible to signed-in accounts, but member list and private content require actual membership.
- TV2 and TV3 must use identical record shapes/transitions; deputy is not owner for approval or bypass.

## Review Focus

- A stale owner invitation after owner transfer must not allow bypassing current owner approval.
- A departed inviter must not authorize an invitation acceptance.
- A client forging inviter/recipient/requester or a timestamp must fail.
- Concurrent duplicate requests/invitations must not overwrite provenance or grant membership.
- An account switch during a pending operation must not show another account's invitation/member state.

---

### Task 1: Authorization tests and shared wire contract

**Files:** Modify `test/emulator/chat.test.mjs`; create focused `test/emulator/room_admission.test.mjs`; modify `test/emulator/tv1_rules_structure.test.mjs` only if shape assertions need updating. Modify `lib/features/study_community/domain/study_community_contract.dart`, `lib/features/study_community/data/room_remote_gateway.dart`; add focused Dart parser/contract tests under `test/study_community/`.

**Interfaces:** `roomJoinRequests/$roomId/$uid` = `{uid, createdAt}`; `roomInvitations/$roomId/$inviteeUid` = `{inviterId, createdAt}`; timestamps are server-generated. Contract exposes request/cancel, invite/decline/accept, approve/reject and per-user admission status; gateway subscribes to own request/invitation and owner request list without reading entire private parents as outsider.

- [ ] Add emulator cases for request, cancel, owner approval/rejection, owner invite direct acceptance, member invite acceptance to pending, decline, leave/rejoin, unauthorized read/write and each Review Focus case; replace direct-self-join expectations in old suite without dropping content tests.
- [ ] Confirm tests fail under current Rules by running `firebase emulators:exec --only auth,database --project demo-classroom-tv2 "node --test test/emulator/chat.test.mjs test/emulator/room_admission.test.mjs"`; if CLI unavailable, record runtime tests blocked, not passing.
- [ ] Add typed Dart admission models/parsers and gateway watch methods; add/execute pure Dart parser tests where available.

### Task 2: Secure RTDB transitions

**Files:** Modify `firebase/database.rules.json`; verify against both emulator suites and structural test.

**Interfaces:** Only authenticated requester can create own request; only owner can approve/reject; only current member can create immutable invitation to an existing profile; recipient alone can decline or accept. An invitation from current owner yields member on recipient acceptance; ordinary member invite yields request; root multi-location write must atomically consume the source record before membership approval/acceptance succeeds. Preserve owner create, transfer/deputy and member leave.

- [ ] Add Rules with least-privilege reads and writes, strict known-field validation, identity/timestamp checks and atomic cross-path invariants. For membership-creation checks require a preexisting authorized request/invitation and matching postwrite deletion; for request deletion during approval require matching postwrite member. For direct owner invite consumption require matching recipient membership creation; for ordinary member invite consumption require matching pending request creation. Verify root/newData ancestry semantics with real emulator before deployment.
- [ ] Add explicit field allowlists for profiles, rooms and notices after checking all legitimate writers; email must match `auth.token.email` when present; retain accepted legacy avatar identifiers/fields. Extend `test/auth_contacts/firebase_rules.test.mjs` with positive legacy fields and negative forged/unknown cases.
- [ ] Run `node --test test/emulator/tv1_rules_structure.test.mjs` and both Firebase Auth+DB emulator suites. If CLI remains missing, do not call Rules verified or deploy them; pause release pending user-run tests.

### Task 3: Study community admission

**Files:** Modify `lib/features/study_community/data/room_repository.dart`, `lib/features/study_community/integration/firebase_database_room_gateway.dart`, `lib/features/study_community/presentation/room_detail_screen.dart`, `room_members_screen.dart`; relevant tests in `test/study_community/`.

**Interfaces:** `joinRoom` now requests approval, not membership; `cancelJoinRequest`, `inviteToRoom`, `acceptRoomInvitation`, `declineRoomInvitation`, `approveJoinRequest`, `rejectJoinRequest` take `roomId` and authenticated/current user identifiers, and honor session isolation. Acceptance/approval use gateway `updateMultiPath` for paired changes; status streams update detail and owner's pending list.

- [ ] First amend repository tests to assert pending instead of immediate membership, owner approval, owner/member invite differences, leave/rejoin, errors, busy/session transitions. Keep old membership-dependent setup explicit via owner-approved helper where needed.
- [ ] Implement minimal repository/gateway logic. Test pure Dart/in-memory and fake gateway behavior.
- [ ] Update detail button to `Tham gia` → `Chờ duyệt`, cancel/accept/decline states; add owner approval list and member invite picker using current profile/contacts data. Add widget tests for visibility, unauthorized states and error feedback.

### Task 4: Realtime chat admission integration

**Files:** Modify `lib/features/realtime_chat/data/group_tools.dart`, `lib/features/realtime_chat/presentation/group_members.dart`, `lib/app/chat_directory.dart` and any direct join/link entrypoints; relevant Flutter tests.

**Interfaces:** `ChatRepository.joinRoom` writes only own pending request; `addFriendsToRoom` writes invitations for chosen 1..20 friends. Shared admission methods use the same Task 1 schema and transitions; chat opens only when membership exists, never after a successful request/invitation write alone.

- [ ] Add tests for link join pending and no automatic chat navigation, friend-picker invitation instead of direct add, owner/member invitation distinction, existing member navigation and transfer/deputy preservation.
- [ ] Replace direct membership writes with request/invitation operations; update list/link labels to pending/private, ensure returned status and errors are visible. Update all callers that assume join means admission.
- [ ] Run focused Flutter tests and `flutter analyze --no-pub`; environment WebSocket 403 is a known execution block, not test success.

### Task 5: Independent security gate and delivery

**Files:** Update `docs/members/tv3/firebase-setup.md` with tested admission model and manual verification commands.

- [ ] Have independent security auditor verify Rules, cross-path races, read inheritance, owner transfer; have code reviewer inspect TV2/TV3 consistency and widget behavior.
- [ ] Fix concrete findings with focused tests; run both emulator suites, `flutter analyze --no-pub`, focused and full Flutter tests where environment permits. Exact emulator commands: `firebase emulators:exec --only auth,database --project demo-auth-contacts "node --test test/auth_contacts/firebase_rules.test.mjs"` and `firebase emulators:exec --only auth,database --project demo-classroom-tv2 "node --test test/emulator/chat.test.mjs test/emulator/room_admission.test.mjs"`.
- [ ] Report actual evidence and remaining blocks in Vietnamese. Keep production Rules deny-all until emulator tests and device E2E pass; no cloud deployment in this plan.
