# Study Chat system fixes design

## Intent and scope
Make normal authorized chat, room, discovery, poll and pin operations reliable for existing accounts; improve message bubble contrast and long-press action usability; prevent overlapping email requests from corrupting challenge state. Work on the existing `fix-syterm` branch without loosening authorization globally. This branch already contains relevant team fixes and a 1.0.10 preview; preserve them, audit and fill verified gaps.

## Approaches
- **Chosen:** Preserve existing branch, test actual app-shaped writes and UI/email flows, patch only reproduced failures. Safest against accidental privilege escalation and lost team work.
- Rebuild from older v1.0.9 branch: rejected because it discards already implemented fixes.
- Make all RTDB paths writable: rejected because it exposes other users' private data and roles.

## Behavior and constraints
Authorized users can create rooms (public or private), vote/close polls according to author/owner/deputy policy, pin/unpin allowed items and messages; outsiders remain denied. Legacy false flags and missing reverse indexes need focused fixtures rather than a blind migration. Long-press menu uses a bounded, clearly labeled layout usable at 320px and text scale 2, retaining copy and text-selection distinction. Outgoing bubble gets a lighter blue fill, existing dark-blue border, legible text. Email requests avoid duplicate concurrent sends and stale challenge overwrites; actual provider delivery time cannot be guaranteed locally.

## Verification and exclusions
Use emulator/Flutter/backend tests, independent code/security review, branch-specific CI. `fix-syterm` push must not trigger signed APK release. Do not deploy production Rules/Functions, run a data migration, read private user records, change signing material or promise zero latent defects. Current production Rules are older than the branch's changed Rules; deployment is a separate explicit decision.
