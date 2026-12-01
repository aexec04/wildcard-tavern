# TODO LATER (paid art steps, run when there is budget)

Status: art money ran out on 2026-12-01. The code for both items below is already committed and falls back to the current look until the ids land. Nothing here blocks play.

Run every command from the Mac Terminal, one after another, in `~/Desktop/wildcard-tavern`. Then tell Claude, who will commit the ids and check them live in Studio.

## 1. Meadow Picnic illustrated card faces (pilot, 12 images, about $1.84)

What it gives: a painted frame, four Aces, Jack, Queen, King and four pips for the Meadow Picnic set, so the cards look like real card art instead of a tinted face.

```
cd ~/Desktop/wildcard-tavern
python3 tools/patron_art/generate_patron_art.py generate -c card_faces --set meadow_picnic
python3 tools/patron_art/generate_patron_art.py upload -c card_faces --set meadow_picnic
python3 tools/patron_art/generate_patron_art.py lua -c card_faces
```

Look at the generated pictures in art-wip before upload. If the pips or Aces have pink or magenta in them, or the courts look wrong, regenerate that piece with `--force`.

If the pilot looks good, the other 13 sets cost about $24 more (add `--include-held`).

## 2. Night constellation sky for the Badges Night page (1 image, about $0.17)

What it gives: a night-sky picture so the four Night badges sit as a constellation instead of floating in front of a house.

```
cd ~/Desktop/wildcard-tavern
python3 tools/patron_art/generate_patron_art.py generate -c badge_night_sky
```

Open `art-wip/badge_night_sky/badge_night_sky_scene.png`. The four open spots must be empty dark sky, rising from lower left to upper right. If stars sit in them, regenerate with `--force`. Then:

```
python3 tools/patron_art/generate_patron_art.py upload -c badge_night_sky
python3 tools/patron_art/generate_patron_art.py lua -c badge_night_sky
```

## Other open items, no cost

- Real phone test (the user's own device).
- Roblox publish checklist: age questionnaire, store copy, moderation check, redeem codes.
- Weak-Patron review and harder Nights 9 to 12.
- Push the branch from the user's terminal (git push is blocked from the agent environment).
