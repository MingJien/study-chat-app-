# TV3 Firebase adapter

`FirebaseDatabaseRoomGateway` implements `RoomRemoteGateway` over Realtime Database. The room directory subscribes only to signed-in user's `userRoomMemberships/$uid` and `userRoomInvitations/$uid`, then reads `rooms/$roomId` individually for indexed room IDs. It never reads `/rooms` globally. A room code request writes `roomJoinRequests/$roomId/$uid` without fetching room metadata.

`watchProfilesMap` observes `/publicProfiles` only. This signed-in directory provides public `uid`, `displayName`, optional `avatarId` and `className`; it must not expose private `email`, `bio` or `description` from `/profiles`. Legacy profile writers must atomically update the canonical and public shared fields. Call `RoomRepository.setActiveUser(uid)` when authentication changes to cancel prior subscriptions and clear private caches.

Use the deployed aggregate Firebase Rules and emulator coverage for admission and profile privacy. The historical `study_community.rules.json` fragment is **not** a deployable aggregate policy and may describe obsolete public room reads; do not deploy it as a replacement for `firebase/database.rules.json`.
