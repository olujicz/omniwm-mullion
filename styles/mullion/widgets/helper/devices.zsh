# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# mullion-helper's lookup, which the Hyper watcher (hyper.zsh) uses too,
# and the batteries of Apple and Logitech devices.
#
# mullion.idevices, read every DEVICE_POLL seconds, sent when it changed or
# every DEVICE_KEEP seconds: the battery of every iPhone and iPad reachable
# over USB or Wi-Fi, and of the Apple Watches paired with each iPhone (kind
# "watch"), read by mullion-helper idevices with libimobiledevice (brew
# install olujicz/tap/mullion-helper, which brings libimobiledevice):
#   {"error": null | "not-installed" | "unsigned" | "outdated" | "broken"
#      | "no-library",
#    "untrusted": true (when so), "devices": [{id, name, kind, level, charging}]}
#   unsigned: mullion-helper is not signed by Mullion (mh_signed); outdated:
#   it doesn't answer or lacks the reading; broken: it can't start
#   mullion-helper-idevices (exit 72); no-library: it can't load
#   libimobiledevice (exit 69). untrusted: a device on USB doesn't trust
#   this Mac yet.
#   A device must have trusted this Mac once over USB; for Wi-Fi, also turn
#   on "Show this iPhone when on Wi-Fi" in Finder.
#   Devices over Wi-Fi are read every WIFI_POLL seconds, as each read wakes
#   the device's radio.
#
# mullion.logitech, read and sent as mullion.idevices: the batteries of the
# Logitech devices OpenLogi (brew install --cask openlogi) sees, through its
# JSON API (openlogi api devices); the OpenLogi app must be running:
#   {"error": null | "not-installed" | "not-running", "devices": [{name, kind, level, charging}]}
#
# Both device readings run in the background (start_job), so a device that
# drops off Wi-Fi delays neither the menu bar, meeting alerts nor actions.
#
# One of the parts provider.zsh loads (SOURCE_SHA256 there): run just pin
# after editing it.

WIFI_POLL=180
DEVICE_POLL=60 # also how often a missing tool is looked for again
DEVICE_KEEP=180 # an unchanged reading is sent again (power.luau STALE: 300)
ID_OUTPUT=$JOBS/idevices.out
LG_OUTPUT=$JOBS/logitech.out

# ---- mullion-helper (optional binary) ----

# mullion-helper (brew install olujicz/tap/mullion-helper) reads the Hyper
# key and Apple devices' batteries. It is optional: without it those
# readings stay off and nothing else changes. It is looked for every
# DEVICE_POLL seconds, so installing, upgrading or removing it takes effect
# without restarting OmniWM. Each binary is asked once (by its resolved
# path, which a brew upgrade changes) for its capabilities:
#   {"protocol": 1, "version": "…", "features": ["watch-hyper", "idevices", …]}
# and only the features it lists are used, and only when it speaks
# MH_PROTOCOL. OmniWM's approval does not cover it: like pods-control, it
# runs because the user installed it.
MH_PROTOCOL=1
# capabilities only prints a line; the handshake runs in the provider's own
# loop, so a binary that does not answer must not hold it long.
MH_TIMEOUT=2
# Only a mullion-helper signed with Mullion's Developer ID (the team and
# identifier helper-release.yml signs with) is used: it runs with OmniWM's
# permissions, so a binary put in its place (a local build, or one from a
# program that can write to Homebrew's folders) is refused, and said once.
MH_REQUIREMENT='anchor apple generic and certificate leaf[subject.OU] = "MN5C3DH647" and identifier "rs.in.olujic.mullion-helper"'
mh_signed() {
    TOOL_TIMEOUT=$MH_TIMEOUT timed $JOBS/mh.out /usr/bin/codesign --verify --strict \
        "-R=$MH_REQUIREMENT" $1
}
MH=
mh_key=
mh_unsigned=
typeset -A mh_features
mh_find() {
    local found key answer
    found=$(find_tool mullion-helper) || found=
    if [[ -z $found ]]; then
        MH=
        mh_key=
        mh_unsigned=
        mh_features=()
        mh_unreport
        return 1
    fi
    # The file itself, not Homebrew's link, is checked and run; and it is
    # checked again once it changes in place (inode, times or size), not
    # only when the link points elsewhere. ctime too: any write or touch
    # changes it, and only the system can set it back.
    MH=${found:A}
    local -A st
    zstat -H st -- $MH 2>/dev/null
    key="$MH ${st[inode]:-} ${st[mtime]:-} ${st[ctime]:-} ${st[size]:-}"
    if [[ $key == $mh_key ]]; then
        (( ${#mh_features} ))
        return
    fi
    mh_key=
    mh_unsigned=
    mh_features=()
    mh_signed $MH
    local signed=$?
    # Stopped by MH_TIMEOUT (a slow codesign at login, say): not a refusal,
    # so it is checked again at the next lookup.
    (( signed >= 128 )) && return 1
    if (( signed )); then
        report "mullion-helper at $MH is not signed by Mullion: run brew reinstall olujicz/tap/mullion-helper"
        mh_reported=1
        mh_unsigned=1
        mh_key=$key
        return 1
    fi
    TOOL_TIMEOUT=$MH_TIMEOUT timed $JOBS/mh.out "$MH" capabilities || return 1
    answer=$($JQ -r --argjson want $MH_PROTOCOL 'select(type == "object"
        and (.protocol | type) == "number" and (.features | type) == "array")
        | if .protocol == $want then "ok \(.features | map(strings) | join(" "))"
          else "old \(.protocol) \(.version // "?")" end' $JOBS/mh.out 2>/dev/null | head -n 1)
    case $answer in
        ok*)
            local name
            for name in ${=answer#ok}; do
                mh_features[$name]=1
            done
            mh_key=$key
            mh_unreport
            ;;
        old*)
            # Kept, so it is said once per binary.
            local -a words=(${=answer})
            report "mullion-helper $words[3] speaks protocol $words[2]; this Mullion needs $MH_PROTOCOL: upgrade both"
            mh_reported=1
            mh_key=$key
            return 1
            ;;
        *) return 1 ;;
    esac
}

# The periodic lookup: when it finds another binary (installed, upgraded or
# removed), the Hyper watcher follows at once rather than at the next
# HYPER_CHECK.
mh_refresh() {
    local before=$mh_key
    mh_find
    [[ $mh_key == $before ]] || hyper_start
}

# ---- iPhone, iPad and Apple Watch (mullion-helper idevices) ----

IDEVICES_TIMEOUT=10 # the helper's own deadline (8 s) ends it first

# The id of a device's JSON line ($1) in REPLY, read without starting jq.
line_id() {
    REPLY=${${1#*\"id\":\"}%%\"*}
}

# The devices and watches on one route ($1: usb or network), as JSON lines;
# ids in the seen array are skipped. When the helper cannot load
# libimobiledevice, $JOBS/idevices.nolib is created, and when it cannot
# start mullion-helper-idevices, $JOBS/idevices.broken; when it names a device
# that doesn't trust this Mac ({"untrusted": id}), $JOBS/idevices.untrusted.
devices_on() {
    local line id REPLY
    TOOL_TIMEOUT=$IDEVICES_TIMEOUT timed $ID_OUTPUT "$MH" idevices --route $1
    case $? in
        69) : >|$JOBS/idevices.nolib ;;
        72) : >|$JOBS/idevices.broken ;;
    esac
    for line in ${(f)"$(<$ID_OUTPUT)"}; do
        [[ $line == '{"untrusted":"'* ]] && : >|$JOBS/idevices.untrusted
        [[ $line == '{"id":"'* ]] || continue
        line_id $line
        id=$REPLY
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        seen[$id]=1
        print -r -- $line
    done
}

# The idevices reading (runs in the background, see start_job). Devices on
# Wi-Fi are read every WIFI_POLL seconds; in between, their last lines (in
# $JOBS/wifi.lines) stand in, unless one of them is now on USB. The ids
# read over USB are kept in $JOBS/usb.ids for the next reading.
idevices_read() {
    if [[ -z $MH ]]; then
        print -r -- '{"error":"not-installed","devices":[]}'
        return
    elif [[ -n $mh_unsigned ]]; then
        print -r -- '{"error":"unsigned","devices":[]}'
        return
    elif [[ -z ${mh_features[idevices]:-} ]]; then
        print -r -- '{"error":"outdated","devices":[]}'
        return
    fi
    local -A seen
    local -a found wifi mtime usb
    local line id REPLY
    rm -f $JOBS/idevices.nolib $JOBS/idevices.broken $JOBS/idevices.untrusted
    # USB first: it answers faster and also works without Wi-Fi sync.
    found=(${(f)"$(devices_on usb)"})
    if [[ -e $JOBS/idevices.broken ]]; then
        print -r -- '{"error":"broken","devices":[]}'
        return
    elif [[ -e $JOBS/idevices.nolib ]]; then
        print -r -- '{"error":"no-library","devices":[]}'
        return
    fi
    for line in $found; do
        line_id $line
        id=$REPLY
        seen[$id]=1
        [[ $line == *'"kind":"watch"'* ]] || usb+=$id
    done
    # A device just unplugged from USB is in neither list: the Wi-Fi lines
    # were read while it was on USB, so they skip it. Read Wi-Fi again now
    # rather than leave it out until they are WIFI_POLL seconds old.
    if [[ -r $JOBS/usb.ids ]]; then
        for id in ${(f)"$(<$JOBS/usb.ids)"}; do
            [[ -n $id && -z ${seen[$id]:-} ]] && { rm -f $JOBS/wifi.lines; break }
        done
    fi
    print -rl -- $usb >|$JOBS/usb.ids
    zstat -A mtime +mtime -- $JOBS/wifi.lines 2>/dev/null
    if (( ${mtime[1]:-0} && EPOCHSECONDS - mtime[1] < WIFI_POLL )); then
        for line in ${(f)"$(<$JOBS/wifi.lines)"}; do
            line_id $line
            id=$REPLY
            [[ -n $line && -z ${seen[$id]:-} ]] && wifi+=$line
        done
    else
        wifi=(${(f)"$(devices_on network)"})
        print -rl -- $wifi >|$JOBS/wifi.lines
    fi
    found+=($wifi)
    # Line by line, so one line that is not JSON drops only itself.
    local extra='{}'
    [[ -e $JOBS/idevices.untrusted ]] && extra='{"untrusted":true}'
    print -rl -- $found | $JQ -Rcn --argjson extra $extra \
        '[inputs | fromjson? | objects] | {error: null, devices: .} + $extra'
}

# ---- Logitech (OpenLogi) ----

# The logitech reading (runs in the background, see start_job). OpenLogi is
# optional and looked up on every read, so installing it later works
# without restarting OmniWM.
logitech_read() {
    local openlogi
    openlogi=$(find_tool openlogi /Applications/OpenLogi.app/Contents/MacOS/openlogi) || openlogi=
    if [[ -z $openlogi ]]; then
        print -r -- '{"error":"not-installed","devices":[]}'
        return
    fi
    timed $LG_OUTPUT "$openlogi" api devices
    # Online devices with a battery. Without a percentage, the coarse level
    # stands in for one.
    local reading
    reading=$($JQ -c 'if .ok == true then {error: null, devices: [.data.devices[]?
            | select(.online == true and .battery != null)
            | {name: (.name // "Logitech"), kind: (.kind // "other"),
               level: (.battery.percentage // ({full: 100, good: 60, low: 15, critical: 5}[.battery.level // ""])),
               charging: (.battery.status == "charging")}
            | select(.level != null)]}
        else {error: "not-running", devices: []} end' <$LG_OUTPUT 2>/dev/null)
    [[ -n $reading ]] || reading='{"error":"not-running","devices":[]}'
    print -r -- $reading
}
