#!/usr/bin/env bash
# devdash installer: installs (or updates) the dashboard for the current user, or removes it
#
#   ./install.sh                     install / update in ~/.local (scripts in ~/.local/bin, library in ~/.local/lib/devdash)
#   ./install.sh --prefix DIR        install in DIR/bin and DIR/lib/devdash instead
#   ./install.sh --no-tilix          don't create the tilix profile of the dashboard
#   ./install.sh --no-shortcut       don't add the ctrl+alt+t shortcut (gnome)
#   ./install.sh --no-zshrc          don't touch ~/.zshrc (then source config/devdash.zsh by hand)
#   ./install.sh --check             only check the dependencies
#   ./install.sh --uninstall         remove the scripts, the library, the shortcut and the ~/.zshrc lines
#   ./install.sh --uninstall --purge also remove ~/.config/devdash, the saved state and the tilix profile
#
# The user's files are never overwritten: devdash.conf, btop.conf and the tilix profile are only created when missing.
# A previous install is copied to ~/.local/share/devdash/backup-<date> before it's replaced

set -euo pipefail

SOURCE=$(cd "${BASH_SOURCE[0]%/*}" && pwd)
PREFIX="$HOME/.local"
CONFIG="${DEVDASH_CONFIG:-$HOME/.config/devdash}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/devdash"
ZSHRC="${ZDOTDIR:-$HOME}/.zshrc"
TILIX=yes SHORTCUT=yes ZSHRC_EDIT=yes MODE=install PURGE=no
ZSHRC_BEGIN="# >>> devdash >>>"
ZSHRC_END="# <<< devdash <<<"
SHORTCUTS=/org/gnome/settings-daemon/plugins/media-keys
TILIX_PROFILES=/com/gexperts/Tilix/profiles

while (($#)); do
    case $1 in
    --prefix)
        PREFIX=$(realpath -m -- "${2:?--prefix needs a directory}")
        shift
        ;;
    --no-tilix) TILIX=no ;;
    --no-shortcut) SHORTCUT=no ;;
    --no-zshrc) ZSHRC_EDIT=no ;;
    --check) MODE=check ;;
    --uninstall) MODE=uninstall ;;
    --purge) PURGE=yes ;;
    -h | --help)
        sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    *)
        echo "install.sh: unknown option $1 (--help lists them)" >&2
        exit 2
        ;;
    esac
    shift
done

BIN="$PREFIX/bin"
LIB="$PREFIX/lib/devdash"

if [[ -t 1 ]]; then
    ok=$'\e[32m' warn=$'\e[33m' bad=$'\e[31m' dim=$'\e[2m' reset=$'\e[0m'
else
    ok="" warn="" bad="" dim="" reset=""
fi
say() { printf '%s\n' "$*"; }
step() { printf '%s›%s %s\n' "$ok" "$reset" "$*"; }
note() { printf '%s!%s %s\n' "$warn" "$reset" "$*"; }

# "x.y" (or "x.ya") at least "x.y"
version_at_least() {
    local have=$1 need=$2
    [[ $(printf '%s\n%s\n' "$need" "$have" | sort -V | head -1) == "$need" ]]
}

# the dependencies: the required ones stop the install, the optional ones only lose a feature
check_dependencies() {
    local missing=0 command version what
    say "required:"
    for command in bash tmux fzf zsh git python3 curl jq less awk; do
        if ! command -v "$command" >/dev/null; then
            printf '  %s✗ %-8s%s missing\n' "$bad" "$command" "$reset"
            missing=1
            continue
        fi
        version=""
        case $command in
        bash) version=${BASH_VERSION%%(*} ;;
        tmux) version=$(tmux -V | awk '{ print $2 }') ;;
        fzf) version=$(fzf --version | awk '{ print $1 }') ;;
        esac
        what="ok"
        case $command in
        bash) version_at_least "$version" 5.0 || { what="needs 5.0 or newer"; missing=1; } ;;
        tmux) version_at_least "${version//[a-z]/}" 3.3 || { what="needs 3.3 or newer"; missing=1; } ;;
        fzf) version_at_least "$version" 0.59 || { what="needs 0.59 or newer"; missing=1; } ;;
        esac
        if [[ $what == ok ]]; then
            printf '  %s✓ %-8s%s %s\n' "$ok" "$command" "$reset" "$version"
        else
            printf '  %s✗ %-8s%s %s (%s)\n' "$bad" "$command" "$reset" "$version" "$what"
        fi
    done
    say "optional:"
    while IFS='|' read -r command what; do
        if command -v "$command" >/dev/null; then
            printf '  %s✓ %-12s%s %s\n' "$ok" "$command" "$reset" "$what"
        else
            printf '  %s· %-12s%s %s%s (missing)%s\n' "$warn" "$command" "$reset" "$what" "$dim" "$reset"
        fi
    done <<'EOF'
tilix|the window of the dashboard (devdash; without it: devdash-tmux in any terminal)
dconf|the tilix profile and its colors
gsettings|the ctrl+alt+t shortcut (gnome)
btop|the system pane
docker|the docker tab, logs and container shells
kubectl|the k8s tab
batcat|highlighted files in the viewer and the git diffs (bat)
tree|directories in the viewer
chafa|images in the viewer
pdftotext|pdfs in the viewer (poppler-utils)
unzip|zip contents in the viewer
xclip|copy paths, urls and commands (y)
notify-send|desktop notifications of the containers (libnotify-bin)
code|open files in vscode (o)
xdg-open|open the urls of the ports tab
ss|the ports tab (iproute2)
EOF
    return "$missing"
}

# copy a file over another one in one step (a running script keeps reading the old one)
install_file() {
    local from=$1 to=$2 mode=$3
    cp -f -- "$from" "$to.new.$$"
    chmod "$mode" "$to.new.$$"
    mv -f -- "$to.new.$$" "$to"
}

backup_previous() {
    local backup
    [[ -e $BIN/devdash || -d $LIB ]] || return 0
    backup="$HOME/.local/share/devdash/backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$backup/bin" "$backup/lib"
    cp -a "$BIN"/devdash* "$backup/bin/" 2>/dev/null || true
    [[ -d $LIB ]] && cp -a "$LIB/." "$backup/lib/"
    step "previous install copied to $backup"
}

install_files() {
    local file
    mkdir -p "$BIN" "$LIB/themes" "$CONFIG/xdg/btop/themes" "$STATE"
    chmod 700 "$STATE"
    for file in "$SOURCE"/bin/devdash*; do install_file "$file" "$BIN/${file##*/}" 755; done
    for file in "$SOURCE"/lib/devdash/*; do
        if [[ -f $file ]]; then install_file "$file" "$LIB/${file##*/}" 644; fi
    done
    for file in "$SOURCE"/lib/devdash/themes/*.conf; do install_file "$file" "$LIB/themes/${file##*/}" 644; done
    install_file "$SOURCE/config/devdash.zsh" "$CONFIG/devdash.zsh" 644
    step "scripts in $BIN, library in $LIB"

    # btop: its own configuration (only the dashboard's btop reads it), made once
    if [[ ! -f $CONFIG/xdg/btop/btop.conf ]]; then
        sed "s|@BTOP_THEME@|$CONFIG/xdg/btop/themes/devdash-dark.theme|" "$SOURCE/config/btop/btop.conf" \
            >"$CONFIG/xdg/btop/btop.conf"
        step "btop configuration in $CONFIG/xdg/btop"
    fi

    "$BIN/devdash-config" --init
    step "configuration in $CONFIG/devdash.conf (customize it with alt-, in the dashboard)"
}

# the tilix profile of the dashboard: no scrollbar, no bell, block cursor; its colors come from the theme
tilix_profile() {
    local uuid="" list path
    [[ $TILIX == yes ]] || return 0
    command -v tilix >/dev/null && command -v dconf >/dev/null || {
        note "no tilix or dconf: no tilix profile (run devdash-tmux in a terminal to open the dashboard)"
        return 0
    }
    [[ -r $CONFIG/tilix-profile-uuid ]] && uuid=$(cat "$CONFIG/tilix-profile-uuid")
    if [[ -n $uuid && -n $(dconf read "$TILIX_PROFILES/$uuid/visible-name") ]]; then
        step "tilix profile DevDash already there ($uuid)"
        return 0
    fi
    uuid=$(cat /proc/sys/kernel/random/uuid)
    path="$TILIX_PROFILES/$uuid"
    list=$(dconf read "$TILIX_PROFILES/list")
    if [[ -z $list || $list == "@as []" ]]; then
        list="['$uuid']"
    else
        list="${list%]}, '$uuid']"
    fi
    dconf write "$TILIX_PROFILES/list" "$list"
    dconf write "$path/visible-name" "'DevDash'"
    dconf write "$path/use-theme-colors" "false"
    dconf write "$path/bold-color-set" "true"
    dconf write "$path/bold-is-bright" "false"
    dconf write "$path/cursor-colors-set" "true"
    dconf write "$path/highlight-colors-set" "true"
    dconf write "$path/cursor-shape" "'block'"
    dconf write "$path/cursor-blink-mode" "'off'"
    dconf write "$path/show-scrollbar" "false"
    dconf write "$path/terminal-bell" "'none'"
    dconf write "$path/scrollback-lines" "10000"
    dconf write "$path/login-shell" "false"
    printf '%s\n' "$uuid" >"$CONFIG/tilix-profile-uuid"
    step "tilix profile DevDash created ($uuid)"
}

# ~/.zshrc: the hook that keeps the files tree in the directory of the dashboard shell
zshrc_block() {
    [[ $ZSHRC_EDIT == yes ]] || return 0
    # the block, or a line of the user's own that already loads it
    if [[ -f $ZSHRC ]] && grep -qE "^[^#]*devdash\.zsh" "$ZSHRC"; then
        step "$ZSHRC already loads devdash.zsh"
        return 0
    fi
    {
        printf '\n%s\n' "$ZSHRC_BEGIN"
        printf '# devdash: keeps the files tree of the dashboard in sync with its shell (only active inside the dashboard)\n'
        local config=$CONFIG
        # $HOME as such, when the configuration is in it
        [[ $config == "$HOME"/* ]] && config="\$HOME${config#"$HOME"}"
        printf '[[ -r "%s/devdash.zsh" ]] && source "%s/devdash.zsh"\n' "$config" "$config"
        printf '%s\n' "$ZSHRC_END"
    } >>"$ZSHRC"
    step "$ZSHRC loads devdash.zsh"
}

zshrc_remove() {
    [[ -f $ZSHRC ]] && grep -qF "$ZSHRC_BEGIN" "$ZSHRC" || return 0
    awk -v begin="$ZSHRC_BEGIN" -v end="$ZSHRC_END" '$0 == begin { skip = 1; next } $0 == end { skip = 0; next } !skip' \
        "$ZSHRC" >"$ZSHRC.devdash.$$" && mv -f "$ZSHRC.devdash.$$" "$ZSHRC"
    step "devdash lines removed from $ZSHRC"
}

# the gnome custom shortcut that runs devdash, if any ("" if none)
shortcut_path() {
    local path
    for path in $(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings 2>/dev/null |
        grep -o "'[^']*'" | tr -d "'"); do
        [[ $(dconf read "${path}command" 2>/dev/null) == *"/devdash"* ]] && { printf '%s\n' "$path"; return 0; }
    done
    return 0
}

# ctrl+alt+t opens the dashboard (gnome; other desktops: a shortcut to $BIN/devdash by hand)
shortcut_add() {
    local path list index=0
    [[ $SHORTCUT == yes ]] || return 0
    command -v gsettings >/dev/null && command -v dconf >/dev/null || {
        note "no gsettings: add a shortcut to $BIN/devdash in your desktop by hand"
        return 0
    }
    path=$(shortcut_path)
    if [[ -n $path ]]; then
        # keeps the arguments of the user's own command (e.g. a directory) when it already runs this devdash
        [[ $(dconf read "${path}command") == "'$BIN/devdash"[\ \']* ]] || dconf write "${path}command" "'$BIN/devdash'"
        step "shortcut $(dconf read "${path}binding") already there"
        return 0
    fi
    list=$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)
    while [[ $list == *"custom$index/"* ]]; do ((index += 1)); done
    path="$SHORTCUTS/custom-keybindings/custom$index/"
    if [[ $list == "@as []" || $list == "[]" ]]; then list="['$path']"; else list="${list%]}, '$path']"; fi
    dconf write "${path}name" "'devdash'"
    dconf write "${path}command" "'$BIN/devdash'"
    dconf write "${path}binding" "'<Control><Alt>t'"
    gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$list"
    step "shortcut ctrl+alt+t → devdash (if it was the terminal's, gnome settings shows the clash)"
}

shortcut_remove() {
    local path list
    command -v gsettings >/dev/null && command -v dconf >/dev/null || return 0
    path=$(shortcut_path)
    [[ -n $path ]] || return 0
    list=$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)
    list=${list//"'$path', "/}
    list=${list//", '$path'"/}
    list=${list//"'$path'"/}
    gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$list"
    dconf reset -f "$path"
    step "shortcut removed"
}

uninstall() {
    local uuid="" list
    rm -f "$BIN"/devdash "$BIN"/devdash-*
    rm -rf "$LIB"
    step "scripts and library removed from $PREFIX"
    shortcut_remove
    zshrc_remove
    [[ $PURGE == yes ]] || {
        note "kept: $CONFIG (configuration) and $STATE (saved state); --purge removes them and the tilix profile"
        return 0
    }
    if command -v dconf >/dev/null && [[ -r $CONFIG/tilix-profile-uuid ]]; then
        uuid=$(cat "$CONFIG/tilix-profile-uuid")
        if [[ -n $uuid ]]; then
            list=$(dconf read "$TILIX_PROFILES/list")
            list=${list//"'$uuid', "/}
            list=${list//", '$uuid'"/}
            list=${list//"'$uuid'"/}
            # an empty list needs its type: dconf can't infer it from []
            [[ -z $list || $list == "[]" ]] && list="@as []"
            dconf write "$TILIX_PROFILES/list" "$list"
            dconf reset -f "$TILIX_PROFILES/$uuid/"
            step "tilix profile removed"
        fi
    fi
    rm -rf "$CONFIG" "$STATE"
    step "configuration and saved state removed"
}

case $MODE in
check) check_dependencies ;;
uninstall)
    tmux -L "${DEVDASH_TMUX_SOCKET:-devdash}" has-session -t devdash 2>/dev/null && note "a dashboard is running: close it (or tmux -L devdash kill-server)"
    uninstall
    ;;
install)
    check_dependencies || {
        printf '\n%sinstall.sh: install the missing tools above first%s\n' "$bad" "$reset" >&2
        exit 1
    }
    say ""
    backup_previous
    install_files
    tilix_profile
    shortcut_add
    zshrc_block
    if tmux -L "${DEVDASH_TMUX_SOCKET:-devdash}" has-session -t devdash 2>/dev/null; then
        note "a dashboard is running: close it and open it again to use this version"
    else
        # the files made from the configuration: tmux, btop theme, tilix colors
        "$BIN/devdash-config" --apply
    fi
    [[ :$PATH: == *":$BIN:"* ]] || note "$BIN isn't in PATH: add it (e.g. export PATH=\"$BIN:\$PATH\" in $ZSHRC)"
    say ""
    say "done: ctrl+alt+t (or devdash [DIR]) opens the dashboard; alt-? shows its keys, alt-, customizes it"
    ;;
esac
