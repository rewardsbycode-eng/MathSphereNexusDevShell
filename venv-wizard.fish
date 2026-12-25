# ============================================================
#  Virtualenv Wizard  (fish port of venv-wizard.sh)
#  Commands:
#    venv [name]   create ./venv + activate, or activate if exists
#    list          numbered menu; pick by number or name
#    venvrm <name> delete an env (confirmation required)
#    venvls        plain list (script-friendly)
#
#  A faithful port of the bash wizard: same search folders, same
#  friendly-name rules, same messages, same refusals. Activation
#  sources the env's own bin/activate.fish, whose own prompt
#  machinery shows the (name) marker in fish.
# ============================================================

# Where to LOOK for existing envs (searched recursively, plus $PWD/venv).
# New envs always live at $PWD/venv inside the current project folder;
# legacy central folders remain readable here and are never created.
set -gx VENV_SEARCH_DIRS "$HOME/.virtualenvs" "$HOME/venvs" "$HOME"

# --- color helpers ---
function _vw_green
    printf '\033[32m%s\033[0m' "$argv[1]"
end
function _vw_yellow
    printf '\033[33m%s\033[0m' "$argv[1]"
end
function _vw_red
    printf '\033[31m%s\033[0m' "$argv[1]"
end
function _vw_bold
    printf '\033[1m%s\033[0m' "$argv[1]"
end

# Read the prompt name recorded in pyvenv.cfg, if present.
function _venv_cfg_prompt
    set -l cfg "$argv[1]/pyvenv.cfg"
    test -f "$cfg"; or return 1
    while read -l line
        set -l m (string match -r '^[[:space:]]*prompt[[:space:]]*=[[:space:]]*(.*)$' -- "$line")
        if test (count $m) -ge 2
            set -l val (string trim -- "$m[2]")
            if string match -qr "^'.*'\$" -- "$val"; and test (string length -- "$val") -ge 2
                set val (string sub -s 2 -e -1 -- "$val")
            else if string match -qr '^".*"$' -- "$val"; and test (string length -- "$val") -ge 2
                set val (string sub -s 2 -e -1 -- "$val")
            end
            if test -n "$val"
                printf '%s\n' "$val"
                return 0
            end
        end
    end < "$cfg"
    return 1
end

# Derive the friendly display name for a venv path.
function _venv_name_for_path
    set -l path "$argv[1]"
    set -l base (basename "$path")
    set -l parent (basename (dirname "$path"))
    switch "$base"
        case venv env .venv virtualenv
            set -l prompt (_venv_cfg_prompt "$path")
            if test $status -eq 0; and test -n "$prompt"
                printf '%s\n' "$prompt"
            else
                printf '%s\n' "$parent"
            end
        case '*'
            printf '%s\n' "$base"
    end
end

function _venv_add_env
    set -l path "$argv[1]"
    set -l name (_venv_name_for_path "$path")
    switch "$name"
        case list venv venvrm venvls deactivate activate ''
            return 0
    end
    contains -- "$name" $_VENV_NAMES; and return 0
    set -ga _VENV_NAMES "$name"
    set -ga _VENV_PATHS "$path"
end

# ------------------------------------------------------------
# _venv_scan  (internal)
#   Checks $PWD/venv first, then scans VENV_SEARCH_DIRS for
#   */bin/activate, computes a friendly name, dedupes, and fills:
#     _VENV_NAMES  (display names)
#     _VENV_PATHS  (full env paths, parallel list)
#   Rules for the name:
#     - folder basename is used normally
#     - if basename is generic (venv, env, .venv, virtualenv), use
#       prompt = from pyvenv.cfg if set, else the PARENT folder name
#     - skip reserved names that would collide with a command
# ------------------------------------------------------------
function _venv_scan
    set -g _VENV_NAMES
    set -g _VENV_PATHS

    if test -f "$PWD/venv/bin/activate"
        _venv_add_env "$PWD/venv"
    end

    for root in $VENV_SEARCH_DIRS
        test -d "$root"; or continue
        for act in (find "$root" -type f -path '*/bin/activate' -not -path '*/.git/*' 2>/dev/null)
            _venv_add_env (string replace -r '/bin/activate$' '' -- "$act")
        end
    end
end

# ------------------------------------------------------------
# venv [name]
# ------------------------------------------------------------
function venv
    set -l name ""
    if test (count $argv) -ge 1
        set name "$argv[1]"
    end

    if test -z "$name"
        set name (basename "$PWD")
    end

    switch "$name"
        case list venv venvrm venvls deactivate activate ''
            echo (_vw_red 'Error:') "'$name' is reserved. Pick another name."
            return 1
    end

    # look for an existing env by name
    _venv_scan
    set -l envpath ""
    for i in (seq (count $_VENV_NAMES))
        if test "$_VENV_NAMES[$i]" = "$name"
            set envpath "$_VENV_PATHS[$i]"
            break
        end
    end

    if test -n "$envpath"
        printf '%s %s  (%s)\n' (_vw_green 'Activating existing env:') "$name" "$envpath"
    else
        set envpath "$PWD/venv"
        if test -e "$envpath"
            set -l existing_name (_venv_name_for_path "$envpath")
            echo (_vw_red 'Error:') "$envpath already exists (named '$existing_name'). Activate it with 'venv $existing_name' or remove it first."
            return 1
        end
        printf '%s %s  ->  %s\n' (_vw_yellow 'Creating new env:') "$name" "$envpath"
        python3 -m venv --prompt "$name" "$envpath"
        or begin
            echo (_vw_red 'Failed to create env.')
            return 1
        end
    end

    source "$envpath/bin/activate.fish"
    printf '%s %s  (python: %s)\n' (_vw_green 'Activated:') "$name" (command -s python)
end

# ------------------------------------------------------------
# list  - numbered menu
# ------------------------------------------------------------
function list
    _venv_scan

    if test (count $_VENV_NAMES) -eq 0
        echo "No virtualenvs found in:"
        printf '  %s\n' "$PWD/venv" $VENV_SEARCH_DIRS
        echo "Create one with: venv [name]"
        return 1
    end

    echo
    printf '%s:\n' (_vw_bold 'Available virtualenvs')
    echo "----------------------------------------------------------------"
    for i in (seq (count $_VENV_NAMES))
        printf "  %2d) %-24s %s\n" $i "$_VENV_NAMES[$i]" "$_VENV_PATHS[$i]"
    end
    echo "----------------------------------------------------------------"

    read -P "Pick a number or name (blank to cancel): " choice

    if test -z "$choice"
        echo "Cancelled."
        return 0
    end

    if string match -qr '^[0-9]+$' -- "$choice"
        set -l idx (math $choice - 1)
        if test $idx -lt 0; or test $idx -ge (count $_VENV_NAMES)
            echo (_vw_red 'Error:') "invalid number '$choice'."
            return 1
        end
        set -l pick (math $idx + 1)
        set choice "$_VENV_NAMES[$pick]"
    end

    if not contains -- "$choice" $_VENV_NAMES
        echo (_vw_red 'Error:') "no env named '$choice'."
        return 1
    end

    venv "$choice"
end

# ------------------------------------------------------------
# venvls  - plain list
# ------------------------------------------------------------
function venvls
    _venv_scan
    if test (count $_VENV_NAMES) -eq 0
        echo "No virtualenvs found."
        return 0
    end
    printf '%s\n' $_VENV_NAMES
end

# ------------------------------------------------------------
# venvrm <name>
# ------------------------------------------------------------
function venvrm
    set -l name ""
    if test (count $argv) -ge 1
        set name "$argv[1]"
    end
    if test -z "$name"
        echo "usage: venvrm <name>"
        return 1
    end

    _venv_scan
    set -l envpath ""
    for i in (seq (count $_VENV_NAMES))
        if test "$_VENV_NAMES[$i]" = "$name"
            set envpath "$_VENV_PATHS[$i]"
            break
        end
    end

    if test -z "$envpath"
        echo (_vw_red 'Error:') "no env named '$name'."
        return 1
    end

    if set -q VIRTUAL_ENV; and test "$VIRTUAL_ENV" = "$envpath"
        echo (_vw_red 'Error:') "'$name' is active. Run 'deactivate' first."
        return 1
    end

    read -P "Delete '$name' at $envpath? [y/N] " reply
    switch "$reply"
        case y Y yes YES
            rm -rf "$envpath"; and echo (_vw_green 'Deleted:') $name
        case '*'
            echo "Cancelled."
    end
end
