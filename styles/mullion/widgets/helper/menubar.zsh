# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The helper's menu bar reading, and Dim Inactive Windows' state.
#
# mullion.menubar, within MENU_POLL seconds of a change, else every MENU_KEEP
# seconds:
#   {"autohide": bool, "items": {"wifi": bool, "bluetooth": bool, "omniwm": bool},
#    "modes": {<tile>: "show" | "hide"}, "at": seconds}
#   autohide: macOS hides the menu bar on the desktop (_HIHideMenuBar, set
#   by Automatically hide and show the menu bar: Always). items: whether Wi-Fi and Bluetooth show in the menu
#   bar (Control Center settings) and whether OmniWM's item shows
#   (statusBar in ~/.config/omniwm/settings.luau: enabled, and an icon,
#   workspace name, pills or layout to draw; status-icon.awk). modes: the
#   component's options, from OMNIWM_PROVIDER_OPTIONS (OmniWM restarts the
#   provider when they change); widgets cannot read a component's options
#   either. at: when it was read (Unix seconds); widgets treat a reading over
#   150 s old as gone. When the provider stops it publishes {"off": true},
#   so every tile shows again. It is checked every few seconds, but starts
#   its two processes (defaults) only when a preferences file it reads from
#   changed, or every MENU_REREAD seconds in case macOS has not written it
#   yet, and reads settings.luau only when it changed.
#
# mullion.dimming, within MENU_POLL seconds of a change: {"enabled": bool},
#   whether OmniWM's Dim Inactive Windows is on, for the Control Center
#   tile. Shell widgets cannot read it, so it is read with omniwmctl query
#   inactive-dimming, only when settings.luau changed: OmniWM saves the
#   setting there whichever way it is turned on or off. A query that failed
#   is tried again after DIMMING_RETRY seconds, or at once when
#   settings.luau changes again.
#
# One of the parts provider.zsh loads (SOURCE_SHA256 there): run just pin
# after editing it.

MENU_FILES=($HOME/Library/Preferences/com.apple.controlcenter.plist
    $HOME/Library/Preferences/.GlobalPreferences.plist)
MENU_REREAD=300 # read again without a file change, in case macOS had not written it
MENU_KEEP=120 # an unchanged reading is sent again (menubar.luau STALE: 150)
menubar_reading=
menubar_files=
menubar_read_at=-999

# ---- Menu bar ----

# Whether the Control Center defaults ($1, as `defaults read` prints them)
# show an item ($2), in REPLY; missing counts as the given default ($3).
cc_flag() {
    local line=${(M)${(f)1}:#*\"NSStatusItem VisibleCC $2\" = *}
    if [[ -z $line ]]; then
        REPLY=$3
    elif [[ $line == *'= 1;'* || $line == *'= true;'* ]]; then
        REPLY=true
    else
        REPLY=false
    fi
}

# Whether OmniWM's menu bar item shows (status-icon.awk), true unless the
# statusBar table turns it off. Reads the table by brace depth, so a
# one-line table and nested tables both count; comments are ignored. Sets icon_value; cached until settings.luau
# changes (see file_key). Runs in the provider itself (not in $( )), so the
# cache lasts.
icon_key=
icon_value=true
omniwm_icon() {
    local REPLY
    file_key $SETTINGS
    if [[ -z $REPLY ]]; then
        icon_key=
        icon_value=true
        return
    fi
    if [[ $REPLY != $icon_key ]]; then
        icon_value=
        source_ok status-icon.awk && icon_value=$(awk -f "$(source_path status-icon.awk)" $SETTINGS 2>/dev/null)
        [[ $icon_value == (true|false) ]] || icon_value=true
        icon_key=$REPLY
    fi
}

# The modification times of the files the menu bar reading comes from (the
# Control Center and global preferences, settings.luau), 0 for a missing
# one, in REPLY, without starting a process.
menubar_stamp() {
    local file
    REPLY=
    local -a mtime
    for file in $MENU_FILES $SETTINGS; do
        mtime=()
        zstat -A mtime +mtime -- $file 2>/dev/null
        REPLY+="${mtime[1]:-0} "
    done
}

# The menu bar reading, read when a file it comes from changed or
# MENU_REREAD seconds passed (macOS may hold a preference change in memory
# a while before it writes the file), and sent when it changed or every
# MENU_KEEP seconds (publish_kept).
menubar_refresh() {
    local REPLY
    menubar_stamp
    if [[ $REPLY != "$menubar_files" ]] || (( SECONDS - menubar_read_at >= MENU_REREAD )); then
        menubar_files=$REPLY
        menubar_read_at=$SECONDS
        # Not read (defaults timed out): the last reading stays, and the
        # next pass reads again.
        menubar_read || menubar_files=
    fi
    [[ -n $menubar_reading ]] || return 0
    publish_kept mullion.menubar "${menubar_reading%\}},\"at\":$EPOCHSECONDS}" $MENU_KEEP "$menubar_reading"
}

# Read the menu bar settings into menubar_reading (without "at"); 1, with
# menubar_reading left as it was, when a defaults was stopped (exit 128 and
# over). Exit 1 is a missing key or domain, which reads as the default.
menubar_read() {
    local cc autohide wifi bluetooth REPLY
    # Within CTL_TIMEOUT seconds each, like omniwmctl: this runs in the loop,
    # so a stuck defaults would hold up actions and meeting alerts.
    TOOL_TIMEOUT=$CTL_TIMEOUT timed $JOBS/defaults.out defaults read com.apple.controlcenter
    (( $? < 128 )) || return 1
    cc=$(<$JOBS/defaults.out)
    TOOL_TIMEOUT=$CTL_TIMEOUT timed $JOBS/defaults.out defaults read -g _HIHideMenuBar
    (( $? < 128 )) || return 1
    autohide=$(<$JOBS/defaults.out)
    [[ $autohide == (1|true) ]] && autohide=true || autohide=false
    omniwm_icon
    cc_flag "$cc" WiFi true
    wifi=$REPLY
    cc_flag "$cc" Bluetooth false
    bluetooth=$REPLY
    menubar_reading="{\"autohide\":$autohide,\"items\":{\"wifi\":$wifi,\"bluetooth\":$bluetooth,\"omniwm\":$icon_value},\"modes\":$modes}"
}

# ---- Dim Inactive Windows ----

# Publish Dim Inactive Windows' state (see mullion.dimming at the top) when
# settings.luau changed since the last reading that was published. The
# query runs in the loop, within CTL_TIMEOUT seconds, so one that failed
# (OmniWM busy or too old to answer) is tried again only after
# DIMMING_RETRY seconds, unless settings.luau changes again meanwhile.
DIMMING_RETRY=60
dimming_key=-
dimming_failed_key=-
dimming_retry_at=0
dimming_refresh() {
    local REPLY key reading
    file_key $SETTINGS
    key=$REPLY
    [[ $key == "$dimming_key" ]] && return 0
    [[ $key == "$dimming_failed_key" ]] && (( SECONDS < dimming_retry_at )) && return 0
    if TOOL_TIMEOUT=$CTL_TIMEOUT timed $JOBS/dimming.out "$CTL" query inactive-dimming --format json; then
        reading=$($JQ -c '.result.payload | objects | {enabled: (.enabled == true)}' $JOBS/dimming.out 2>/dev/null)
        if [[ $reading == '{'* ]] && publish mullion.dimming "$reading"; then
            dimming_key=$key
            return 0
        fi
    fi
    dimming_failed_key=$key
    dimming_retry_at=$(( SECONDS + DIMMING_RETRY ))
    return 0
}
