# shellcheck shell=bash
# devdash: the panes of the dashboard (what each one runs, its tabs and keys) and the tmux they live in
#
# The window "main" shows the two sides (see devdash-switch); the panes not shown wait, still running, in the window
# "stash". Pane options: @name (what it is), @slot (left: the files side, right: the monitor side), @label, @before and
# @after (the tabs of its title line) and @hint (its keys, shown below the top bar while it's active)
#
# Sourced after common.sh (it uses the configuration and the palette)

DEVDASH_SOCKET=${DEVDASH_TMUX_SOCKET:-devdash}

# the dashboard tmux: the one that runs this (tmux exports TMUX to run-shell and to the panes), or its socket
devdash_tmux() {
    if [[ -n ${TMUX-} ]]; then tmux "$@"; else tmux -L "$DEVDASH_SOCKET" "$@"; fi
}

# keys for the hints line of tmux: the keys bright, what they do muted ("KEY TEXT" pairs; a "- TEXT" pair is a note)
devdash_tmux_hint() {
    local line="" separator=""
    while (($# >= 2)); do
        if [[ $1 == - ]]; then
            line+="${separator}#[fg=${DEVDASH_COLOR[muted]}]$2"
        else
            line+="${separator}#[fg=${DEVDASH_COLOR[accent2]}]$1#[fg=${DEVDASH_COLOR[muted]}] $2"
        fi
        separator="#[fg=${DEVDASH_COLOR[faint]}]  ·  "
        shift 2
    done
    printf '%s' "$line"
}

# a tmux key as it's read: M-h -> alt-h, C-Space -> ctrl-space, S-Tab -> shift-tab
devdash_key_label() {
    local key=$1 label=""
    while [[ $key =~ ^([CMS])-(.+)$ ]]; do
        case ${BASH_REMATCH[1]} in C) label+="ctrl-" ;; M) label+="alt-" ;; S) label+="shift-" ;; esac
        key=${BASH_REMATCH[2]}
    done
    [[ ${#key} -gt 1 ]] && key=${key,,}
    printf '%s%s' "$label" "$key"
}

# the panes the configuration enables, in the order they're created
devdash_pane_names() {
    printf '%s\n' tree viewer monitor shell
    devdash_conf_on layout.system && echo system
    devdash_conf_on layout.notifications && [[ -z ${DEVDASH_NO_NOTIFY-} ]] && echo notifier
    return 0
}

# what a pane runs
devdash_pane_command() {
    case $1 in
    tree) printf '%s' "$DEVDASH_BIN/devdash-files" ;;
    viewer) printf '%s' "$DEVDASH_BIN/devdash-viewer" ;;
    monitor) printf '%s' "$DEVDASH_BIN/devdash-monitor" ;;
    shell) printf '%s' "env DEVDASH=1 zsh" ;;
    system) printf '%s' "env XDG_CONFIG_HOME=$DEVDASH_CONFIG/xdg btop" ;;
    notifier) printf '%s' "$DEVDASH_BIN/devdash-notify" ;;
    esac
}

# the pane options of a pane: "<slot>␟<label>␟<tab before>␟<tab after>␟<keys>" (␟: the unit separator, as a field
# may be empty)
devdash_pane_spec() {
    local after_monitor=""
    devdash_conf_on layout.system && after_monitor=system
    case $1 in
    tree) printf 'left\x1ffiles\x1f\x1fshell\x1f%s' "$(devdash_tmux_hint "j k" move "h l" fold ⏎ view e "edit in the viewer" \
        o vscode y "copy path" / search "?" help)" ;;
    viewer) printf 'left\x1fviewer\x1f\x1f\x1f%s' "$(devdash_tmux_hint "↑ ↓" scroll "← →" "sideways (← at the left edge: the tree)" \
        / search "g G" "start / end")" ;;
    shell) printf 'left\x1fshell\x1ffiles\x1f\x1f%s' "$(devdash_tmux_hint - "your shell" - "the files tree follows its directory")" ;;
    monitor) printf 'right\x1fmonitor\x1f\x1f%s\x1f%s' "$after_monitor" "$(devdash_tmux_hint ⇥ tabs "[ ]" subtabs "j k" move \
        "J K" details ⏎ action / filter r refresh "?" help)" ;;
    system) printf 'right\x1fsystem\x1fmonitor\x1f\x1f%s' "$(devdash_tmux_hint - btop p "presets (cpu + proc, cpu + mem + net)" \
        1 "back to the monitor")" ;;
    notifier) printf 'none\x1fnotifier\x1f\x1f\x1f%s' "$(devdash_tmux_hint - "desktop notifications of the containers")" ;;
    esac
}

# set the pane options of a pane (its name, side, tabs and keys)
devdash_pane_options() {
    local pane=$1 name=$2 slot label before after hint
    IFS=$'\x1f' read -r slot label before after hint < <(devdash_pane_spec "$name")
    devdash_tmux set -p -t "$pane" @name "$name" \; set -p -t "$pane" @slot "$slot" \; \
        set -p -t "$pane" @label "$label" \; set -p -t "$pane" @before "$before" \; \
        set -p -t "$pane" @after "$after" \; set -p -t "$pane" @hint "$hint"
}

# create a pane in the stash window (the window too, if it's missing), in a directory; prints its id
devdash_pane_create() {
    local name=$1 dir=$2 pane
    if devdash_tmux list-panes -t devdash:stash &>/dev/null; then
        pane=$(devdash_tmux split-window -d -P -F '#{pane_id}' -t devdash:stash -c "$dir" "$(devdash_pane_command "$name")")
        devdash_tmux select-layout -t devdash:stash tiled
    else
        pane=$(devdash_tmux new-window -d -P -F '#{pane_id}' -n stash -t devdash -c "$dir" "$(devdash_pane_command "$name")")
    fi
    [[ -n $pane ]] || return 1
    devdash_pane_options "$pane" "$name"
    printf '%s\n' "$pane"
}
