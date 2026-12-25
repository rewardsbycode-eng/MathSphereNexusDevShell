# ============================================================
#  Virtualenv Wizard  (private setup)
#  Commands:
#    venv [name]   create ./venv + activate, or activate if exists
#    list          numbered menu; pick by number or name
#    venvrm <name> delete an env (confirmation required)
#    venvls        plain list (script-friendly)
# ============================================================

# Where to LOOK for existing envs (searched recursively, plus $PWD/venv).
# New envs always live at $PWD/venv inside the current project folder;
# legacy central folders remain readable here and are never created.
export VENV_SEARCH_DIRS=(
    "$HOME/.virtualenvs"
    "$HOME/venvs"
    "$HOME"
)

# --- color helpers ---
_vw_green()  { printf '\033[32m%s\033[0m' "$1"; }
_vw_yellow() { printf '\033[33m%s\033[0m' "$1"; }
_vw_red()    { printf '\033[31m%s\033[0m' "$1"; }
_vw_bold()   { printf '\033[1m%s\033[0m'  "$1"; }

# Read the prompt name recorded in pyvenv.cfg, if present.
_venv_cfg_prompt() {
    local cfg="$1/pyvenv.cfg" line val
    [[ -f "$cfg" ]] || return 1
    while IFS= read -r line; do
        if [[ "$line" =~ ^[[:space:]]*prompt[[:space:]]*=[[:space:]]*(.*)$ ]]; then
            val="${BASH_REMATCH[1]}"
            # trim surrounding whitespace
            val="${val#"${val%%[![:space:]]*}"}"
            val="${val%"${val##*[![:space:]]}"}"
            # strip matching single or double quotes
            if [[ ${#val} -ge 2 && "${val:0:1}" == "'" && "${val: -1}" == "'" ]]; then
                val="${val:1:${#val}-2}"
            elif [[ ${#val} -ge 2 && "${val:0:1}" == '"' && "${val: -1}" == '"' ]]; then
                val="${val:1:${#val}-2}"
            fi
            [[ -n "$val" ]] && printf '%s\n' "$val" && return 0
        fi
    done < "$cfg"
    return 1
}

# Derive the friendly display name for a venv path.
_venv_name_for_path() {
    local path="$1" base parent prompt
    base="$(basename "$path")"
    parent="$(basename "$(dirname "$path")")"
    case "$base" in
        venv|env|.venv|virtualenv)
            if prompt="$(_venv_cfg_prompt "$path")"; then
                printf '%s\n' "$prompt"
            else
                printf '%s\n' "$parent"
            fi
            ;;
        *)
            printf '%s\n' "$base"
            ;;
    esac
}

# ------------------------------------------------------------
# _venv_scan  (internal)
#   Checks $PWD/venv first, then scans VENV_SEARCH_DIRS for
#   */bin/activate, computes a friendly name, dedupes, and fills:
#     _VENV_NAMES  (display names)
#     _VENV_PATHS  (full env paths, parallel array)
#   Rules for the name:
#     - folder basename is used normally
#     - if basename is generic (venv, env, .venv, virtualenv), use
#       prompt = from pyvenv.cfg if set, else the PARENT folder name
#     - skip reserved names that would collide with a command
# ------------------------------------------------------------
_venv_add_env() {
    local path="$1" name
    name="$(_venv_name_for_path "$path")"
    case "$name" in
        list|venv|venvrm|venvls|deactivate|activate|"")
            return 0 ;;
    esac
    [[ -n "${_venv_seen[$name]:-}" ]] && return 0
    _venv_seen[$name]=1
    _VENV_NAMES+=("$name")
    _VENV_PATHS+=("$path")
}

_venv_scan() {
    _VENV_NAMES=()
    _VENV_PATHS=()
    local root act
    local -A _venv_seen=()

    if [[ -f "$PWD/venv/bin/activate" ]]; then
        _venv_add_env "$PWD/venv"
    fi

    for root in "${VENV_SEARCH_DIRS[@]}"; do
        [[ -d "$root" ]] || continue
        while IFS= read -r act; do
            _venv_add_env "${act%/bin/activate}"
        done < <(find "$root" -type f -path '*/bin/activate' \
                    -not -path '*/.git/*' 2>/dev/null)
    done
}

# ------------------------------------------------------------
# venv [name]
# ------------------------------------------------------------
venv() {
    local name="${1:-}"
    if [[ -z "$name" ]]; then
        name="$(basename "$PWD")"
    fi

    case "$name" in
        list|venv|venvrm|venvls|deactivate|activate|"")
            echo "$(_vw_red "Error:") '$name' is reserved. Pick another name."
            return 1
            ;;
    esac

    # look for an existing env by name
    _venv_scan
    local envpath="" i existing_name
    for i in "${!_VENV_NAMES[@]}"; do
        if [[ "${_VENV_NAMES[$i]}" == "$name" ]]; then
            envpath="${_VENV_PATHS[$i]}"
            break
        fi
    done

    if [[ -n "$envpath" ]]; then
        echo "$(_vw_green "Activating existing env:") $name  ($envpath)"
    else
        envpath="$PWD/venv"
        if [[ -e "$envpath" ]]; then
            existing_name="$(_venv_name_for_path "$envpath")"
            echo "$(_vw_red "Error:") $envpath already exists (named '$existing_name'). Activate it with 'venv $existing_name' or remove it first."
            return 1
        fi
        echo "$(_vw_yellow "Creating new env:") $name  ->  $envpath"
        python3 -m venv --prompt "$name" "$envpath" || { echo "$(_vw_red "Failed to create env.")"; return 1; }
    fi

    # shellcheck disable=SC1091
    source "$envpath/bin/activate"
    echo "$(_vw_green "Activated:") $name  (python: $(which python))"
}

# ------------------------------------------------------------
# list  — numbered menu
# ------------------------------------------------------------
list() {
    _venv_scan

    if [[ ${#_VENV_NAMES[@]} -eq 0 ]]; then
        echo "No virtualenvs found in:"
        printf '  %s\n' "$PWD/venv" "${VENV_SEARCH_DIRS[@]}"
        echo "Create one with: venv [name]"
        return 1
    fi

    echo
    echo "$(_vw_bold "Available virtualenvs"):"
    echo "----------------------------------------------------------------"
    local i
    for i in "${!_VENV_NAMES[@]}"; do
        printf "  %2d) %-24s %s\n" "$((i+1))" "${_VENV_NAMES[$i]}" "${_VENV_PATHS[$i]}"
    done
    echo "----------------------------------------------------------------"

    local choice
    read -r -p "Pick a number or name (blank to cancel): " choice

    [[ -z "$choice" ]] && { echo "Cancelled."; return 0; }

    if [[ "$choice" =~ ^[0-9]+$ ]]; then
        local idx=$((choice-1))
        if (( idx < 0 || idx >= ${#_VENV_NAMES[@]} )); then
            echo "$(_vw_red "Error:") invalid number '$choice'."
            return 1
        fi
        choice="${_VENV_NAMES[$idx]}"
    fi

    local n found=0
    for n in "${_VENV_NAMES[@]}"; do
        [[ "$n" == "$choice" ]] && found=1 && break
    done
    (( found == 0 )) && { echo "$(_vw_red "Error:") no env named '$choice'."; return 1; }

    venv "$choice"
}

# ------------------------------------------------------------
# venvls  — plain list
# ------------------------------------------------------------
venvls() {
    _venv_scan
    if [[ ${#_VENV_NAMES[@]} -eq 0 ]]; then
        echo "No virtualenvs found."
        return 0
    fi
    printf '%s\n' "${_VENV_NAMES[@]}"
}

# ------------------------------------------------------------
# venvrm <name>
# ------------------------------------------------------------
venvrm() {
    local name="$1"
    [[ -z "$name" ]] && { echo "usage: venvrm <name>"; return 1; }

    _venv_scan
    local envpath="" i
    for i in "${!_VENV_NAMES[@]}"; do
        if [[ "${_VENV_NAMES[$i]}" == "$name" ]]; then
            envpath="${_VENV_PATHS[$i]}"
            break
        fi
    done

    [[ -z "$envpath" ]] && { echo "$(_vw_red "Error:") no env named '$name'."; return 1; }

    if [[ -n "$VIRTUAL_ENV" && "$VIRTUAL_ENV" == "$envpath" ]]; then
        echo "$(_vw_red "Error:") '$name' is active. Run 'deactivate' first."
        return 1
    fi

    local reply
    read -r -p "Delete '$name' at $envpath? [y/N] " reply
    case "$reply" in
        y|Y|yes|YES) rm -rf "$envpath" && echo "$(_vw_green "Deleted:") $name" ;;
        *)           echo "Cancelled." ;;
    esac
}
