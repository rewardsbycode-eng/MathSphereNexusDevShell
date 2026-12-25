#!/usr/bin/env bash
# NexuShell ble.sh optional integration test loop.
# Sources the real ble-offer-step.sh and verifies detection, preflight,
# skip/EOF handling, timestamped backups, --noattach placement before
# the NexuShell block, trailing ble-attach, missing .bashrc, and
# re-run idempotency. Never clones or installs anything.
SRC="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS  $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL  $1"; }
eq()  { [ "$2" = "$3" ] && ok "$1" || { bad "$1"; echo "      want: $3"; echo "      got:  $2"; }; }
has() { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1"; echo "      missing: $3" ;; esac; }

# shellcheck disable=SC1091
. "$SRC/ble-offer-step.sh"

# B1: absent -> detect returns 1
H1="$T/h1"; mkdir -p "$H1"
HOME="$H1" ble_detect; eq "B1 absent ble.sh detected as missing" "$?" "1"

# B2: present -> detect returns 0
mkdir -p "$H1/.local/share/blesh"; touch "$H1/.local/share/blesh/ble.sh"
HOME="$H1" ble_detect; eq "B2 present ble.sh detected" "$?" "0"

# B3-B5: wiring inserts --noattach before # >>> nexushell >>>, appends ble-attach, backs up
H2="$T/h2"; mkdir -p "$H2"
cat > "$H2/.bashrc" <<'EOF'
# my bashrc
# nexushell comment line before block
# >>> nexushell >>>
[ -f "$HOME/.nexushell/nexushell.bash" ] && . "$HOME/.nexushell/nexushell.bash"
# <<< nexushell <<<
EOF
OUT=$(HOME="$H2" ble_wire_bashrc)
RC=$?
eq "B3a wire exits 0" "$RC" "0"
BLE_LINE=$(grep -n 'blesh/ble.sh' "$H2/.bashrc" | head -1 | cut -d: -f1)
NX_LINE=$(grep -n '^# >>> nexushell >>>$' "$H2/.bashrc" | head -1 | cut -d: -f1)
ATT_LINE=$(grep -n 'ble-attach' "$H2/.bashrc" | head -1 | cut -d: -f1)
LAST_LINE=$(wc -l < "$H2/.bashrc" | tr -d ' ')
if [ -n "$BLE_LINE" ] && [ -n "$NX_LINE" ] && [ "$BLE_LINE" -lt "$NX_LINE" ]; then
    ok "B3b --noattach source line placed before NexuShell marker (not comment)"
else
    bad "B3b --noattach source line placed before NexuShell marker (not comment)"
    echo "      ble=$BLE_LINE nx=$NX_LINE"
fi
[ "$BLE_LINE" = "$((NX_LINE - 1))" ] \
    && ok "B3c --noattach sits directly before # >>> nexushell >>>" \
    || bad "B3c --noattach sits directly before # >>> nexushell >>>"
eq "B4 ble-attach appended as last line" "$ATT_LINE" "$LAST_LINE"
compgen -G "$H2/.bashrc.ble-bak-*" >/dev/null \
    && ok "B5 timestamped .bashrc.ble-bak-* created" \
    || bad "B5 timestamped .bashrc.ble-bak-* created"

# B6: re-running wiring is idempotent
HOME="$H2" ble_wire_bashrc >/dev/null
eq "B6a idempotent re-run keeps one source line" "$(grep -c 'blesh/ble.sh' "$H2/.bashrc")" "1"
eq "B6b idempotent re-run keeps one ble-attach line" "$(grep -c 'ble-attach' "$H2/.bashrc")" "1"

# B7: missing .bashrc is created cleanly with both lines
H3="$T/h3"; mkdir -p "$H3"
HOME="$H3" ble_wire_bashrc >/dev/null; RC=$?
eq "B7a missing .bashrc handled cleanly" "$RC" "0"
eq "B7b new .bashrc has source line" "$(grep -c 'blesh/ble.sh' "$H3/.bashrc")" "1"
eq "B7c new .bashrc has ble-attach line" "$(grep -c 'ble-attach' "$H3/.bashrc")" "1"

# B8: preflight stops honestly when git/make/gawk are missing
EMPTYBIN="$T/emptybin"; mkdir -p "$EMPTYBIN"
H4="$T/h4"; mkdir -p "$H4"; printf '# untouched\n' > "$H4/.bashrc"
OUT=$(printf 'yes\n' | env HOME="$H4" PATH="$EMPTYBIN" /bin/bash -c ". '$SRC/ble-offer-step.sh'; ble_offer")
RC=$?
eq "B8a missing tools stops non-zero" "$RC" "1"
has "B8b preflight names git" "$OUT" "git"
has "B8c preflight names make" "$OUT" "make"
has "B8d preflight names gawk" "$OUT" "gawk"
eq "B8e .bashrc untouched when preflight stops" "$(cat "$H4/.bashrc")" "# untouched"

# B9: decline and EOF skip cleanly with exit 0 and no changes
H5="$T/h5"; mkdir -p "$H5"; printf '# untouched\n' > "$H5/.bashrc"
OUT=$(printf 'no\n' | HOME="$H5" ble_offer); RC=$?
eq "B9a decline exits 0" "$RC" "0"
has "B9b decline reports skipped" "$OUT" "Skipped"
OUT=$(printf '' | HOME="$H5" ble_offer); RC=$?
eq "B9c EOF exits 0" "$RC" "0"
eq "B9d .bashrc untouched on decline/EOF" "$(cat "$H5/.bashrc")" "# untouched"

echo "----------------------------------------"
echo "RESULT: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
