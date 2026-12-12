# Private room admission — approved design (2026-12-05)

## Intent
Study rooms are discoverable by signed-in students, but discussion, notices, messages and membership lists are private to admitted members. Existing members remain admitted; there is no destructive migration. No billing, new backend, voice calls, or cloud Rules deployment is part of this change.

## Approved admission paths
1. Outsider taps **Tham gia** → creates a pending request, sees **Chờ duyệt**; owner approves or rejects; requester can cancel.
2. Owner invites an account → recipient may accept directly into membership or decline; invitation itself grants no private access.
3. Ordinary member (including deputy) invites an account → recipient accepts → pending request, requiring owner approval; recipient can decline instead.
4. Only current owner approves or rejects requests. Owner cannot leave without ownership transfer; other members may leave. A former member needs a fresh approval or invitation to re-enter.

## Architecture and trust boundaries
- Both TV2 chat and TV3 study-community screens share one RTDB wire model: `roomJoinRequests/{roomId}/{uid}` holds a pending requester and server timestamp; `roomInvitations/{roomId}/{inviteeUid}` holds inviter identity and server timestamp. Pending records do **not** live under `roomMembers` and cannot grant content privileges.
- Current authenticated identity and current room owner/member state must be checked by RTDB Rules, not trusted from client-provided fields. Multi-path transitions consume an invitation/request atomically when granting membership; no unilateral self-grant, forged inviter, arbitrary replacement, replay or role escalation.
- The signed-in room directory and basic room metadata stay visible so users can request admission; private content and member list require actual membership. Applicant may read own request status, recipient may read own invitation, owner may read room's request list; do not expose other applicants/invitations through parent reads.
- Reuse current room catalog, profile lookup, details and member screens; invitation selection uses existing contact/profile surfaces. TV2's friend picker is a convenience filter, **not** an authorization rule: a room member may invite any registered profile by UID, but the recipient must accept and the owner must still approve a non-owner invitation. Both TV2 `ChatRepository` and TV3 `RoomRepository` must adopt the same state transitions. Following a room link requests access; it is not an accepted invitation merely because its UI previously said 'invite'.
- In-memory preview mode must model pending/approved states too, not silently grant immediate membership. UI must display busy, pending, empty and error states and isolate streams across sign-out/account switching.

## Approaches considered
- **Client-only join with UI approval:** rejected because a direct RTDB write can bypass UI.
- **Separate pending request/invitation nodes with Rules-enforced transitions:** selected; works with current Firebase Auth + RTDB Spark stack and supports all three approved flows.
- **Cloud Functions mediated approvals:** rejected for this Spark/no-billing project and unnecessary if emulator-proven Rules can express transitions safely.

## Security and release gates
- Existing creation atomically writes room plus owner membership. Preserve owner/deputy transfer invariants and legitimate legacy profile/notice fields while disallowing unknown fields, forged email and invalid names/avatars.
- Test positive and negative transitions in Auth + RTDB emulators, including unauthorized reads, invite acceptance races, stale inviter, role escalation, owner transfer, cancellation and duplicate requests. Shape-only JSON tests are insufficient.
- Firebase CLI is unavailable in current agent shell; until sanctioned runtime tests and independent security review pass, real project `study-chat-5da04` stays deny-all, and live chat remains unverified.
