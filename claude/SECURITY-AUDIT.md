# Security and save safety audit (2026-12-01)

Scope: every RemoteEvent and RemoteFunction handler in src/Server/init.server.lua, the profile save path, ProcessReceipt, and the engine entry points a remote reaches. Tests: src/Shared/Tests/SecurityAuditTests.lua (hooked from ServerSafetyTests.lua).

## Already sound (verified, now guarded by tests)
- Every handler is rate limited (Engine/RateLimit, small buckets for purchase and run start remotes), phase gated, and validates ids against server state (shop offers, owned Patrons, pack reveal, index lists through PayloadGuard). Scores, Tips, costs and targets are never read from the client.
- A failed or corrupt load plays a temporary profile with saveBlocked set: never saved, purchases of products paused, receipts answered NotProcessedYet. Saves go through a lease (SaveLock) with a newer-version guard.
- Hostile values (NaN, infinity, huge, fractions, long strings, tables) thrown at 20 claim, equip, buy and sell entry points leave the profile saveable and Tips non-negative. Claim flags (codes, login, season, tutorial, first win, free continue) survive a save and load, so rejoining cannot claim twice. Store receipts are idempotent by purchase id and the id is persisted.
- Debug remotes return at once outside Studio.

## Fixed
1. Medium: saveProfile cleared the dirty flag after the write yielded, so a change made during the write was never saved until the next change. Now SaveLock.trackDirty clears it before the write and restores it on failure.
2. Medium: the autosave loop, the leave handler and BindToClose ran saves unguarded: one thrown error ended autosave for everyone, skipped a leaving player's cleanup, or stalled BindToClose. Now guarded (SaveLock.safely / pcall).
3. Medium: a receipt was acknowledged by checking the dirty flag after the save; it now requires saveProfile to report a landed write.
4. Medium: a failed UserOwnsGamePassAsync at join left a paying player without their pass for the whole session. Now retried (2, 5, 10 s).
5. Low: the free continue save was throttled by the 15 s save gap, so a crash could allow a second free continue. Now forced.

## Left (severity)
- Low: the paid Continue receipt is tracked in memory only (grantedReceipts); it is a run-state grant, not persisted. A receipt that arrives when the run is not over stays NotProcessedYet until a later game over.
- Low: after a failed load the player stays on the temporary profile for the whole session (no later reload attempt).
- Low: the three launch codes are short words; the only guard is 1 try per second per player.
- Low: StartRun and the seeded start remotes can restart a run mid run (self harm only, rate limited).
- Info: Studio-only DebugFreshSave resets and saves the profile when Studio has live DataStore access on.
- Info: SaveLock.save validates nothing about the profile; a NaN written by a future server bug would make every save throw. The hostile value test guards the current entry points.

## Needs a live two player test
- Server hop with a slow lease release (load waits up to 21 s, then temporary profile).
- Receipt retry after a forced save failure, and a purchase while the player leaves.
- Spectate and leaderboard remotes under two clients.
- Pass ownership retry with Marketplace throttled.
