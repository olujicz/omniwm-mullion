# Tests

`mise exec -- just ci` runs everything; CI runs the same.

- `*.test.luau`: Luau tests, one file per lib or widget. Pure libs are
  required directly; widgets and libs that need OmniShell (`ui`, `omniwm`,
  `look`, `json`) load through the fake host, `host.luau`. They share
  `check`, `ok`, `near`, `done` and the `json` stand-in from `check.luau`.
- `*.test.zsh`: the helper's `provider.zsh` and the files it loads (run
  `just pin` after editing one of those), the tools and source lints, with a
  recording `omniwmctl` stub (`fake_ctl`). They source `lib.zsh` first:
  it sets `ROOT`, `STYLE`, `HELPER_DIR` and a scratch `WORK`, and gives
  `check`, `fail`, `finish` and `sha`.
- `helper/Tests/`: the Swift helper (`swift test`).

## The fake host

```luau
local host = require("./host")
local live = host.widget("live")              -- render, popout, trigger
local meetings = host.lib("mullion/meetings")
local ctx = host.ctx({ vars = { ["mullion.alert"] = host.encode({ ... }) } })
host.find(live.render(ctx), "meeting")        -- the node keyed "meeting"
host.calls                                    -- { {"run", "media pause"}, {"open", url} }
host.store, host.now, host.reset()
host.fire()                                   -- run the omniwm.after timers waiting, moving host.clock
host.fire(0.02)                               -- only those due in the next 0.02 s
host.sent[1]({ ok = true })                   -- answer the first omniwm.provider.send
```

The luau CLI cannot read files, so `just test` first bundles the style into
`.sources.luau` (`sources.zsh`, git-ignored). Run one file by hand with
`zsh tests/sources.zsh && luau tests/<name>.test.luau`.

`dimmerly.luau` is a fake Dimmerly on top of it: `server.serve()` answers
the requests made so far as Dimmerly's Local Control would, and
`server.decide(true)` is the click on Allow. Keep it to what Dimmerly's API
description says (`Dimmerly/Services/LocalControlServer.swift` there).

`host.reset()` does not reset what a lib keeps in its own locals. For one,
`service.luau` logs a refusal once until that service works again, across
tests too. A test that expects the log first makes a call that works, such as
`service.after(1, function() end)`.

Grow the fake only as far as a test needs: a widget that reads a new
`look` value or OmniWM module may need a line in `host.luau`.

## Rules

- **A bug fix comes with a test that fails without the fix.** Check that it
  does: undo the fix, run the test, see it fail.
- **Test behaviour through the hooks** a user reaches: render a widget and
  find its node by key, call its `onClick`, fire its `trigger`, and assert
  on `host.calls` and `host.store`. Not on private helpers or styling.
- **Time comes from `host.now`** (the fake `os.time`), never the real clock.
- **A new widget is smoke-tested for free** (`widgets-smoke.test.luau`);
  add a widget test when it has logic: what shows when, what a click does.
- **What tests cannot see** (look, motion, hover, the real panel opening)
  needs a check on screen. `tools/scenario.sh` puts the style in a state to
  check. [CONTRIBUTING.md](../CONTRIBUTING.md#checking-the-meeting-card)
  lists what to look at after a change to the card.
- Keep it plain: assertions on keys and calls, no snapshot files, no new
  test framework.
