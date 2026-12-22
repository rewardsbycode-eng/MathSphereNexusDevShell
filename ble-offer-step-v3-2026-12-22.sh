#!/usr/bin/env bash
# MathSphereNexusDevShell - optional ble.sh integration offer step v3 (2026-12-22)
# A product of MathSphere Nexus.
# ble.sh (Bash Line Editor) by akinomyoga, BSD-3-Clause: https://github.com/akinomyoga/ble.sh
# v3: preflight checks make AND gawk together, names every missing tool.
# are named plainly and the step stops. (v1 printed success after make failed.)
set -u

ble_detect() { [ -f "$HOME/.local/share/blesh/ble.sh" ]; }

ble_offer() {
  if ble_detect; then
    echo "ble.sh: present - bash ghost text available."
    return 0
  fi
  echo "Ghost text in bash needs ble.sh (Bash Line Editor, open source, BSD license)."
  echo "Fish already has ghost text; this completes the bash face."
  printf "Install ble.sh now from its official repo? [y/N] "
  read -r answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) echo "Skipped. Everything else works; run the guide again any time to accept."; return 0 ;;
  esac
  missing=""
  command -v make >/dev/null 2>&1 || missing="$missing make"
  command -v gawk >/dev/null 2>&1 || missing="$missing gawk"
  if [ -n "$missing" ]; then
    echo "Stopped: ble.sh builds with tools this machine does not have yet:$missing"
    echo "Install them first:  sudo apt-get install -y$missing"
    echo "Then run this step again. Nothing was changed."
    return 1
  fi
  echo "Installing ble.sh with your yes..."
  if [ ! -d "$HOME/.local/share/ble.sh-src/.git" ]; then
    git clone --recursive --depth 1 --shallow-submodules \
      https://github.com/akinomyoga/ble.sh.git "$HOME/.local/share/ble.sh-src" \
      || { echo "Stopped: clone failed. Nothing was changed."; return 1; }
  else
    echo "Source already cloned; reusing it."
  fi
  make -C "$HOME/.local/share/ble.sh-src" install PREFIX="$HOME/.local" \
    || { echo "Stopped: build failed. Your shell is unchanged."; return 1; }
  cp "$HOME/.bashrc" "$HOME/.bashrc.ble-bak" \
    || { echo "Stopped: could not back up .bashrc. Nothing wired."; return 1; }
  python3 - <<'PY' || { echo "Stopped: wiring failed. Backup kept at ~/.bashrc.ble-bak"; return 1; }
import os
path = os.path.expanduser('~/.bashrc')
lines = open(path).readlines()
ble = '[[ $- == *i* ]] && source ~/.local/share/blesh/ble.sh --noattach\n'
if not any('blesh/ble.sh' in l for l in lines):
    i = next((n for n, l in enumerate(lines) if 'nexushell' in l.lower()), len(lines))
    lines.insert(i, ble)
    open(path, 'w').writelines(lines)
    print('ble line inserted before the NexuShell line')
else:
    print('ble line already present')
PY
  if ble_detect; then
    echo "ble.sh installed and verified. Open a new terminal; ghost text greets you in bash."
  else
    echo "Stopped: install finished but ble.sh was not found where expected."
    return 1
  fi
}

ble_offer
