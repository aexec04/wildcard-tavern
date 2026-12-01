# Dev loop

Run from the repo root with `texlua tools/run_tests_local.lua [flags]`.

- No flag: whole suite, about 36 s (was about 57 s), same pass and fail names as before.
- `--filter <text>`: tests whose name contains the text (case blind, repeatable). A few seconds.
- `--file <name>`: tests defined in a test file whose name contains the text (MapBeat, ShopCounter, EngineTests).
- `--fast`: skips sims and audits (about 28 s) and the source lints.
- `--times`: lists the 25 slowest tests, the 10 slowest files and stage timings.
- `--list`: prints the selected tests and exits. `--full-studio`: no io Studio pass for every test, not only the ones that can differ. `--lint`: lints with a subset.
- Subset runs skip the lints. Always do one full run before a commit.

Test order is not stable between runs (some names are built from pairs()), so compare sorted lists of test names.

Studio reload: `tools/studio_reload.sh` (see its header).
Repo hygiene: `texlua tools/check_repo.lua`.
