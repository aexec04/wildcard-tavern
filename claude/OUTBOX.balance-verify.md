## balance-verify: balance and rules verification (Nov 30)

Commits: 3f56a40 (tests for every Boss rule, every Tag, extreme stacks), 565508c (fix: Tip Jar paid 0 Tips when a run pays only 1 Tip per round), plus the simulator `tools/balance_verify.lua`. No difficulty number was changed.

How to regenerate (texlua, no Roblox; each call under 3 minutes, so run in chunks and merge):
- `texlua tools/balance_verify.lua collect BOT RUNS SEED OUT` for BOT random, greedy, decent, builder (Nights 1 to 12, Endless past the Night 8 win)
- `texlua tools/balance_verify.lua bosses RUNS SEED OUT PART OF` (each Boss rule forced on Night 5, same seeds as the natural runs)
- `texlua tools/balance_verify.lua report FILE...` prints all tables below (files of one bot merge).
It reuses tools/sim (Sim.runOne) and adds hooks only inside the tool; the engine is untouched.

### Clear rate per Night (share of all runs that cleared every round of the Night)
Runs: random 120, greedy 180, decent 300, builder 300. Standard difficulty, Classic deck, stake 1.

| Night | random | greedy | decent | builder | Target (new player) |
|---|---|---|---|---|---|
| 1 | 30% | 98% | 100% | 100% | about 80% |
| 2 | 14% | 92% | 100% | 100% | about 55% |
| 3 | 10% | 82% | 99% | 100% | about 35% |
| 4 | 3% | 59% | 92% | 95% | falling to hard |
| 5 | 2% | 37% | 73% | 81% | falling to hard |
| 6 | 2% | 22% | 56% | 64% | falling to hard |
| 7 | 2% | 15% | 40% | 48% | falling to hard |
| 8 | 1% | 11% | 30% | 37% | falling to hard |
| 9 | 1% | 9% | 23% | 30% | falling to hard |
| 10 | 0% | 8% | 19% | 26% | falling to hard |
| 11 | 0% | 7% | 15% | 22% | falling to hard |
| 12 | 0% | 7% | 14% | 17% | falling to hard |

Win rate (clear the Night 8 Boss Round): random 1%, greedy 11%, decent 30%, builder 37%.

### Difficulty curve against the target (first time player usually clears Nights 1 to 3, falling smoothly to a hard Night 12)
- Nights 1 to 3: greedy 98/92/82, decent 100/100/99, builder 100/100/100. A careful player clears them almost always. A pure random player (no thinking at all) clears Night 1 only 30% of the time and Night 3 10%, so a player who does not yet read the cards will bounce off Night 1 to 2 (random Night 1 deaths: 11% on the Boss Round, 59% earlier rounds).
- Decline: decent 100, 100, 99, 92, 73, 56, 40, 30, 23, 19, 15, 14 and builder 100, 100, 100, 95, 81, 64, 48, 37, 30, 26, 22, 17. Smooth and monotone, no spike above 20 points between Nights for any bot (the spike check printed none). The steepest step is Night 4 to 5 (about 19 points for decent, 14 for builder), then Night 5 to 6 (17 and 17).
- Night 12 lands at 14% (decent) and 17% (builder): hard but not impossible. Greedy sits at 7%.
- Observation, not a defect: conditional clear rate (reached the Night, then cleared it) stops falling after Night 7: decent about 71 to 82% for Nights 7 to 12. Survivors have built a strong table, so Nights 9 to 12 are not harder than Night 7 for a run that got there. The total curve still falls only because of the Night 4 to 7 attrition. If you want Night 12 to feel harder than Night 8 for strong builds, steepen the Night 9 to 12 target growth (EndlessRules or targetScoreFor) a little. I did NOT change it.
- Boss Rounds are the main killers: for decent, deaths in Boss Rounds are 7% (N4), 14% (N5), 17% (N6), 9% (N7), 9% (N8) of all runs versus 1 to 4% in normal rounds.

### Patrons owned and money curve (decent bot, builder is the same within 0.1)
Patrons seated after the last shop of the Night: N1 2.1, N2 4.3, N3 5.0, then 5.1 to 5.5 (the 5 seats are full from Night 3; Reserved Specials add a little). Tips on arriving at a shop average 6.2 (N1), 7.9, 8.7, then 9.6 to 10.6 flat; after shopping 1.8 to 4.2 left. The money curve is flat from Night 4: the bot spends nearly everything and income barely grows, so the economy is not a source of late scaling.

### Patrons: dead or always decisive
From 900 pooled runs (win rate with the Patron bought minus without, then the fire rate from 480 runs that recorded real scored hands):
- Never bought by any bot: extra_chair, jolly_jester (the bots do not value hand size or their effect, so this says nothing about the Patron itself; check them by hand).
- Pay nothing on a scored hand: big_spender, nest_egg, rainy_day_fund, spare_change, boon_keeper, extra_chair, overtime, quick_service, all_hands_in, bargain_hunter, duke_goldleaf, sand_merchant. These are round end or table Patrons (onRoundWin, hand size and so on), not dead. nest_egg has a +34 point lift, so it is strong.
- Real dead weight candidates (negative or zero lift with n over 100 pooled runs, and they do pay): vip_table (19% win when bought, lift -5.9), meadow_bee (21%, -4.3 with n 77), even_keel (23%, -2.2), ferry_captain and ace_of_the_house earlier at -9 and -8.5 in a smaller 360 run sample, twin_tally and double_feature about -9. Recommend a look at vip_table, meadow_bee, even_keel, ferry_captain, ace_of_the_house (raise the effect or lower the price). Lift is confounded by run quality, so treat as pointers only.
- Rarely pays: kitchen_duo (6%, Full House only) and spare_change (8%, it is a round end Patron so its scoring fire rate does not matter).
- Always decisive (large lift, n over 25): idle_hands (+48), triple_crown (+41), lone_wolf (+38), lantern_lighter (+37), nest_egg (+34), house_special (+34), lucky_penny_jar (+32), house_favorite (+29), gold_standard, full_house_crowd, bread_starter, repeat_customer, pair_bonds (+26 to +27). The_regular is the starting Patron (100% of runs). Nothing wins by itself: the best single Patron still sits near 50 to 70% win with it, below 90%.

### Recipes
Most used: level_pair, level_two_pair, level_high_card, level_straight. Every Recipe was used by the bots at least once (new_regular only 4 times, loyalty_punch 10). Win rate when used is highest for level_high_card (74%), everybodys_favorite (79%) and patron_of_the_month (74%), lowest for level_four_of_a_kind (29%) and loyalty_punch (30%). No Recipe is dead or required.

### Boss rules (each forced on Night 5, decent bot, paired seeds, 52 runs reached it)
Natural baseline 88% cleared. No rule is dead (all within 94% or below) and none is near impossible; none is "always decisive".
Baseline (natural boss mix): 88% of 52.

| Boss | Faced | Cleared | Avg score over target | Flag |
|---|---|---|---|---|
| everythings_out | 52 | 44% | 96% | spike |
| bare_bones | 52 | 50% | 102% | spike |
| big_tab | 52 | 52% | 105% | spike |
| one_at_a_time | 52 | 54% | 107% |  |
| stale_bread | 52 | 56% | 107% |  |
| empty_handed | 52 | 58% | 120% |  |
| flat_mult | 52 | 62% | 113% |  |
| thin_chips | 52 | 62% | 113% |  |
| lights_out | 52 | 63% | 156% |  |
| short_staffed | 52 | 67% | 124% |  |
| no_repeats | 52 | 71% | 131% |  |
| house_rules | 52 | 73% | 124% |  |
| crowded_counter | 52 | 75% | 138% |  |
| picked_over | 52 | 75% | 137% |  |
| four_top | 52 | 77% | 133% |  |
| quick_service | 52 | 77% | 151% |  |
| sleepy_cook | 52 | 77% | 139% |  |
| bouncer | 52 | 79% | 137% |  |
| rushed_order | 52 | 79% | 142% |  |
| short_table | 52 | 79% | 141% |  |
| picky_eater | 52 | 81% | 137% |  |
| quiet_corner | 52 | 81% | 138% |  |
| slow_simmer | 52 | 81% | 133% |  |
| thin_soup | 52 | 81% | 133% |  |
| no_vips | 52 | 83% | 145% |  |
| double_tab | 52 | 85% | 139% |  |
| house_minimum | 52 | 85% | 139% |  |
| last_chance | 52 | 85% | 133% |  |
| pair_patrol | 52 | 85% | 143% |  |
| diamonds_are_out | 52 | 87% | 143% |  |
| frozen_hand | 52 | 87% | 137% |  |
| hearts_are_out | 52 | 87% | 150% |  |
| spades_are_out | 52 | 87% | 139% |  |
| clubs_are_out | 52 | 90% | 141% |  |
| empty_pockets | 52 | 90% | 150% |  |
| quiet_tavern | 52 | 90% | 143% |  |
| steep_tab | 52 | 90% | 151% |  |
| the_tab | 52 | 90% | 151% |  |
| cold_start | 52 | 94% | 152% |  |
| full_table | 52 | 94% | 150% |  |
| heavy_hands | 52 | 94% | 178% |  |
| penny_wise | 52 | 94% | 153% |  |
| rowdy_crowd | 52 | 94% | 150% |  |
| short_notice | 52 | 94% | 154% |  |
| slow_night | 52 | 94% | 167% |  |
| wild_crowd | 52 | 96% | 144% |  |

Hardest: everythings_out 44%, bare_bones 50%, big_tab 52%, one_at_a_time 54%, stale_bread 56%. These are Night 6+ rules by design; a first time player may meet them from Night 6 so their Night 5 numbers are a stress case. The softest (94 to 96%, within noise of the baseline, so effectively no threat for a decent player): slow_night, rowdy_crowd, cold_start, short_notice, penny_wise, heavy_hands, full_table, wild_crowd.

### Rules and Tags verification (tests, all pass)
- Every Boss rule: setup (hand size, hands, discards, target multiplier), no rule ever raises a hand's score, every score rule lowers a Flush it should and leaves it alone otherwise, suit and hand-type blocks score 0, Quiet Tavern, Crowded Counter, Short Table, Penny Wise act on Patrons and Tips, Tips rules never go below 0, exact card counts, forced discards, No Repeats. Every boss is reachable from BossRounds.pick.
- Tags: Tip Jar amount at Nights 1 to 200 (never shrinks, 1 to win-1), On the House grants once, never duplicates, falls back to Tips when full or no Patron is left, Sale Day takes 3 off (floor 1), stacks, ends with the visit.
- Bug fixed: Tip Jar and the On the House fallback paid 0 Tips when a run pays 1 Tip per round (commit 565508c). Reachable by stacking Run Modifiers such as Wide Table and Extra Hand with a stake.
- Extreme stacks: every Patron seated at once, hand levels up to 1,000,000, Specials, Stamps and Garnishes on every card, luck always hitting: score, chips, mult and Tips stay finite, non negative, breakdown bounded. A level 1e12 Four of a Kind through playHand is capped by roundScore and TARGET_CAP. Targets for Nights 1 to 500 are whole numbers within the cap. A 400 hand round never hits NaN or negative Tips. No infinite loop found.

### Recommendations left for you (nothing applied)
1. Decide whether Night 9 to 12 should get harder for survivors (conditional clear 71 to 82%). Option: grow the Endless target multiplier a little faster after Night 8, then re-run the sim and expect Night 12 near 8 to 10% for decent.
2. The random bot clears Night 1 only 30%. If real first time players behave closer to that than to the greedy bot, Night 1 and 2 need a softer first Boss Round (the Night 1 Boss kills 11% of random runs). The Warm Welcome and tutorial hand already help, so watch real Studio playtest data first.
3. Give vip_table, meadow_bee, even_keel, ferry_captain, ace_of_the_house a second look (weak lift).
4. Make the sim bots buy hand size Patrons (extra_chair, jolly_jester) so they can be judged.
5. Boss spikes at Night 5 to 6: everythings_out, bare_bones, big_tab (44 to 52%), if you want them gentler, raise their multipliers from 0.7 to 0.75 or so.
