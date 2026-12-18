# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Shortcut hints: the Hyper key watcher (mullion-helper watch-hyper, which
# publishes mullion.hyper) and the scratchpad letters
# (mullion.scratchpadHints).
#
# One of the parts provider.zsh loads (SOURCE_SHA256 there): run just pin
# after editing it.

hyper_pid=

# The shortcut hints' settings from settings.luau, read by shortcuts.awk
# (which skips comments as status-icon.awk does): shortcuts_hyper, the
# hyperKeyModifiers, and shortcuts_hints, the scratchpad letters as JSON
# ({"<id>": "<key>"}). Cached until settings.luau changes (see file_key);
# a missing settings.luau, or a shortcuts.awk that failed verify_sources,
# gives neither. Runs in the provider itself (not in $( )), so the cache
# lasts.
shortcuts_key=-
shortcuts_hyper=
shortcuts_hints='{}'
shortcuts_read() {
    local REPLY
    file_key $SETTINGS
    [[ $REPLY == "$shortcuts_key" ]] && return
    shortcuts_key=$REPLY
    shortcuts_hyper=
    shortcuts_hints='{}'
    [[ -n $REPLY ]] && source_ok shortcuts.awk || return 0
    local line parsed
    local -a fields hints
    parsed=$(awk -f "$(source_path shortcuts.awk)" $SETTINGS 2>/dev/null)
    for line in ${(f)parsed}; do
        fields=("${(@ps:\t:)line}")
        case $fields[1] in
            hyper) shortcuts_hyper=${fields[2]:-} ;;
            hint) (( ${#fields} == 3 )) && hints+=($line) ;;
        esac
    done
    (( ${#hints} )) || return 0
    shortcuts_hints=$(print -rl -- $hints | $JQ -Rnc 'reduce (inputs | split("\t")) as $p ({};
        if ($p | length) == 3 then .[$p[1]] = $p[2] else . end)' 2>/dev/null)
    [[ $shortcuts_hints == '{'* ]] || shortcuts_hints='{}'
}

# Start the Hyper modifier watcher (mullion-helper watch-hyper); it
# publishes mullion.hyper directly via omniwmctl on hold/release. Called at
# start and then from refresh at most every HYPER_CHECK seconds, so a
# watcher that died is started again, and one is restarted when
# hyperKeyModifiers changes or mullion-helper is upgraded, and stopped when
# it is removed. The watcher needs omniwmctl's absolute path: without one
# (omniwmctl not found) none starts.
HYPER_CHECK=10
hyper_checked=-999
hyper_key_running=
# Whether the watcher is still running: its job is in this shell's job
# table (jobstates), which zsh leaves once it has reaped the watcher, so a
# pid the system has handed out again never counts. Once it does not run,
# hyper_pid is cleared, so nothing signals that pid later.
hyper_running() {
    [[ -n $hyper_pid ]] || return 1
    if [[ -n ${(M)${(v)jobstates}:#running:*:$hyper_pid=*} ]] && kill -0 $hyper_pid 2>/dev/null; then
        return 0
    fi
    hyper_pid=
    return 1
}
# hyper_announced: mullion.hyper's first value went out; tried again at
# each check until it does.
hyper_announced=
# mullion.hyper with Hyper not held: whether hints are on, from the options.
hyper_off() {
    local on=false
    [[ -n $hyper_enabled ]] && on=true
    publish mullion.hyper "{\"enabled\":$on,\"hyper\":false}"
}
hyper_start() {
    local had=$hyper_pid
    hyper_checked=$SECONDS
    [[ -n $hyper_announced ]] || { hyper_off && hyper_announced=1 }
    [[ -n $hyper_enabled ]] || return 0
    shortcuts_read
    local ctl=
    [[ $CTL == */* && -x $CTL ]] && ctl=${CTL:a}
    local want="$mh_key $ctl $shortcuts_hyper"
    if hyper_running; then
        [[ $want == $hyper_key_running ]] && return 0
        kill $hyper_pid 2>/dev/null
    fi
    hyper_pid=
    if [[ -z $MH || -z ${mh_features[watch-hyper]:-} || -z $ctl ]]; then
        # The watcher that ran may have gone while Hyper was held: without
        # another to say so, the hints would stay. Tried again if it fails.
        [[ -n $had ]] && { hyper_off || hyper_announced= }
        return 1
    fi
    "$MH" watch-hyper "$ctl" "$shortcuts_hyper" </dev/null >/dev/null 2>&1 &
    hyper_pid=$!
    hyper_key_running=$want
}

# Publish the scratchpad shortcut letters (toggleScratchpad.<id>, see
# shortcuts_read) as mullion.scratchpadHints whenever they change; {} once
# settings.luau is gone, so no stale letters stay.
hints_last=
scratchpad_hints_refresh() {
    [[ -n $hyper_enabled ]] || return 0
    shortcuts_read
    [[ $shortcuts_hints == "$hints_last" ]] && return 0
    # Remembered only once sent, so a failed publish is tried again.
    publish mullion.scratchpadHints "$shortcuts_hints" && hints_last=$shortcuts_hints
}
