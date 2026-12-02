# devdash: keeps the files pane in sync with the directory of the dashboard shell
#
# Only active in the shell pane of the dashboard (DEVDASH=1, set by its session). When the directory changes, it's
# saved and the files pane is asked to reload its list, through the fzf http server (see devdash-files)

[[ -n ${DEVDASH-} ]] || return 0

_devdash_sync() {
    local state=${XDG_RUNTIME_DIR:-$HOME/.cache}/devdash port key
    # the directory is kept (a new dashboard opens there), the port and key of the files pane live while it runs
    print -r -- "$PWD" >| "${XDG_STATE_HOME:-$HOME/.local/state}/devdash/cwd"

    [[ -r $state/port && -r $state/key ]] || return 0
    port=$(<"$state/port")
    key=$(<"$state/key")

    curl --silent --max-time 2 -X POST "http://127.0.0.1:$port" -H "x-api-key: $key" \
        --data "reload(${DEVDASH_BIN:-$HOME/.local/bin}/devdash-files --list)+first+transform-list-label(${DEVDASH_BIN:-$HOME/.local/bin}/devdash-files --label)" &>/dev/null &!
}

autoload -Uz add-zsh-hook
add-zsh-hook chpwd _devdash_sync
_devdash_sync
