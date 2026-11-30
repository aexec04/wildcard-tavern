# Launch analytics events

Code: `src/Shared/Engine/AnalyticsEvents.lua` (pure names, payload rules and the logger, tested in EngineTests), hooked in `src/Server/init.server.lua` through `LaunchLog`. Server values only, never client input. No player names or free text are ever sent: only fixed ids, a Night number, a score, a cause and a Card Set or Boss id (anything else becomes "unknown" or is dropped). Every Roblox call is wrapped in pcall, nothing waits on it, and a failure never reaches gameplay. Studio sends nothing unless the Workspace attribute `AnalyticsDebug` is true; Studio still prints `[Analytics] <name>` once per event name. Older events (`FirstFiveMinutes` funnel, run_start, run_end, store and tuning events) are in `Engine/Analytics.lua` and `LAUNCH.md` section 6.

Tutorial runs never write launch events (they do not touch the profile), so the funnel is real play only.

## Funnel `LaunchFunnel` (once per player per visit, fresh funnel session id per visit)
| # | Step | Fires when (Server) | Question it answers |
|---|---|---|---|
| 1 | joined | player enters the game (onPlayerAdded) | The top of the funnel |
| 2 | menu_opened | the main menu session starts | How many joins reach the menu |
| 3 | run_started | Deal Me In: first real run of the visit begins | Do players press play at all |
| 4 | first_hand_played | first hand scored (PlayHand) | Do they understand the table |
| 5 | first_round_cleared | first round won | How fast the first win comes |
| 6 | first_night_cleared | first Boss Round beaten | Do players quit before Night 1 ends |
| 7 | first_patron_bought | first Patron bought at the Counter | Is the shop understood |
| 8 | third_night_cleared | a Night 3 or later Boss Round beaten | How many players get hooked past the early game |
| 9 | first_run_over | the first run reaches Game Over (win or loss) | Runs that finish at all |
| 10 | second_run_started | second run in the same visit | Do they come straight back |

Step 8 sits before step 9 in the list but fires in play order; Roblox funnels do not need strict order, but read the drop between neighbours as "reached step N and not N+1 in a visit".

## Economy (Tips, via LogEconomyEvent, max 30 per player per minute)
- Sources: `round_clear` (Tips gained when a round is won), `events` (Tips from a between Nights event), `selling` (Patron or Recipe sold).
- Sinks: `shop_patron`, `shop_pack`, `reroll`.
- Questions: is the Tips balance growing too fast (earn far above spend), which sink is used least, is selling a main income.

## Custom events
- `run_ended` (value = round score at the end; fields night, cause: boss, hands or won; cardset = equipped Card Set id): where runs end, how hard the score is, and whether a Card Set quits more.
- `boss_lost` (field boss = boss id): which Boss Round kills the most runs.
- `tutorial_skipped` (value 1, once per visit): the player closed the tutorial without finishing it (MarkTutorialSeen with finished not true).

## Which Creator Hub dashboard to watch
- Creator Hub > Analytics > Funnels > `LaunchFunnel`: where players quit. Compare each step to the one before; the biggest relative drop is the next thing to fix.
- Creator Hub > Analytics > Economy > Tips: Sources and Sinks by `transaction` name.
- Creator Hub > Analytics > Custom events > `run_ended`, `boss_lost`, `tutorial_skipped`: break down by the field names above.
- Event names, step names and fields are fixed in code; changing one starts a new series, so rename only before launch.
