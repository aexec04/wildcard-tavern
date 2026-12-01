# Client performance notes (Dec 2026, code audit, no Studio)

Measured by the new tests (Tests/PerfBudgetTests, numbers from the live builders on FakeGui):
- Hand card = 3 fixed (slot, button, CardArt) + 4 shadow + face. Face: code drawn worst 14 (10 pips), mean 8.5; painted face 2. Worst card 21, hand of 8 = 168 (matches the 170 seen live).
- The pick edge (Frame, UICorner, UIStroke) is now built on the first pick, not per card: 24 fewer instances per hand, shown count unchanged.
- One SoftGlow = 33 objects. table_play 4 spots, table_boss 5.
- Per frame loops: all 28 files listed in tools/lint_frame_loops.lua are scoped (stop when hidden or finished); a new RenderStepped or Heartbeat loop fails the Perf lint test.

Already good (no change): hand rebuild is skipped on an unchanged signature; PatronRow reuses a fixed card pool; Shop has a render signature; Collection uses a lazy grid; panels are LazyPanel built and idle prefetched; the preload plan is small (test caps eager art at 40); heavy art is deferred until Play.

Proposals (not done, need Studio eyes or protocol work):
1. Painted card faces (2 objects instead of up to 14): the code drawn face shows live, so check why CardFacePainted/SetSkin.ivoryAlone does not resolve on the table. Biggest win, about 100 objects per hand.
2. SoftGlow steps: candles in RoomLights could use 16 discs (GlowCurve.coarse) instead of 32: saves 16 objects per candle, 3 on table_play, 4 on table_boss. Check banding by eye first.
3. Hide or destroy the inactive scene lights (table_boss while on table_play): they are hidden but still instances.
4. Contact shadow: drop the holder Frame (3 discs parented to the slot); touches PlayRailLip, PlayMotion.drawEmptySlot, PlayGhosts.DROP.
5. Remote traffic: Server pushState sends the full serializeState on each of about 67 call sites, including owned patron names and descriptions. Send a delta or a version hash and skip unchanged pushes; needs a client merge path and RequestState resync.
6. PlayMotion's per frame hand loop writes layer Positions every frame (engine ignores equal sets, so cost is small); a settled early out when sx, sy, lean are about 0 would drop it on idle phones.
7. HoverGlowFX.attach in rebuildHand reads card.ZIndex on the data table (nil), so the pcall always fails and the glow never attaches: dead code, left alone to keep the look.
