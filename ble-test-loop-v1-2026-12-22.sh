#!/usr/bin/env bash
# ble integration test loop v1: detection both ways, no real install.
set -u
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1 (got $2 want $3)"; fail=$((fail+1)); fi; }

TMPHOME="$(mktemp -d)"
# Case 1: absent -> detect says no
HOME="$TMPHOME" bash -c '[ -f "$HOME/.local/share/blesh/ble.sh" ]'; check "absent-detected" "$?" "1"
# Case 2: present -> detect says yes
mkdir -p "$TMPHOME/.local/share/blesh"; touch "$TMPHOME/.local/share/blesh/ble.sh"
HOME="$TMPHOME" bash -c '[ -f "$HOME/.local/share/blesh/ble.sh" ]'; check "present-detected" "$?" "0"
# Case 3: line order - ble before nexushell
printf 'source nexushell.bash\n' > "$TMPHOME/.bashrc"
HOME="$TMPHOME" python3 - <<'PY'
import os
path = os.path.expanduser('~/.bashrc')
lines = open(path).readlines()
ble = '[[ $- == *i* ]] && source ~/.local/share/blesh/ble.sh --noattach\n'
i = next((n for n, l in enumerate(lines) if 'nexushell' in l.lower()), len(lines))
lines.insert(i, ble)
open(path, 'w').writelines(lines)
PY
first="$(head -1 "$TMPHOME/.bashrc")"
case "$first" in *blesh*) check "ble-line-first" "yes" "yes";; *) check "ble-line-first" "no" "yes";; esac
rm -rf "$TMPHOME"
echo "ble test loop: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
