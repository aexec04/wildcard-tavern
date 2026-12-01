#!/usr/bin/env bash
# Touches src/Shared/Tests/EngineTests.lua so Rojo/Studio reloads it, without growing the file.
# Strips trailing blank lines and any old "-- reload <n>" marker, then appends one fresh marker "-- reload <n+1>".
# Verifies the file still parses (texlua) and restores the original if not. Do NOT commit the marker churn:
#   git stash-free way: `git commit --only <paths>` never includes EngineTests.lua unless you list it.
# Usage: tools/studio_reload.sh [--count]   (--count only reports trailing blank lines)
cd "$(dirname "$0")/.." || exit 2
F=src/Shared/Tests/EngineTests.lua
blank=$(tac "$F" | awk 'NF==0{n++; next} {exit} END{print n+0}')
if [[ "${1:-}" == "--count" ]]; then echo "$blank trailing blank line(s) in $F"; exit 0; fi
cp "$F" "$F.reloadbak"
last=$(tac "$F" | awk 'NF==0{next} {print; exit}')
n=0
if [[ "$last" =~ ^--\ reload\ ([0-9]+)$ ]]; then n="${BASH_REMATCH[1]}"; fi
python3 - "$F" "$((n + 1))" <<'PY'
import re, sys
p, n = sys.argv[1], sys.argv[2]
s = open(p, encoding="utf8", newline="").read().rstrip()
s = re.sub(r"(\n-- reload \d+)+$", "", s).rstrip()
open(p, "w", encoding="utf8", newline="").write(s + "\n-- reload " + n + "\n")
PY
CHK=$(mktemp); echo 'local f,e=loadfile(arg[1]) if not f then io.stderr:write(e.."\n") os.exit(1) end' > "$CHK"
texlua "$CHK" "$F"; ok=$?; rm -f "$CHK"
if [ "$ok" -eq 0 ]; then
  rm -f "$F.reloadbak"; echo "reloaded: marker -- reload $((n + 1)), was $blank trailing blank line(s)"
else
  mv "$F.reloadbak" "$F"; echo "parse failed, original restored" >&2; exit 1
fi
