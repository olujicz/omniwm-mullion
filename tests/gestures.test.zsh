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
    'widgets/mullion-controls/init.luau: props.onRightClick = settings'
    'widgets/mullion-controls/init.luau: settings = "battery settings",'
    # The Sound menu: the sound panel lists the outputs and ends with
    # "Sound Settings…" (lib/audio.luau).
    'widgets/mullion-controls/init.luau: if event.button == "right" and event.phase == "down" then'
    'widgets/mullion-controls/init.luau: local volumeProps = menuOnRightClick('
    'widgets/mullion-controls/init.luau: props.onRightClick = ui.popout'
    # Mute: the sound panel's mute button.
    'lib/audio.luau: if event.button == "middle" then'
    # Play and pause on a Live orb's middle click: the Now Playing panel the
    # click opens, with Play/Pause and a row for each player behind it.
    'widgets/mullion-live/init.luau: return type(event) == "table" and event.button == "middle"'
    # Input settings: the sound panel's "Sound Settings…" (Input is a tab).
    'widgets/mullion-privacy/component.luau: onRightClick = audio.openInputSettings,'
    # The OmniWM menu: the click opens it too.
    'widgets/omniwm/init.luau: onRightClick = "shell menu",'
    # The meeting's event: the card the tile's click opens has Open in
    # Calendar, and the clock's calendar panel opens it.
    'widgets/mullion-live/init.luau: local onRightClick = if meeting.eventId then "calendar open " .. meeting.eventId else nil'
    'widgets/mullion-live/init.luau: { key = "meeting", onClick = onClick, popout = true, onRightClick = onRightClick, help = help }'
    # Keep Awake's right-click is the OmniWM menu, which the OmniWM tile's
    # click opens.
    'widgets/mullion-live/init.luau: onRightClick = "shell menu",'
    # Wi-Fi and Bluetooth Settings: their details' footers, also when
    # unavailable.
    'lib/mullion/control-center.luau: onRightClick = "wifi settings",'
    'lib/mullion/control-center.luau: onRightClick = "bluetooth settings",'
    # Displays Settings: the Displays detail's last card.
    'lib/mullion/control-center.luau: onRightClick = "brightness settings",'
    # When to center the focused column: OmniWM's Settings (Niri, Center
    # Focused Column), from the OmniWM menu that the OmniWM tile's click opens.
    'widgets/mullion-columns/init.luau: onRightClick = ui.popout,'
    'widgets/mullion-columns/init.luau: return look.bar(ctx, { h = h, help = help, onRightClick = ui.popout, ui.column(rows) })'
    'widgets/mullion-columns/init.luau: { w = math.max(size, #list * (BAR + SPACE) + margin), help = help, onRightClick = ui.popout, ui.row(row) }'
    # Upstream exceptions, OmniWM's own: its context menus on workspace and
    # window tiles (Rename, Close Window).
    'lib/mullion/workspace-duo.luau: local PILL_KEYS = { "key", "onClick", "target", "menu", "drop", "border", "borderWidth" }'
    'lib/mullion/workspace-duo.luau: menu = true,'
)
want=$(print -rl -- $KEPT | sort)

if [[ $found != $want ]]; then
    fail "right- and middle-click actions, unexpected:"
    comm -23 <(print -r -- $found) <(print -r -- $want)
    print -r -- "missing:"
    comm -13 <(print -r -- $found) <(print -r -- $want)
fi

has() { # name file pattern, matched outside comments
    grep -v -E '^[[:space:]]*--' $STYLE/$2 | grep -E -- $3 >/dev/null && return
    fail "plain route for $1: no /$3/ in $2"
}

# mac.settings is "battery settings", from OmniWM's Default lib/battery.luau.
has "Battery settings" lib/mullion/batteries-panel.luau 'onClick = mac\.settings'
has "the outputs" lib/audio.luau 'select = "volume output "'
has "Sound settings" lib/audio.luau 'actions\.row\("gearshape", "Sound Settings…", audio\.openSoundSettings'
has "the event" lib/calendar.luau 'open = "calendar open " \.\. event\.id'
has "the meeting's event" lib/mullion/meetings.luau 'omniwm\.run\("calendar open " \.\. eventId\)'
has "Wi-Fi Settings, its command" lib/mullion/parts.luau 'text = "Wi-Fi Settings…", command = "wifi settings"'
has "Bluetooth Settings, its command" lib/mullion/parts.luau 'text = "Bluetooth Settings…", command = "bluetooth settings"'
has "Wi-Fi Settings" lib/mullion/control-center.luau 'settings = parts\.ACTIONS\.wifiSettings'
has "Bluetooth Settings" lib/mullion/control-center.luau 'settings = parts\.ACTIONS\.bluetoothSettings'
has "Wi-Fi Settings, unavailable" lib/mullion/network-panels.luau 'settingsRow\(parts\.ACTIONS\.wifiSettings'
has "Bluetooth Settings, unavailable" lib/mullion/network-panels.luau 'settingsRow\(parts\.ACTIONS\.bluetoothSettings'
has "Displays Settings" widgets/control-center/init.luau 'actions\.row\("display", "Displays Settings…", "brightness settings"'
has "the OmniWM menu" widgets/omniwm/init.luau 'onClick = "shell menu"'
has "mute" lib/audio.luau 'mute = "volume mute"'
has "Play and Pause" lib/mullion/media-panel.luau 'hold\.toggle\(m, m\.toggle\)'
has "a player behind it" lib/mullion/media-panel.luau 'hold\.playerToggle\('
has "the input source menu" widgets/mullion-controls/init.luau 'opens\(\{ key = "layout"'
# The plain clicks beside two of the right-clicks above.
has "mute, only when the input can" widgets/mullion-privacy/component.luau 'onClick = if shown\.canMute then "microphone mute" else nil'
has "the column's window" widgets/mullion-columns/init.luau 'onClick = "window focus " \.\. target\.id'

finish gestures
