# Private Room Discovery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hide all room metadata/catalogs from strangers while preserving member/invitee discovery and exact-code admission requests.

**Architecture:** Keep canonical RTDB records and add two private per-user boolean reverse indexes. Derive visible-room streams from own indexes and individually authorized metadata leaves; canonical membership/invitation checks remain the only authorization source. Supply an offline additive backfill planner, with actual cloud migration separately authorized.

**Tech Stack:** Flutter/Dart, Firebase Auth + Realtime Database, Node built-in test runner; no new runtime dependencies/backend/billing.

**Spec:** [Private room discovery](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/docs/members/tv3/specs/2026-12-05-private-room-discovery.md).

## Global constraints
- No cloud deployment, production data changes, commit or push without explicit user authorization; preserve existing dirty work.
- No backend/billing/dependencies. Preserve canonical IDs, members, owner/deputy roles and all existing chat data.
- `/userRoomMemberships/{uid}/{roomId}=true`; `/userRoomInvitations/{uid}/{roomId}=true`; each UID parent readable only by itself.
- No global room read or public fallback. Pending requester is not a member/invitee and gets no metadata.
- Invitation metadata privilege requires its inviter still be a member. Owner-direct classification uses current canonical owner.
- Exact-code RTDB request success leaks one-bit existence; never claim this design eliminates that oracle.
- Migration is a release gate, not a blocker for local implementation. No credential discovery or Admin apply in this work.

## Review focus
1. Removed membership/invitation while a leaf listener is active must remove metadata and not poison remaining list streams (Tasks 2–3).
2. An old-account callback must not populate a new account's directory or private roster (Tasks 2–3).
3. An ordinary-member invitation consumed to a request must stop catalog visibility but preserve known-code pending/cancel UX (Tasks 2–3).
4. Standalone index writes, canonical deletes and owner transfer must not leave dangling or forged grants (Task 1).
5. Partial/stale exports and old clients cannot be silently treated as migrated; maintain fail-closed release gate (Tasks 4–5).

## Task 1: Rules and authorization proofs
**Owner:** Rules/security worker. **Files:** [database.rules.json](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/firebase/database.rules.json), [room_admission.test.mjs](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/test/emulator/room_admission.test.mjs), [chat.test.mjs](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/test/emulator/chat.test.mjs). Create a focused room-discovery emulator suite if separation improves readability.

**Interfaces:** Consumes canonical paths and the two exact reverse paths from the spec. Produces server-enforced access and atomic maintenance contracts shared by both clients.

- [ ] Add failing runtime tests: authenticated stranger denied `/rooms`, leaf metadata, shallow/query attempts; member and effective invitee allowed metadata, invitee denied roster/messages/notice; another UID index denied.
- [ ] Test reverse forgery, wrong boolean, isolated canonical creation/deletion without matching index, isolated deletion of a still-live index, plus all valid create/invite/accept/decline/approve/leave transitions. Include stale inviter and ownership transfer without index changes.
- [ ] Remove parent room read, grant only canonical-qualified leaf read, and enforce reverse matching in both directions against final post-write state. Put deletion requirements in `.write`, not only `.validate`; retain all previous admission validation.
- [ ] Update existing runtime fixtures to write indexes atomically. Execute full Auth+RTDB emulator suites through documented functioning tooling; record counts and failures, do not replace runtime proofs with shape assertions.
- [ ] Request independent security review of this diff; no deployment/commit.

## Task 2: TV3 indexed room streams
**Owner:** TV3 worker. **Files:** [room_remote_gateway.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/features/study_community/data/room_remote_gateway.dart), [firebase_database_room_gateway.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/features/study_community/integration/firebase_database_room_gateway.dart), [room_repository.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/features/study_community/data/room_repository.dart), [room_remote_gateway_test.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/test/study_community/room_remote_gateway_test.dart), [membership_test.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/test/study_community/membership_test.dart), and affected study-community presentation tests.

**Interfaces:** Replace `watchRoomsMap()` with `Stream<Map<String,Object?>> watchOwnMembershipIndex(String uid)`, `watchOwnInvitationIndex(String uid)` and `Stream<Map<String,Object?>?> watchRoomMap(String roomId)` (confirmed TV3 worker contract). Keep public `watchRooms()` as visible-room collection. Add `Future<void> requestRoomByCode(String roomId,{required String currentUserId})` for a validated known code without requiring cached room metadata; cancellation must likewise work with a known code.

- [ ] Add failing tests for empty/mixed own indexes, no global rooms subscription, member+invite union, per-leaf errors, revoked room eviction, pending invite acceptance, and old-user late callback isolation.
- [ ] Replace the `_roomsSub` global-catalog sentinel and per-room list-dependent assumptions with own-index subscriptions and per-room metadata subscriptions; subscribe only to eligible private member/notice streams.
- [ ] Add reverse writes to create/invite/accept/decline/approve/leave and keep in-memory preview admission semantics consistent. A consumed ordinary invite becomes pending, not membership or a metadata grant.
- [ ] Allow exact-code request/status/cancel without `_requireRoom`; keep private actions membership-gated and no global fallback.
- [ ] Run `flutter test test/study_community` and affected app tests; record outcome; no commit.

## Task 3: TV2 directory, inbox and join page
**Owner:** TV2 worker. **Files:** [chat_directory.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/app/chat_directory.dart), [chat_repository.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/features/realtime_chat/data/chat_repository.dart), [group_tools.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/features/realtime_chat/data/group_tools.dart), [group_members.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/lib/features/realtime_chat/presentation/group_members.dart), [room_admission_test.dart](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/test/realtime_chat/room_admission_test.dart), and affected app tests.

**Interfaces:** Existing `roomInvitationUpdates`, `roomInvitationAcceptance`, `roomRequestApproval` maps gain corresponding exact reverse paths. `ChatRepository.joinRoom(String cid)` no longer performs GET `/rooms/{cid}` as outsider preflight. Directory subscribes to own member+invite IDs; `_rooms()` inbox to own member IDs only.

- [ ] Add failing update-map assertions and tests for indexed-only directory/inbox, empty sets, single revoked leaf, account change, and stranger code-page request without metadata GET.
- [ ] Implement index streams and per-leaf metadata; distinguish pending/expired invitation states without displaying unauthorized metadata. Generic known-code page must be usable before any room metadata read is allowed.
- [ ] Maintain reverse writes for both creation entry points and every group membership/invitation transition. Preserve role/owner-transfer updates and clear departed-room cache appropriately.
- [ ] Change obsolete leave copy that promises re-entry through a public room list; retain code input/link navigation.
- [ ] Run `flutter test test/realtime_chat test/app`; no commit.

## Task 4: Offline additive migration planner
**Owner:** Design/migration worker. **Files:** [room_discovery_migration.mjs](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/tools/room_discovery_migration.mjs), [room_discovery_migration.test.mjs](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/test/emulator/room_discovery_migration.test.mjs).

**Interfaces:** `planRoomDiscoveryMigration(snapshot)` returns `{summary:{dryRun:true,rooms,memberships,invitations,additions},updates:{'userRoomMemberships/uid/roomId':true,...}}`. Input is an authorized full RTDB root JSON export including profiles, rooms, members, invitations and existing indexes. CLI: `node tools/room_discovery_migration.mjs <export.json>` prints counts only; `--patch-out <new-local-patch.json>` explicitly writes a new missing-only patch. No apply mode, network, credentials or overwriting existing files.

- [x] Write tests and observe RED (missing module) for additions-only, immutability, partial/full coverage, idempotence, wrong/orphan indexes, malformed IDs, nonexistent profiles/rooms, owner contradictions, stale inviter, already-member invitee and malformed timestamp.
- [x] Implement pure validation/planning plus offline dry-run CLI. Fail closed before emitting any patch on contradiction; no canonical data or deletion writes.
- [x] Run `node --test test/emulator/room_discovery_migration.test.mjs`: initial implementation passes 18/18.
- [x] Add CLI boundary tests for no default output file, no metadata leakage, exclusive output creation and rejecting `--apply`; latest run passes 21/21 with fixtures under the conversation artifact scratch directory.
- [x] Review planner fail-closed behavior and document authorized full-root export/backup and maintenance-cutover requirements. Real stale records require operator review, not silent deletion. Keep exports/patches outside the repository; the operator must attest completeness because an absent subtree cannot prove the database is genuinely empty.

## Task 5: Integration and release gate
**Owner:** Coordinator plus independent reviewer.

- [ ] Compare actual gateway signatures to this plan/spec, fix documentation drift, and statically search all Dart sources for global `/rooms` watches/GETs; only leaf reads and push-key generation may remain.
- [ ] Run `flutter analyze`, `flutter test`, migration tests, and full functioning emulator suites with latest combined files; independent code/security review must inspect the composed change. Prior test counts are baseline only.
- [ ] Do not bypass the agent CLI Node 26 fetch-dispatcher/tooling restriction; when necessary ask user to run documented emulator commands in their functioning terminal and preserve evidence.
- [ ] Confirm no production credentials accessed, no cloud writes/deployment, no commit/push and no unrelated dirty work overwritten.
- [ ] Explain user-facing result and remaining release gate: explicit user authorization for privileged backup/export/apply, resolve anomalies, pause mutations (or separately review catch-up mechanism), apply additive patch, verify fresh 100% canonical/index coverage, coordinated compatible-client + restrictive-Rules cutover, existing-data smoke tests. Never reopen broad room reads as rollback.

## Execution split and dependencies
Tasks 1–4 can proceed in disjoint files once exact path contracts are shared. Tasks 2–3 consume Task 1's wire contract, not each other's implementation. Task 5 requires all outputs. No worker may edit another worker's files or deploy Rules. Tests can be run locally before migration; restrictive production cutover cannot happen before backfill coverage is proven.

## Current handoff status (2026-12-05)
- [x] Discovery specification and implementation plan written; actual TV3 method names aligned with worker contract.
- [x] Migration tool and pure/CLI tests complete: 21/21 passed locally. Coordinator independently confirmed the initial 18 tests and later reported combined static suites 27/27.
- [x] Release procedure explicitly requires authorized full-root backup/export including profiles, write quiescence, reviewed additive apply, fresh coverage check, then coordinated secure cutover. No production export/apply performed.
- [x] TV2 and TV3 local implementation completed and independently reviewed; code-request status/cancel and stale-only invitation decline fixed. Final aggregate `flutter analyze --no-pub` reports no issues; `git diff --check` exits0.
- [ ] Fresh Flutter runtime proof remains pending: agent `flutter test --no-pub` exits1 with0 passed and27 suite-load failures due localhost WebSocket HTTP403, before test behavior executes. User terminal NEW Auth+RTDB emulator suites **passed** Auth12/12 and chat/admission18/18 (both exit0), so Rules runtime proof is established for this local version. User's Flutter run exposed test widget code-entry stale frame and fake-clock `Future.delayed(Duration.zero)` hang; test-only synchronization fixes applied to `rooms_screen_test.dart` and `room_remote_gateway_test.dart`, still await focused/full Flutter rerun. Combined static/migration tests passed27/27; all emulator JS syntax checks pass. Earlier Flutter273 belongs to previous version.
- [x] Product ruling recorded: stale-invitation metadata may become visible again after explicit reload/reopen when canonical authorization is valid; no automatic cancelled-listener reactivation guarantee.
- [x] User-authorized migration and cloud Rules publication completed 2026-12-05: full-root pre-backup SHA-256 `124D10B558B1B6149FFB7906851C81C603A8F86AA8D187F1A4E20CB033088D8A`; 1 room, 2 memberships, 0 invitations; exactly 2 missing membership reverse refs added via Console Data UI. Post-export SHA-256 `754C40410928214D2BBBD6A6868E260F2398B78B540513092D1C3EC5708C29B0`: all 9 original root subtrees semantically unchanged, index exactly equals the 2 approved entries, offline planner reports 0 additions. Console published local private Rules SHA-256 `0C15FF9165ABE4229DD74D3616BE830CD1349F59DF565E73AFCB5E245682261E`; reload compared all 665 lines semantically equal, `/rooms .read` false. No commit/push or unrelated service writes.
- [ ] Live Android smoke test with rebuilt compatible app and two accounts remains pending. Existing two accounts are already members of the one room and therefore should continue to see it; a truly new outsider account is needed to verify hidden catalog.
