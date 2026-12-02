# shellcheck shell=bash
# devdash: shared paths, state, palette and helpers of the dashboard scripts
#
# Every script sources it from its own directory (`source "${BASH_SOURCE[0]%/*}/../lib/devdash/common.sh"`), so the
# dashboard runs from wherever it's installed. Sourcing it starts no process: the helpers use bash builtins where they
# can, because the panes call the scripts many times (every key, every refresh)

# installation: <prefix>/bin (the scripts) and <prefix>/lib/devdash (this file), as absolute paths (tmux and fzf run
# the scripts by them)
DEVDASH_LIB=${BASH_SOURCE[0]%/*}
[[ $DEVDASH_LIB == "${BASH_SOURCE[0]}" ]] && DEVDASH_LIB=.
[[ $DEVDASH_LIB == /* ]] || DEVDASH_LIB=$PWD/$DEVDASH_LIB

# <prefix>/bin/../lib/devdash (sourced by a script) as <prefix>/lib/devdash
DEVDASH_LIB=${DEVDASH_LIB//\/.\//\/}
DEVDASH_LIB=${DEVDASH_LIB/%\/bin\/..\/lib\/devdash/\/lib\/devdash}
DEVDASH_BIN=${DEVDASH_LIB%/lib/devdash}/bin
DEVDASH_CONFIG=${DEVDASH_CONFIG:-$HOME/.config/devdash}

# state of the panes, only readable by the user: what lives while the dashboard runs (ports, keys, caches) in the
# runtime directory, and what's kept to open it again as it was left (tabs, tree, selection, directory) in the state one
DEVDASH_STATE="${XDG_RUNTIME_DIR:-$HOME/.cache}/devdash"
DEVDASH_SAVED="${XDG_STATE_HOME:-$HOME/.local/state}/devdash"
DEVDASH_PORT="$DEVDASH_STATE/port"               # http port of the files pane (fzf --listen)
DEVDASH_KEY="$DEVDASH_STATE/key"                 # api key of that port
DEVDASH_CWD="$DEVDASH_SAVED/cwd"                 # directory of the shell pane
DEVDASH_SELECTED="$DEVDASH_SAVED/selected"       # file selected in the files tree (shown by the viewer)
DEVDASH_EXPANDED="$DEVDASH_SAVED/expanded"       # directories unfolded in the files tree (relative paths)
DEVDASH_MONITOR_TAB="$DEVDASH_SAVED/monitor-tab" # tab shown by the monitor
DEVDASH_LAYOUT="$DEVDASH_SAVED/layout"           # what each side shows and the focused pane
DEVDASH_DOCKER_WATCH="$DEVDASH_STATE/docker-watch.pid" # devdash-notify, while it watches the docker events

# bat uses the 16 terminal colors, so the code follows the palette of the tilix profile (the theme)
DEVDASH_BAT_THEME="ansi"

[[ -d $DEVDASH_STATE ]] || { mkdir -p "$DEVDASH_STATE" && chmod 700 "$DEVDASH_STATE"; }
[[ -d $DEVDASH_SAVED ]] || { mkdir -p "$DEVDASH_SAVED" && chmod 700 "$DEVDASH_SAVED"; }

# the configuration (devdash.conf) and its theme, compiled (see config.sh): DEVDASH_CONF ("section.key"), DEVDASH_COLOR
# (the palette), the terminal colors c_* and DEVDASH_FZF_STYLE. Compiled again only when a file changes
DEVDASH_COMPILED="$DEVDASH_STATE/config.sh"
if [[ ! -f $DEVDASH_COMPILED || $DEVDASH_CONFIG/devdash.conf -nt $DEVDASH_COMPILED ||
    $DEVDASH_LIB/defaults.conf -nt $DEVDASH_COMPILED || $DEVDASH_LIB/config.sh -nt $DEVDASH_COMPILED ||
    $DEVDASH_CONFIG/themes -nt $DEVDASH_COMPILED ]]; then
    # shellcheck source=/dev/null
    source "$DEVDASH_LIB/config.sh"
    devdash_conf_compile "$DEVDASH_COMPILED"
fi
# shellcheck source=/dev/null
source "$DEVDASH_COMPILED"
c_reset=$'\e[0m'
c_bold=$'\e[1m'

# a setting as a list (its words)
devdash_conf_words() {
    local -n _words=$1
    read -r -a _words <<<"${DEVDASH_CONF[$2]-}"
}

# whether a yes / no setting is on
devdash_conf_on() {
    [[ ${DEVDASH_CONF[$1]-} == @(yes|on|true|1) ]]
}

# read the first line of a file into a variable (empty if the file is missing)
devdash_read() {
    printf -v "$1" '%s' ''
    { IFS= read -r "$1" <"$2"; } 2>/dev/null
    return 0
}

# write stdin to a file atomically (renamed into place), so a reader never sees it half written
devdash_write() {
    local target=$1 content
    IFS= read -r -d '' content
    printf '%s' "$content" >"$target.$BASHPID.tmp" && mv -f "$target.$BASHPID.tmp" "$target"
}

# sleep without starting a process: a read with a timeout on a fifo nobody writes to (its fd is opened once, and kept
# by the subshells)
devdash_sleep() {
    if [[ -z ${_devdash_sleep_fd-} ]]; then
        local fifo="$DEVDASH_STATE/.sleep.$BASHPID"
        if mkfifo "$fifo" 2>/dev/null; then
            exec {_devdash_sleep_fd}<>"$fifo"
            rm -f "$fifo"
        else
            sleep "$1"
            return 0
        fi
    fi
    read -r -t "$1" -u "$_devdash_sleep_fd" _ 2>/dev/null
    return 0
}

# output of a command, saved for TTL seconds so the panes and the top bar share it (set in DEVDASH_OUT). A failed
# command isn't saved (its status is returned)
devdash_cache() {
    local name=$1 ttl=$2 file now stamp status
    shift 2
    file="$DEVDASH_STATE/cache.$name"
    printf -v now '%(%s)T' -1
    DEVDASH_OUT=
    if [[ -r $file ]]; then
        { IFS= read -r stamp; IFS= read -r -d '' DEVDASH_OUT; } <"$file"
        if [[ $stamp =~ ^[0-9]+$ ]] && ((now - stamp < ttl)); then
            DEVDASH_OUT=${DEVDASH_OUT%$'\n'}
            return 0
        fi
    fi
    DEVDASH_OUT=$("$@")
    status=$?
    ((status == 0)) || return "$status"
    printf '%s\n%s\n' "$now" "$DEVDASH_OUT" | devdash_write "$file"
    return 0
}

# forget a saved output (when what it shows has changed)
devdash_cache_clear() {
    rm -f "$DEVDASH_STATE/cache.$1"
}

# all the containers, as "<id>\t<name>\t<state>\t<status>\t<compose project>\t<compose service>\t<ports>" (in
# DEVDASH_OUT): one `docker ps` shared by the monitor, the ports and the top bar. While devdash-notify watches the
# docker events (it clears the snapshot on every change of a container: devdash_docker_changed) the snapshot is kept
# 30 seconds (the "up 3 hours" texts age a little); without it, 3 seconds
devdash_docker_ps() {
    local ttl=3 pid=""
    command -v docker >/dev/null || return 1
    devdash_read pid "$DEVDASH_DOCKER_WATCH"
    [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null && ttl=30
    devdash_cache docker-ps "$ttl" timeout 3 docker ps --all --format \
        '{{.ID}}\t{{.Names}}\t{{.State}}\t{{.Status}}\t{{.Label "com.docker.compose.project"}}\t{{.Label "com.docker.compose.service"}}\t{{.Ports}}'
}

# a container changed (devdash-notify, on a docker event): the next devdash_docker_ps runs `docker ps` again (a stamp
# of 0 makes the snapshot old; written with a builtin)
devdash_docker_changed() {
    printf '0\n' >"$DEVDASH_STATE/cache.docker-ps"
}

# running (and healthy) / all containers, as "<running> <total>" (in DEVDASH_OUT)
devdash_docker_counts() {
    local _id _name state status running=0 total=0
    devdash_docker_ps || return 1
    if [[ -n $DEVDASH_OUT ]]; then
        while IFS=$'\t' read -r _id _name state status _; do
            ((total += 1))
            [[ $state == running && $status != *unhealthy* && $status != *starting* ]] && ((running += 1))
        done <<<"$DEVDASH_OUT"
    fi
    DEVDASH_OUT="$running $total"
}

# directory of the shell pane (home if it's missing)
devdash_cwd() {
    local dir
    devdash_read dir "$DEVDASH_CWD"
    [[ -d $dir ]] || dir=$HOME
    printf '%s\n' "$dir"
}

# path with the home shown as ~
devdash_pretty_path() {
    local path=$1
    [[ $path == "$HOME"* ]] && path="~${path#"$HOME"}"
    printf '%s\n' "$path"
}

# git branch of a directory (empty outside of git)
devdash_git_branch() {
    git -C "$1" branch --show-current 2>/dev/null || true
}

# git status of a file as a word: modified, staged, untracked, added, deleted, renamed, conflict or clean (empty
# outside of git)
devdash_git_file_status() {
    local path=$1 code
    git -C "${path%/*}" rev-parse --is-inside-work-tree &>/dev/null || return 0
    code=$(git -C "${path%/*}" status --porcelain=v1 --untracked-files=all -- "$path" 2>/dev/null)
    case ${code:0:2} in
    "") echo clean ;;
    "??") echo untracked ;;
    UU | AA | DD | U? | ?U) echo conflict ;;
    A?) echo added ;;
    R?) echo renamed ;;
    ?D | D?) echo deleted ;;
    ?M) echo modified ;;
    M?) echo staged ;;
    *) echo changed ;;
    esac
}

# a separator line as wide as the preview (or WIDTH columns)
devdash_rule() {
    local line
    printf -v line '%*s' "${1:-${FZF_PREVIEW_COLUMNS:-80}}" ''
    printf '%s%s%s\n' "$c_line" "${line// /─}" "$c_reset"
}

# key hints for the terminal: the keys bright, what they do muted ("KEY TEXT" pairs; a "| TITLE" pair starts a group)
devdash_hints() {
    local line="" separator=""
    while (($# >= 2)); do
        if [[ $1 == "|" ]]; then
            line+="  ${c_line}│${c_reset} ${c_dim}$2${c_reset}"
        else
            line+="${separator}${c_lime}$1${c_reset} ${c_muted}$2${c_reset}"
        fi
        separator="  "
        shift 2
    done
    printf '%s' "$line"
}

# the listening tcp ports (numbers, ascending, space separated) in DEVDASH_OUT, read from /proc with builtins: no process
devdash_listening_set() {
    local file line
    local -a ports=() lines fields
    for file in /proc/net/tcp /proc/net/tcp6; do
        # read at once (a `read` loop reads /proc files a byte at a time), then split each line in memory
        mapfile -t lines <"$file" 2>/dev/null || continue
        # "sl local_address rem_address st ...": a listening socket has the state 0A, its port is the hex after ":"
        for line in "${lines[@]:1}"; do
            # shellcheck disable=SC2206 # hex numbers, colons and spaces: nothing to glob
            fields=($line)
            [[ ${fields[3]} == 0A ]] && ports[16#${fields[1]##*:}]=1
        done
    done
    DEVDASH_OUT="${!ports[*]}"
}

# listening tcp ports and their owner, as "<port>\t<kind>\t<label>\t<pid>\t<container>":
#   process  one of this user's processes (label: its name, pid)
#   docker   published by a container (label: "compose service (project)", or the container name; container: its name)
#   system   any other (its process can't be seen without root)
# `ss -p` is the slow step (it reads every process), so its output is kept while the set of listening ports doesn't
# change, for SS_SECONDS at most
devdash_listening_ports() {
    local published="" signature cache="$DEVDASH_STATE/cache.ss-listen" stamp="" kept="" sockets="" now
    local SS_SECONDS=30
    devdash_docker_ps && published=$(awk -F '\t' '$3 == "running" {
            label = ($6 == "") ? $2 : ($6 == $5 ? $6 : $6 " (" $5 ")")
            n = split($7, bindings, ", ")
            for (i = 1; i <= n; i++)
                if (match(bindings[i], /:[0-9]+->/)) print substr(bindings[i], RSTART + 1, RLENGTH - 3) "\t" label "\t" $2
        }' <<<"$DEVDASH_OUT")

    devdash_listening_set
    signature=$DEVDASH_OUT
    printf -v now '%(%s)T' -1
    if [[ -r $cache ]]; then
        { IFS=$'\t' read -r stamp kept; IFS= read -r -d '' sockets; } <"$cache"
    fi
    if [[ $kept != "$signature" || ! $stamp =~ ^[0-9]+$ ]] || ((now - stamp >= SS_SECONDS)); then
        sockets=$(ss -ltnpH 2>/dev/null | awk -v OFS='\t' '{ $1 = $1; print }')
        printf '%s\t%s\n%s\n' "$now" "$signature" "$sockets" | devdash_write "$cache"
    fi

    awk -F '\t' '
        FNR == NR { if (NF) { label[$1] = $2; container[$1] = $3 }; next }
        NF {
            n = split($4, address, ":"); port = address[n]
            if (port in seen) next
            seen[port] = 1
            if (match($0, /users:\(\("[^"]+",pid=[0-9]+/)) {
                split(substr($0, RSTART + 9, RLENGTH - 9), owner, "\",pid=")
                print port "\tprocess\t" owner[1] "\t" owner[2] "\t"
            } else if (port in label) {
                print port "\tdocker\t" label[port] "\t\t" container[port]
            } else {
                print port "\tsystem\tsystem\t\t"
            }
        }' <(printf '%s\n' "$published") <(printf '%s\n' "${sockets%$'\n'}") |
        sort -t $'\t' -k1,1n
}
