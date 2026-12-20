-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Music players for Mullion's Live Activity, besides the one in Now Playing
-- (lib/mullion/media-hold.luau, hold.behind). macOS lists one app as Now
-- Playing and sends every media command to it, so once a video or call app
-- (Viber, a browser) takes that place, music in another app cannot be
-- reached through it. This recipe reaches each player by name: Spotifast
-- through its own command line, Spotify and Music through AppleScript
-- (macOS asks once to let OmniWM control each). A player that is not running
-- is left alone, not launched.
--
-- Commands: mullion-player-<id>-play and mullion-player-<id>-pause, for
-- each id in PLAYERS.
--
-- Shell value (the Live widget reads it):
--   mullion.players  {"at": seconds, "players": [{"id", "playing", "title",
--                    "artist"}]}, the running players with a track, read
--                    every POLL seconds (POLL_IDLE while none plays) and
--                    after a command; set when it changes, and every minute
--                    so Live sees the recipe runs

local SPOTIFAST = "/Applications/Spotifast.app/Contents/MacOS/Spotifast"
local POLL = 5
local POLL_IDLE = 15
-- OmniWM ends a read after 30 seconds and reports it, but never reports one
-- it refused (while Overview is open, say): past this, a read counts as over.
local READ_LOST = 35
local REPUBLISH = 60

-- The AppleScript that sends `action` to `app` while it runs.
local function script(app: string, action: string): { string }
    return {
        "/usr/bin/osascript",
        "-e",
        string.format('if application "%s" is running then tell application "%s" to %s', app, app, action),
    }
end

local PLAYERS: { [string]: { [string]: { string } } } = {
    spotifast = { play = { SPOTIFAST, "play" }, pause = { SPOTIFAST, "pause" } },
    spotify = { play = script("Spotify", "play"), pause = script("Spotify", "pause") },
    music = { play = script("Music", "play"), pause = script("Music", "pause") },
}

-- Prints the reading as JSON: one line per running player with a track,
-- "<id> TAB <state> TAB <title> TAB <artist>", made into JSON by jq. The
-- players are read side by side, each for at most 20 seconds, so one that
-- hangs is left out instead of holding up the others. Sorted, as they may
-- finish in any order. Only a player's first line counts: a track's name may
-- hold a line break, which must not add a player.
local READ = {
    "/bin/sh",
    "-c",
    [[
spotifast=/Applications/Spotifast.app/Contents/MacOS/Spotifast
limit() { /usr/bin/perl -e 'alarm shift; exec @ARGV' 20 "$@"; }
# Asked only while it runs: a tell would launch one that quit just now.
osa() {
    limit /usr/bin/osascript -e "if application \"$1\" is running then tell application \"$1\" to return (player state as text) & tab & (name of current track) & tab & (artist of current track)" 2>/dev/null
}
# This user's processes only, not another account's (fast user switching).
runs() { pgrep -U "$(id -u)" -xq "$1"; }
{
    if runs Spotifast; then
        limit "$spotifast" now-playing --raw 2>/dev/null | awk -F '\t' 'NR == 1 { print "spotifast\t" $1 "\t" $2 "\t" $3 }' &
    fi
    if runs Spotify; then osa Spotify | awk 'NR == 1 { print "spotify\t" $0 }' & fi
    if runs Music; then osa Music | awk 'NR == 1 { print "music\t" $0 }' & fi
    wait
} | /usr/bin/jq -cRn --argjson at "$(date +%s)" \
    '{at: $at, players: [inputs | split("\t") | select(length >= 4)
        | {id: .[0], playing: (.[1] == "playing"), title: .[2], artist: .[3]}]
        | sort_by(.id as $id | ["spotifast", "spotify", "music"] | index($id))}'
]],
    "mullion-players",
}

local published = ""
local publishedAt = 0
-- When the last read started, whether it is still running, and whether a
-- command asked for another meanwhile.
local startedAt = 0
local running = false
local again = false
-- Whether a player played at the last reading.
local playing = false

-- One read at a time: a player that hangs must not pile them up.
local function read()
    if running and math.abs(os.time() - startedAt) < READ_LOST then
        again = true
        return
    end
    local started = os.time()
    startedAt, running, again = started, true, false
    omniwm.launch(READ, function(result)
        if startedAt ~= started then
            return -- given up on, and a later read took over
        end
        running = false
        if again then
            read()
        end
        if result.status ~= "exited" or result.code ~= 0 then
            return
        end
        local text = string.gsub(result.stdout, "%s+$", "")
        -- The reading without its time, to tell a change.
        local players = string.gsub(text, '"at":%d+,?', "")
        playing = string.find(players, '"playing":true', 1, true) ~= nil
        if players ~= published or os.time() - publishedAt >= REPUBLISH then
            omniwm.dispatch("shell", "set", "mullion.players", text)
            published, publishedAt = players, os.time()
        end
    end)
end

for id, actions in PLAYERS do
    for action, argv in actions do
        omniwm.command("mullion-player-" .. id .. "-" .. action, function()
            omniwm.launch(argv, function()
                -- A second later, so the reading's time is past the click's
                -- (hold.behind keeps the click until then).
                omniwm.timer({ afterSeconds = 1.2 }, read)
            end)
        end, { fromWidgets = true })
    end
end

omniwm.timer({ afterSeconds = 1 }, read)
omniwm.timer({ everySeconds = POLL }, function()
    -- A read still running is enough; with nothing playing, so is a slower pace.
    -- abs: a clock set back must not stop the readings.
    local since = math.abs(os.time() - startedAt)
    if since >= (if running then READ_LOST elseif playing then POLL else POLL_IDLE) - 1 then
        read()
    end
end)
