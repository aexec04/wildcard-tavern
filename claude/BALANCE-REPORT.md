# Balance report: clear rates by Night

Seeded headless runs (100 per bot, seeds 1 to 100), standard difficulty and deck, through the real engine. Regenerate with `lua tools/balance_nights.lua 100 1`.

Bots: random (random legal hand, no discards), greedy (best scoring hand, no discards), decent (greedy that discards when behind pace). All three share one shop policy that buys the best value Patron on offer, so the shop bot is not a separate column.

Targets for a new player: Night 1 about 80%, Night 2 about 55%, Night 3 about 35% of runs clearing the Night.

## random bot (win rate 1.0%)

| Night | Runs reaching | Runs clearing | Cleared (of all runs) | Avg score over target | Boss Round cleared (of those faced) |
|---|---|---|---|---|---|
| 1 | 100 | 15 | 15.0% | 109% | 43% (35) |
| 2 | 15 | 8 | 8.0% | 149% | 80% (10) |
| 3 | 8 | 5 | 5.0% | 146% | 83% (6) |
| 4 | 5 | 4 | 4.0% | 172% | 100% (4) |
| 5 | 4 | 3 | 3.0% | 157% | 100% (3) |
| 6 | 3 | 1 | 1.0% | 111% | 33% (3) |
| 7 | 1 | 1 | 1.0% | 132% | 100% (1) |
| 8 | 1 | 1 | 1.0% | 115% | 100% (1) |

## greedy bot (win rate 22.0%)

| Night | Runs reaching | Runs clearing | Cleared (of all runs) | Avg score over target | Boss Round cleared (of those faced) |
|---|---|---|---|---|---|
| 1 | 100 | 93 | 93.0% | 222% | 96% (97) |
| 2 | 93 | 85 | 85.0% | 217% | 94% (90) |
| 3 | 85 | 80 | 80.0% | 200% | 96% (83) |
| 4 | 80 | 78 | 78.0% | 194% | 99% (79) |
| 5 | 78 | 66 | 66.0% | 171% | 90% (73) |
| 6 | 66 | 56 | 56.0% | 159% | 90% (62) |
| 7 | 56 | 35 | 35.0% | 145% | 67% (52) |
| 8 | 35 | 22 | 22.0% | 143% | 67% (33) |

## decent bot (win rate 45.0%)

| Night | Runs reaching | Runs clearing | Cleared (of all runs) | Avg score over target | Boss Round cleared (of those faced) |
|---|---|---|---|---|---|
| 1 | 100 | 100 | 100.0% | 229% | 100% (100) |
| 2 | 100 | 100 | 100.0% | 236% | 100% (100) |
| 3 | 100 | 100 | 100.0% | 206% | 100% (100) |
| 4 | 100 | 99 | 99.0% | 195% | 100% (99) |
| 5 | 99 | 97 | 97.0% | 180% | 98% (99) |
| 6 | 97 | 83 | 83.0% | 149% | 87% (95) |
| 7 | 83 | 69 | 69.0% | 138% | 86% (80) |
| 8 | 69 | 45 | 45.0% | 128% | 67% (67) |

## Patrons (decent bot): bought and win rate

| Patron | Runs bought | Win rate when bought |
|---|---|---|
| repeat_customer | 37 | 51% |
| regulars_chair | 36 | 47% |
| stack_of_plates | 34 | 68% |
| slow_cooker | 32 | 62% |
| tasting_menu | 32 | 50% |
| the_regular | 32 | 53% |
| bread_starter | 30 | 57% |
| rising_dough | 30 | 57% |
| lighthouse_keeper | 29 | 34% |
| suit_sampler | 28 | 46% |
| cobweb_shelf | 27 | 52% |
| pair_bonds | 26 | 54% |
| the_bard | 26 | 42% |
| house_tab | 25 | 64% |
| tab_regulars | 25 | 44% |

## Recommendation

- Night 1 (goal 80%): random 15%, greedy 93%, decent 100%. Looks too easy for the decent bot.
- Night 2 (goal 55%): random 8%, greedy 85%, decent 100%. Looks too easy for the decent bot.
- Night 3 (goal 35%): random 5%, greedy 80%, decent 100%. Looks too easy for the decent bot.

Bots see every card combination (better than a new player) but do not plan Patron builds (worse than a practiced one). Read the random bot as a floor and the decent bot as a practiced ceiling; a new player should land between them. Targets were not changed.

## Late game: Nights 5 to 12 (Nights 9 and up are Endless)

Run `lua tools/balance_late.lua 100 1` (standard difficulty and deck, endless on, 100 seeded runs per bot). It is a separate script, so regenerating the top of this report leaves it alone; paste its output here.

Greedy bot (runs reaching / clearing / avg score over target): N5 82/74/180%, N6 74/59/159%, N7 59/36/139%, N8 36/22/133%, N9 22/13/125%, N10 13/4/107%, N11 4/0/104%.

Decent bot: N5 99/98/179%, N6 98/91/149%, N7 91/75/136%, N8 75/51/126%, N9 51/29/121%, N10 29/14/120%, N11 14/4/113%, N12 4/1/105%.

Findings, no values changed:
- Targets rise every Night (base x2.15 per Night; Boss multiplier climbs to 2.5x at Night 8 and holds). Clear rates fall smoothly and the score margin tightens toward 100% by Night 10 to 12, which is the intended Endless wall.
- Bosses do not repeat inside a run until the pool is used up (BossRounds.pick), so about 96% of Night 6+ bosses are a new rule for that run. 13 tier 3 rules cover Nights 6 to 12 with room to spare.
- Both bots keep buying and winning on Patrons through Night 12, so rewards keep Patrons relevant. Nothing clearly off, so nothing tuned.
- Pinned by test "Late game: targets rise every Night from 5 to 12...".

## Endless and variety

Sims: Sim.runOne with `crowd = true` (Crowd Rules plus night twists, as a normal run has them), Endless on, classic deck, the Night 8 to 9 curve of commit 960e41a (growth 1.5 a Night). Re-run after the Night 7 to 12 rebalance lands, because `EndlessRules.PRESSURE_STEP` stacks on whatever the plain curve is.

- Endless curve: past Night 12 a pressure factor (1 + 0.04 k, multiplied, k = Nights past 12) is added on top of the plain curve in `RunState.targetForRound` (Endless runs only, never Daily, Weekly, Seed). Of runs that cleared Night 8, deaths by bot (clear count of Night n / runs entering it): builder 54 enter Night 9, 20 of 23 clear 13, 9 of 13 clear 17, last clears at 23; decent 40 enter Night 9, 16 of 20 clear 13, 9 of 11 clear 17, last at 22; greedy 26 enter, 13 of 17 clear 13, 6 of 8 clear 17, last at 22. Median death: builder about Night 14 to 15, decent about 15 to 16.
- Rotation: a twist per window of 2 Nights from Night 9, five twists, order shifted once per run, so no twist returns inside 4 windows (8 Nights). Crowd Rules (a lasting rule every 3 Nights from Night 11) stay as they were.
- Twists (plain text in `EndlessRules.Twists`, enforced in Scoring, `BossRules.twistFactor` and RunState, shared with `HandPreview`): Single Suit Night (only one suit scores), Borrowed Time (pay 10 Tips as the Night opens, +1 Hand each round), Rising Stakes (each hand played adds 5 percent of the start target), Mirror Night (Pair and Two Pair score twice, other hands 20 percent less), Grand Finale (last Hand of a round double, earlier Hands 25 percent less).
- Twist check, decent bot, Night 9 to 16 clear rate with that twist forced every Night: no twist 82.6 percent, Single Suit 78.9, Borrowed Time 82.2, Rising Stakes 80.3, Mirror 82.5, Grand Finale 80.7. Builder bot with no twist 86.7. No twist is broken or unwinnable.
- Rewards: a Night boon (pick one of three) is now offered on every Endless Night up to Night 30 (was Nights 2 to 12), and each round win pays +1 Tip from Night 9, +1 more every 4 Endless Nights, up to +4.
- Face Cards Deck (new, opens at Night 7): 48 cards, no 2 to 5, every Jack, Queen and King twice, 2 fewer Discards and 1 card fewer in hand. Win rate to Night 8, 160 runs per deck, decent bot: Classic 23.8, Lucky 31.2, Slim 40.0, Face Cards 26.9. Builder bot, 100 runs: 36, 45, 54, 38. Within 10 points of Classic and Lucky.
- Daily: `tools/daily_seeds.lua 30 2`: same seed per date for everyone, twist per date, 0 of 30 days stuck before Night 6, builder wins 51.7 percent of tries. Twist order is `(day * 5) mod 12`, so neighbouring days always differ; a test pins 60 days. A score target for the Daily is not built yet.
