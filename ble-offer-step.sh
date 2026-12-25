#!/usr/bin/env bash
# MathSphereNexusDevShell - optional ble.sh integration offer step
# A product of MathSphere Nexus.
# ble.sh (Bash Line Editor) by akinomyoga, BSD-3-Clause: https://github.com/akinomyoga/ble.sh
# Optional integration: detects ble.sh, offers to install it from its
# official repo only with a clear yes, checks git/make/gawk before
# cloning, takes a timestamped ~/.bashrc backup, wires both --noattach
# (before the NexuShell block) and ble-attach (at the end) idempotently,
# and verifies ble.sh is in place before claiming success.

ble_detect() { [ -f "$HOME/.local/share/blesh/ble.sh" ]; }

ble_missing_tools() {
  local missing=""
  command -v git  >/dev/null 2>&1 || missing="$missing git"
  command -v make >/dev/null 2>&1 || missing="$missing make"
  command -v gawk >/dev/null 2>&1 || missing="$missing gawk"
  printf '%s' "${missing# }"
}

ble_wire_bashrc() {
  local rc="$HOME/.bashrc" bak=""
  if [ -f "$rc" ]; then
    bak="$rc.ble-bak-$(date +%Y%m%d-%H%M%S)"
    cp "$rc" "$bak" \
      || { echo "Stopped: could not back up $rc. Nothing wired."; return 1; }
    echo "backup: $bak"
  fi
  python3 - "$rc" <<'PY' || { echo "Stopped: wiring failed.${bak:+ Backup kept at $bak}"; return 1; }
import os, sys

path = sys.argv[1]
if os.path.exists(path):
    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()
else:
    lines = []

if lines and not lines[-1].endswith("\n"):
    lines[-1] += "\n"

ble_src = '[[ $- == *i* ]] && source ~/.local/share/blesh/ble.sh --noattach\n'
ble_att = '[[ ${BLE_VERSION-} ]] && ble-attach\n'
changed = False

if not any("blesh/ble.sh" in l for l in lines):
    idx = next((n for n, l in enumerate(lines) if l.strip() == "# >>> nexushell >>>"), None)
    if idx is None:
        idx = next((n for n, l in enumerate(lines) if "nexushell" in l.lower()), 0)
    lines.insert(idx, ble_src)
    print("ble.sh source line (--noattach) inserted before NexuShell")
    changed = True
else:
    print("ble.sh source line already present")

if not any("ble-attach" in l for l in lines):
    lines.append(ble_att)
    print("ble-attach line appended at end of .bashrc")
    changed = True
else:
    print("ble-attach line already present")

if changed or not os.path.exists(path):
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(lines)
PY
}

ble_offer() {
  if ble_detect; then
    echo "  ble.sh: present - bash ghost text available."
    return 0
  fi
  echo "  Ghost text in bash needs ble.sh (Bash Line Editor by akinomyoga, BSD-3-Clause)."
  echo "  Fish already has ghost text; ble.sh is optional and changes bash line editing."
  printf "  Install ble.sh now from its official repo? [y/N] "
  local answer=""
  read -r answer || answer=""
  case "$answer" in
    y|Y|yes|YES) ;;
    *) echo "  Skipped ble.sh. Everything else works; run the guide again any time to accept."; return 0 ;;
  esac
  local missing
  missing="$(ble_missing_tools)"
  if [ -n "$missing" ]; then
    echo "  Stopped: ble.sh builds with tools this machine does not have yet: $missing"
    echo "  Install them first:  sudo apt-get install -y $missing"
    echo "  Then run this step again. Nothing was changed."
    return 1
  fi
  echo "  Installing ble.sh with your yes..."
  if [ ! -d "$HOME/.local/share/ble.sh-src/.git" ]; then
    git clone --recursive --depth 1 --shallow-submodules \
      https://github.com/akinomyoga/ble.sh.git "$HOME/.local/share/ble.sh-src" \
      || { echo "  Stopped: clone failed. Nothing was changed."; return 1; }
  else
    echo "  Source already cloned; reusing it."
  fi
  make -C "$HOME/.local/share/ble.sh-src" install PREFIX="$HOME/.local" \
    || { echo "  Stopped: build failed. Your shell is unchanged."; return 1; }
  ble_wire_bashrc || return 1
  if ble_detect; then
    echo "  ble.sh installed and verified. Open a new terminal; ghost text greets you in bash."
  else
    echo "  Stopped: install finished but ble.sh was not found where expected."
    return 1
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -u
  ble_offer
fi
