# Private room discovery — implementation design (2026-12-05)

## Authority and scope
This addendum supersedes the public-directory statements in the [admission spec](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/docs/members/tv3/specs/2026-12-05-private-room-admission.md). The user approved: strangers must not see rooms; members and invitees see their rooms; owner invitations admit directly on acceptance; ordinary-member invitations require owner approval; an outsider may enter a room code to request admission without a public catalog. No new backend, billing, destructive rewrite, cloud deployment, commit or push is authorized.

## Current problem
[Baseline Rules before this change](file:///D:/CNTT23A-CS/HK1%2026-27/Mobile%20App/study-chat-app/firebase/database.rules.json#L57-L117) allow any authenticated user to read `/rooms`. TV2 directory and inbox and TV3 gateway globally subscribe to this path. RTDB Rules are not filters: changing only a leaf rule while preserving parent read does not protect anything; denying the parent without changing clients breaks discovery.

## Smallest viable schema
Keep existing IDs, room data, membership, roles, notices, messages, invitations and requests unchanged. Add two reverse indexes, using boolean `true` values only:

| Path | Meaning | Read scope |
|---|---|---|
| `/userRoomMemberships/{uid}/{roomId}` | Canonical membership exists | Entire own UID subtree only |
| `/userRoomInvitations/{uid}/{roomId}` | Canonical invitation exists | Entire own UID subtree only |

Neither index is an authorization source. `/rooms/{roomId}` metadata can be read only when the authenticated UID has canonical `/roomMembers/{roomId}/{uid}`, OR has a canonical invitation whose inviter remains a canonical member. `/rooms` and both reverse-index collection roots are unreadable, including shallow reads and queries. Current canonical private-content and roster checks remain membership-only. Pending requests do not grant metadata or content access. A stale invitation may remain readable/declinable by its recipient but cannot reveal metadata or be accepted while its inviter is no longer a member.

## Index integrity and writes
Every canonical membership/invitation creation or deletion atomically writes/deletes its reverse entry. Canonical create/update validates that the post-write reverse entry is `true`; canonical deletion requires post-write reverse absence in `.write` (deletions skip `.validate`). Reverse writes require an authorized corresponding canonical transition and matching post-write existence/absence; no parent write grant. Rules must preserve existing role changes and ownership transfers without needing index churn. A membership index holds only `true`, not duplicated roles. Missing-index repair for existing canonical records may be narrowly allowed to the corresponding subject/current owner/member as appropriate; it must not permit inventing a canonical record, deleting a live index alone, or learning others' room IDs. This repair is not a legacy discovery strategy.

| Operation | Atomic index changes |
|---|---|
| Create room + owner membership | Add owner membership index |
| Invite registered nonmember | Add invitee invitation index |
| Accept current-owner invite | Delete invitation index; add membership index; consume invitation and any own request |
| Accept ordinary-member invite | Delete invitation index; consume invite; create own request, no membership index |
| Decline invitation | Delete invitation and invitation index |
| Owner approves request | Add requester membership index; consume request |
| Reject/cancel/request admission | No membership/invitation index change |
| Leave membership | Delete membership and membership index |
| Rename, deputy role, owner transfer | Preserve indexes; direct-invite classification uses current owner |

All prior admission invariants remain mandatory; atomic reverse maintenance does not relax identity, consent, current-owner, stale-inviter, timestamp or unknown-field validation.

## Client contracts and lifecycle
TV3 gateway replaces global `watchRoomsMap()` with `watchOwnMembershipIndex(String uid)`, `watchOwnInvitationIndex(String uid)` returning `Stream<Map<String,Object?>>`, and `watchRoomMap(String roomId)` returning `Stream<Map<String,Object?>?>`. TV3 repository unions the two own index key sets and maintains per-ID metadata subscriptions. Its public room collection now means visible rooms only. TV2 uses the same indexes directly through its existing stream helper: directory unions both, conversation inbox enumerates membership only, then reads each leaf's current name.

Do not copy room metadata into indexes. Do not fall back to `/rooms`, roster enumeration, or public catalog on an empty index. Empty own indexes mean an empty visible directory. Remove rooms and cancel scoped streams on index removal or permission denial; clear sensitive cached/in-memory state on membership loss and account switch; ignore late previous-session callbacks. A single revoked/bad room must not error the whole directory. After stale-invitation metadata is denied, restoration is guaranteed only on explicit reload/reopen after authorization becomes valid again; automatic reactivation of a cancelled leaf listener is not guaranteed. Empty stream collections must emit an empty list rather than wait forever. Keep admission state independent of metadata: accepted member invites become pending and cease room-directory visibility until approved; own request remains available on the known-code page. No global request index is necessary for this scope.

## Exact code admission and disclosure boundary
Continue using full existing `room_...` IDs/links, never shortened enumerable codes. Parse and validate the existing room-code format, then read only own membership/request/invitation state. An outsider sees a generic private-room request page with the entered code, not room name, subject, owner or roster. Submit an authenticated own request directly; remove preflight metadata GET and TV3 `_requireRoom` requirement for this path. TV3 adds `requestRoomByCode(String roomId, {required String currentUserId})` for this metadata-independent route. Cancel/status can operate using a known code without a cached room object. Invitees/members can resolve authorized metadata normally.

**Important limitation:** direct RTDB requests validated against room existence reveal one bit: a valid request succeeds for an existing eligible room and fails for a nonexistent room. Generic UI errors do not eliminate the protocol-level oracle. This design prevents metadata disclosure and catalog enumeration, not cryptographically hides existence from a party testing an exact code. Eliminating that distinction requires either a trusted mediator that returns indistinguishable outcomes or accepting blind junk requests for nonexistent rooms (spam/storage and workflow complications). Neither is included in this no-backend change. Do not advertise zero-oracle guarantees or weaken canonical request validation to pretend to provide them.

## Compatibility and migration release gate
Existing canonical records are authoritative and must not be rewritten or deleted. Additive index migration is required before restrictive Rules go live; ordinary clients cannot discover legacy membership IDs after `/rooms` closes. A rules-only deployment without backfill silently hides existing users' rooms and is prohibited.

Implement a local export-to-patch planner with dry-run default. Input: user-authorized full-root RTDB JSON export containing `/profiles`, `/rooms`, `/roomMembers`, `/roomInvitations` and existing reverse indexes. Profiles are required to validate canonical identities. Keep sensitive exports and patches outside the repository; never commit them or paste their contents in logs. The planner cannot distinguish an incomplete export from an intentionally empty database, so the operator must attest the export is the complete root. Output: missing `true` reverse entries and a coverage/anomaly report; do not dump room metadata or credentials in logs. Preserve all existing canonical data and unrelated paths. Flag malformed/orphaned records rather than silently granting access or deleting them. Existing reverse mismatches require explicit review; default output is additive only. Repeated planning against an already-covered snapshot produces no additions.

Actual privileged export/apply is an operator action requiring explicit user authorization and documented Firebase Console/Admin credentials supplied through the sanctioned channel. Implementation may test fixtures/emulators locally but must not acquire credentials, modify production, or rely on unauthenticated/root reads. No administrative secrets in repository, command output, patches or reports.

Release sequence: (1) finish local implementation and runtime/security tests; (2) user authorizes migration and cloud work separately; (3) export/backup through Firebase Console/Admin; (4) pause room membership/invitation mutations during final snapshot/backfill/cutover, or provide a separately reviewed catch-up/dual-write mechanism; (5) apply additive index patch and compare fresh canonical-to-index coverage including newly created records; (6) publish compatible clients and restrictive Rules as one coordinated maintenance release; (7) smoke-test existing owner/member/invitee with old data. Old clients watching `/rooms` will fail after lockdown; never restore broad reads as rollback. Prefer fail-closed maintenance or rollback to a previously secure client/rules combination. Zero-downtime legacy clients are not guaranteed.

## Alternatives
Client-side filtering is rejected because authenticated REST clients bypass it. Duplicated per-user room metadata is rejected because rename/owner changes create fan-out and stale-disclosure complexity. A backend-mediated catalog/request service would support stronger enumeration controls but adds infrastructure/billing and is outside the approved constraints. Canonical leaf reads plus two boolean reverse indexes are the smallest viable extension.

## Verification and completion
Runtime emulator tests must demonstrate denied parent/shallow/query and stranger metadata reads, successful member/invitee metadata reads, invitee private-content denial, canonical/index atomic integrity both directions including deletion, ownership transfer, stale inviter, existing-member backfill, known-code request without metadata GET, and visibility removal on revoke/decline/leave. Flutter tests cover both TV2 and TV3, account switching, empty indexes, late callbacks, pending invite consumption and a single failing room. Prior green counts are baseline only, not proof of this feature. Current agent CLI Node 26 fetch-dispatcher error is a tooling block, not permission to bypass network/sandbox restrictions; use the user's functioning documented emulator terminal if necessary. No cloud release until fresh runtime evidence, independent review, migration coverage and explicit confirmation exist.
