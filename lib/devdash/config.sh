# shellcheck shell=bash
# devdash: the configuration (devdash.conf): reading, merging, the palette, and editing the file
#
# The settings come from three ini files, each one winning over the one before: the defaults (defaults.conf), the theme
# preset ([theme] preset, from the presets of devdash or the user's ones) and the user's file (~/.config/devdash/
# devdash.conf). They're compiled into a bash file (in the state directory) that common.sh sources, so a script pays
# for the parsing only when a file changes
#
# Sourced by common.sh when the compiled file is older than the configuration, and by devdash-config

DEVDASH_DEFAULTS="$DEVDASH_LIB/defaults.conf"
DEVDASH_THEMES=("$DEVDASH_LIB/themes" "$DEVDASH_CONFIG/themes")

# tokens of a palette, and the presets fill all of them (the hacker one is the base of any other)
DEVDASH_COLOR_TOKENS=(bg surface selection line faint fg bright muted dim accent accent2 accent_dim info warn error blue
    magenta error2 warn2 blue2 magenta2 info2)

# read an ini file into the array named by $2 ("section.key" = value; a later file wins). Comments: lines that start
# with #, and the end of a line after " # "
devdash_conf_read() {
    local file=$1 line section="" key value
    local -n _conf=$2
    [[ -r $file ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
        if [[ $line =~ ^[[:space:]]*\[([^]]+)\][[:space:]]*$ ]]; then
            section=${BASH_REMATCH[1]}
            continue
        fi
        [[ $line =~ ^[[:space:]]*([A-Za-z0-9_.-]+)[[:space:]]*=[[:space:]]?(.*)$ ]] || continue
        key=${BASH_REMATCH[1]} value=${BASH_REMATCH[2]}
        value=${value%%[[:space:]]#[[:space:]]*}
        value=${value#"${value%%[![:space:]]*}"}
        value=${value%"${value##*[![:space:]]}"}
        _conf[$section.$key]=$value
    done <"$file"
}

# file of a theme preset (empty if there is none with that name)
devdash_theme_file() {
    local dir
    for dir in "${DEVDASH_THEMES[@]}"; do
        [[ -r $dir/$1.conf ]] && { printf '%s\n' "$dir/$1.conf"; return 0; }
    done
    return 1
}

# names of the theme presets
devdash_theme_names() {
    local dir file
    for dir in "${DEVDASH_THEMES[@]}"; do
        for file in "$dir"/*.conf; do
            [[ -r $file ]] && file=${file##*/} && printf '%s\n' "${file%.conf}"
        done
    done | awk '!seen[$0]++'
}

devdash_is_color() {
    [[ $1 =~ ^#[0-9a-fA-F]{6}$ ]]
}

# mix two colors: the first one's weight in percent
devdash_mix() {
    local a=${1#\#} b=${2#\#} weight=$3 i out=""
    for i in 0 2 4; do
        printf -v out '%s%02x' "$out" $(((16#${a:i:2} * weight + 16#${b:i:2} * (100 - weight) + 50) / 100))
    done
    printf '#%s\n' "$out"
}

# "r;g;b" of a color, for terminal escapes
devdash_rgb() {
    local hex=${1#\#}
    printf '%d;%d;%d' $((16#${hex:0:2})) $((16#${hex:2:2})) $((16#${hex:4:2}))
}

# all the settings, merged (defaults, theme preset, user's file) into the array named by $1, and the palette (the
# colors of the theme) into the one named by $2. Invalid colors fall back to the preset's, then to the hacker ones
devdash_conf_load() {
    local -n _merged=$1 _colors=$2
    local -A user=() preset=() base=()
    local token file value
    devdash_conf_read "$DEVDASH_DEFAULTS" _merged
    devdash_conf_read "$DEVDASH_CONFIG/devdash.conf" user
    for value in "${!user[@]}"; do _merged[$value]=${user[$value]}; done

    devdash_conf_read "$(devdash_theme_file hacker)" base
    file=$(devdash_theme_file "${_merged[theme.preset]-}") || file=$(devdash_theme_file hacker)
    devdash_conf_read "$file" preset
    for token in "${DEVDASH_COLOR_TOKENS[@]}"; do
        value=${user[theme.$token]-}
        devdash_is_color "$value" || value=${preset[theme.$token]-}
        devdash_is_color "$value" || value=${base[theme.$token]-}
        _colors[$token]=$value
    done
    # bright variants that the preset doesn't give: the color mixed with white (only the hacker ones are exact)
    for token in error warn blue magenta info; do
        [[ -n ${user[theme.${token}2]-}${preset[theme.${token}2]-} ]] ||
            _colors[${token}2]=$(devdash_mix "${_colors[$token]}" "#ffffff" 80)
    done
}

# the compiled configuration: a bash file with DEVDASH_CONF, DEVDASH_COLOR, the terminal colors (c_*) and the look of
# fzf, written atomically
devdash_conf_compile() {
    local target=$1
    local -A conf=() colors=()
    local name token
    devdash_conf_load conf colors

    _fgc() { printf '\e[38;2;%sm' "$(devdash_rgb "${colors[$1]}")"; }
    _bgc() { printf '\e[48;2;%sm' "$(devdash_rgb "${colors[$1]}")"; }
    {
        printf '# compiled by devdash (config.sh) from defaults.conf, the theme preset and devdash.conf: not to edit\n'
        declare -p conf | sed 's/^declare -A conf=/declare -gA DEVDASH_CONF=/'
        declare -p colors | sed 's/^declare -A colors=/declare -gA DEVDASH_COLOR=/'
        for name in "fg:fg" "bright:bright" "dim:dim" "muted:muted" "green:accent" "lime:accent2" "cyan:info" \
            "amber:warn" "red:error" "line:line" "faint:faint" "blue:blue" "magenta:magenta"; do
            printf 'c_%s=%q\n' "${name%%:*}" "$(_fgc "${name#*:}")"
        done
        printf 'c_bar_bg=%q\n' "$(_bgc surface)"
        printf 'c_tab_bg=%q\n' "$(_bgc accent)"
        printf 'c_tab_fg=%q\n' "$(_fgc bg)"
        # colors of the series (e.g. the services in the logs)
        printf 'c_series=%q\n' "$(for token in accent info magenta warn blue error2 accent2 info2; do _fgc "$token"; printf '|'; done)"
        printf 'DEVDASH_FZF_STYLE=(\n'
        printf '    --ansi --layout reverse --style full:rounded --header-border none --highlight-line\n'
        printf "    --info inline-right --prompt '❯ ' --pointer '▌' --ellipsis '…' --scrollbar '▐'\n"
        printf "    --color 'bg:%s,bg+:%s,fg:%s,fg+:%s,hl:%s,hl+:%s,gutter:%s'\n" "${colors[bg]}" "${colors[selection]}" \
            "${colors[fg]}" "${colors[bright]}" "${colors[warn]}" "${colors[warn2]}" "${colors[bg]}"
        printf "    --color 'preview-bg:%s,preview-fg:%s,preview-border:%s,preview-label:%s'\n" "${colors[bg]}" \
            "${colors[fg]}" "${colors[line]}" "${colors[dim]}"
        printf "    --color 'border:%s,list-border:%s,list-label:%s,input-border:%s,input-label:%s'\n" "${colors[line]}" \
            "${colors[line]}" "${colors[accent2]}" "${colors[line]}" "${colors[dim]}"
        printf "    --color 'header:%s,prompt:%s,pointer:%s,marker:%s,info:%s,spinner:%s'\n" "${colors[dim]}" \
            "${colors[accent]}" "${colors[accent]}" "${colors[info]}" "${colors[dim]}" "${colors[accent]}"
        printf "    --color 'query:%s,scrollbar:%s,separator:%s'\n" "${colors[bright]}" "${colors[accent_dim]}" "${colors[line]}"
        printf "    --bind 'shift-up:preview-up+preview-up+preview-up,shift-down:preview-down+preview-down+preview-down'\n"
        printf ')\n'
    } >"$target.$BASHPID.tmp" && mv -f "$target.$BASHPID.tmp" "$target"
    unset -f _fgc _bgc
}

# set a setting in an ini file (the user's one), keeping its comments and order: the line of the key is replaced, or
# the key is added at the end of its section (created at the end of the file if it's missing)
devdash_conf_set() {
    local file=$1 section=$2 key=$3 value=$4 tmp="$1.$BASHPID.tmp"
    [[ -f $file ]] || : >"$file"
    awk -v section="$section" -v key="$key" -v value="$value" '
        function flush_section() {
            for (i = 1; i <= count; i++) {
                print buffer[i]
                if (i == last_key && !done) { print key " = " value; done = 1 }
            }
            if (!done && in_target) { print key " = " value; done = 1 }
            count = 0; last_key = 0
        }
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            if (in_target) flush_section()
            name = $0; gsub(/^[[:space:]]*\[|\][[:space:]]*$/, "", name)
            in_target = (name == section)
            if (in_target) { seen = 1; buffer[++count] = $0; last_key = count; has_key = 0; next }
            print; next
        }
        in_target {
            line = $0
            if (!done && match(line, "^[[:space:]]*" key "[[:space:]]*=")) { buffer[++count] = key " = " value; done = 1; next }
            buffer[++count] = line
            # after the last key; in a section without keys, after its comments
            if (line ~ /^[[:space:]]*[A-Za-z0-9_.-]+[[:space:]]*=/) { last_key = count; has_key = 1 }
            else if (!has_key && line ~ /^[[:space:]]*#/ && last_key == count - 1) last_key = count
            next
        }
        { print }
        END {
            if (in_target) flush_section()
            if (!seen) printf "\n[%s]\n%s = %s\n", section, key, value
        }' "$file" >"$tmp" && mv -f "$tmp" "$file"
}

# remove a setting from an ini file (it takes its default again)
devdash_conf_unset() {
    local file=$1 section=$2 key=$3 tmp="$1.$BASHPID.tmp"
    [[ -f $file ]] || return 0
    awk -v section="$section" -v key="$key" '
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            name = $0; gsub(/^[[:space:]]*\[|\][[:space:]]*$/, "", name); in_target = (name == section)
        }
        in_target && match($0, "^[[:space:]]*" key "[[:space:]]*=") { next }
        { print }' "$file" >"$tmp" && mv -f "$tmp" "$file"
}
