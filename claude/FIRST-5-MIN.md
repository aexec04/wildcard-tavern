# First five minutes: review and changes (Dec 1)

## The path (from the code)
Menu "Deal Me In" -> Begin Run -> Round Select "Play this round" -> Night intro (1.2 s, timed) -> pick 2 cards -> Play Hand.
6 taps (`Engine/FirstImpression`, tested), about 20 to 30 s with the 3 s travel cover. Run 1 is guided: fixed starter Patron
`the_regular`, a Pair always in the first hand (`FirstHandBoost`), two-line gold-ring hint (`GuidedHand`, has Skip). No Patron draft,
no blessing on run 1. Runs 2 and 3: Patron draft, then blessing, Welcome ease (Night 1 target x0.85, +1 Discard). Run 4 on: no help.
The Tutorial tile (24 steps) is optional and never starts by itself.

## Numbers (tools/run_sim.lua / Sim, Night 1 = 3 rounds, whole Night cleared)
New bot `--bot naive`: five random cards, Play Hand, never discards (the dumbest sensible player).
| case | Night 1 clear |
|---|---|
| naive, no Patron, no ease (worst case) | 85.4% |
| naive, no Patron, Welcome ease + 1 Discard | 91.4% |
| naive, guided run (the_regular + ease) | 100% |
| naive, any simple-pool Patron, no ease (run 4+), avg of 10 | 96.5% (worst Patron 92%) |
| naive, any simple-pool Patron, run 2 to 3 (ease), avg of 10 | 98.0% (worst 95%) |
| greedy (best hand, no Discards), no Patron, no ease | 98.2% |
Round 1 (target 100) is the only place a naive player dies. No change to Night 1 data was needed: with a Patron (always the case,
every run drafts or is given one) the dumbest play clears about 96 to 100%.
Unconstrained draft pool (47 Patrons): about 20 of them did nothing on Night 1 round 1 for naive play (same 1.37 score/target as no
Patron: Tip Jar, Big Spender, Solo Act, scaling and rare-hand ones).

## What changed
- First draft pool: runs 1 to 3 offer only `Onboarding.SIMPLE_START_PATRONS` (10: the_regular, regulars_round, triple_scoop,
  spare_shuffle, even_keel, 4 suit Patrons, vip_table). `RunChoice.startDraft(state, allowed, runsStarted)`; server passes it.
- Discard tip (High Card with a Discard left) no longer waits for the Tutorial tile (it never fired for players who skip it). It waits
  while the guided first-run lines are up. Stored once in `profile.hasSeenHighCardHint`.
- Hint pacing (`Engine/Hints`): the Chips x Mult line is first; the Patron line waits until it was seen; the Counter line is Night 1 only.
  All stored in `profile.hintsSeen`, cleaned on load, test round-trips them through a save.
- Main menu goal: "finish the tutorial" only before the first run starts, then "clear Night 1".
- Run Over tip (`GameOverTips`, file was a corrupt splice, rewritten): best hand a lone card gives "Try keeping pairs: ...", then few
  Patrons, unused Discards, small hands. Primary green button on a loss is "Try Again" (1 tap).
- Sim: `--bot naive`. Tests in `Tests/FirstFiveTests` (draft pool, hint order, goal order, tip).

## Needs a live check
- The Chips x Mult bubble (`FirstTimeHints`) tween ignores Calm (checks reduceShake only) and its target "SidebarBoard" may not exist in
  the Concept T table (then it sits 110 px above the bottom, maybe over the hand). Not changed: client, no Studio.
- The High Card tip is a `showWarning` banner after 4.5 s: confirm it does not stack with the guided plate.
- First Counter: Marlo's "Hire the gold one" bubble and the first_counter bubble can both show; FirstBuy picks the cheapest affordable
  Patron, not the best.
- Blessing curses for runs 2 and 3 were not reviewed.
- 60 s to first scoring hand is estimated from timers, not measured.
