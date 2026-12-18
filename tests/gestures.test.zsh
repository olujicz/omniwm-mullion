#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# One plain-click route for everything: every right- or middle-click action
# in the style must also be reachable with plain clicks. Lists each line
# that sets a right-click action or reads the right or middle button, and
# compares the list with KEPT below, whose entries each name their plain
# route, or say they are OmniWM's own (an upstream exception); the routes are
# checked to exist outside comments. A new right-click action, button test,
# Settings command passed for a right-click, or OmniWM context menu fails
# here until it has a plain route and an entry.
# A lint of the Luau source, not a behaviour test. Run by just test, or:
# zsh tests/gestures.test.zsh

setopt no_unset pipe_fail
STYLE=${0:A:h:h}/styles/mullion
source ${0:A:h}/lib.zsh

# Lines that set or read a right- or middle-click action, as
# "file: line" with the indent dropped, comments and the plumbing that only
# passes props.onRightClick or opts.onRightClick on left out.
found=$(cd $STYLE && grep -rn -E 'onRightClick|onMiddleClick|\.button[[:space:]]*[=~]=[[:space:]]*"|"[a-z]+"[[:space:]]*[=~]=[[:space:]]*[a-z.]*button|menuOnRightClick\(|, "[a-z-]+", "[a-z-]+ settings"\)|settings = "[a-z-]+ settings"|menu = true|, "menu",' --include='*.luau' lib widgets \
    | grep -v -E '^[^:]+:[0-9]+:[[:space:]]*--' \
    | grep -v -E 'onRightClick = (props|opts)\.onRightClick|or (props|opts)\.onRightClick|props\.onRightClick ~= nil|props\.onPress, props\.onRightClick|local function menuOnRightClick' \
    | sed -E 's/^([^:]+):[0-9]+:[[:space:]]*/\1: /' | sort)

# Each kept right-click action, then its plain route.
KEPT=(
    # Battery settings, on the Mac's battery only: the Batteries panel's top
    # row (the Mac) opens them.
    'widgets/controls/init.luau: props.onRightClick = settings'
    'widgets/controls/init.luau: settings = "battery settings",'
    'widgets/controls/init.luau: opens({ key = "battery", help = macHelp }, "batteries", "battery settings"))'
    # The Sound menu: the sound panel lists the outputs and ends with
    # "Sound Settings…" (lib/audio.luau).
    'widgets/controls/init.luau: if event.button == "right" and event.phase == "down" then'
    'widgets/controls/init.luau: local volumeProps = menuOnRightClick('
    'widgets/controls/init.luau: props.onRightClick = ui.popout'
    # Mute: the sound panel's mute button.
    'lib/audio.luau: if event.button == "middle" then'
    # Play and pause on a Live orb's middle click: the Now Playing panel the
    # click opens, with Play/Pause and a row for each player behind it.
    'widgets/live/init.luau: return type(event) == "table" and event.button == "middle"'
    # Input settings: the sound panel's "Sound Settings…" (Input is a tab).
    'widgets/mic/component.luau: onRightClick = audio.openInputSettings }), ctx)'
    # The OmniWM menu: the click opens it too.
    'widgets/omniwm/init.luau: onRightClick = "shell menu",'
    # The meeting's event: the card the tile's click opens has Open in
    # Calendar, and the clock's calendar panel opens it.
    'widgets/live/init.luau: local onRightClick = if meeting.eventId then "calendar open " .. meeting.eventId else nil'
    'widgets/live/init.luau: onRightClick = onRightClick,'
    'widgets/live/init.luau: local props = { key = "meeting", onClick = onClick, popout = true, onRightClick = onRightClick,'
    # Keep Awake's right-click is the OmniWM menu, which the OmniWM tile's
    # click opens.
    'widgets/live/init.luau: onRightClick = "shell menu", help = "Keep Awake is on. Click to turn it off" }, ctx), ctx)'
    # Wi-Fi and Bluetooth Settings: their details' footers, also when
    # unavailable.
    'lib/mullion/control-center.luau: onRightClick = "wifi settings",'
    'lib/mullion/control-center.luau: onRightClick = "bluetooth settings",'
    # Displays Settings: the Displays detail's last card.
    'lib/mullion/control-center.luau: onClick = nightCmd, onRightClick = "brightness settings",'
    'lib/mullion/control-center.luau: onClick = nightCmd, onRightClick = "brightness settings",'
    # Upstream exceptions, OmniWM's own: the clock's popover when a click runs
    # a command (Mullion sets none); and OmniWM's context menus on workspace
    # and window tiles (Rename, Close Window).
    'widgets/clock/init.luau: local behaviour = { onClick = click or ui.popout, onRightClick = if click then ui.popout else nil }'
    'lib/mullion/workspace-duo.luau: local PILL_KEYS = { "key", "onClick", "target", "menu", "drop", "border", "borderWidth" }'
    'lib/mullion/workspace-duo.luau: menu = true,'
)
want=$(print -rl -- $KEPT | sort)

if [[ $found != $want ]]; then
    (( failures++ ))
    print -r -- "FAIL right- and middle-click actions, unexpected:"
    comm -23 <(print -r -- $found) <(print -r -- $want)
    print -r -- "missing:"
    comm -13 <(print -r -- $found) <(print -r -- $want)
fi

has() { # name file pattern, matched outside comments
    grep -v -E '^[[:space:]]*--' $STYLE/$2 | grep -E -- $3 >/dev/null && return
    (( failures++ ))
    print -r -- "FAIL plain route for $1: no /$3/ in $2"
}

# mac.settings is "battery settings", from OmniWM's Default lib/battery.luau.
has "Battery settings" lib/mullion/batteries-panel.luau 'onClick = mac\.settings'
has "the outputs" lib/audio.luau 'select = "volume output "'
has "Sound settings" lib/audio.luau 'actions\.row\("gearshape", "Sound Settings…", audio\.openSoundSettings'
has "the event" lib/calendar.luau 'open = "calendar open " \.\. event\.id'
has "the meeting's event" lib/mullion/meetings.luau 'omniwm\.run\("calendar open " \.\. eventId\)'
has "Wi-Fi Settings" lib/mullion/control-center.luau 'command = "wifi settings"'
has "Bluetooth Settings" lib/mullion/control-center.luau 'command = "bluetooth settings"'
has "Wi-Fi Settings, unavailable" lib/mullion/network-panels.luau 'footer\.row\(L, "Wi-Fi Settings…", "wifi settings"'
has "Bluetooth Settings, unavailable" lib/mullion/network-panels.luau 'footer\.row\(L, "Bluetooth Settings…", "bluetooth settings"'
has "Displays Settings" widgets/control-center/init.luau 'actions\.row\("display", "Displays Settings…", "brightness settings"'
has "the OmniWM menu" widgets/omniwm/init.luau 'onClick = "shell menu"'
has "mute" lib/audio.luau 'mute = "volume mute"'
has "Play and Pause" lib/mullion/media-panel.luau 'hold\.toggle\(m, m\.toggle\)'
has "a player behind it" lib/mullion/media-panel.luau 'hold\.playerToggle\('
has "the input source menu" widgets/controls/init.luau 'opens\(\{ key = "layout"'

finish gestures
