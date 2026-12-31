# How Mullion uses Dimmerly

Setup is in [External monitor brightness](optional-dependencies.md#external-monitor-brightness-dimmerly). This page says what Mullion sends, and how safe its access is.

Mullion never asks for approval by itself, only when you click **Connect Dimmerly…**. After a request you refuse or leave unanswered, Dimmerly takes no new ones for a minute, and longer each time in a row. Displays says when to try again.

Mullion talks to Dimmerly at `127.0.0.1:47321` only while Control Center is open. It reads the levels at most every two seconds; a level you set, by dragging a slider or scrolling, is sent at once, up to about seven times a second. A display macOS can set stays with macOS. Quit Dimmerly and its monitors go back to "Unavailable" within ten seconds.

Turning Local Control off in Dimmerly only pauses Mullion, which keeps its key and works again once it is back on. To end its access, remove Mullion in Dimmerly under **Settings > General > Local Control**. The next time you open Control Center, Mullion says that Dimmerly no longer accepts its key, drops it and offers **Connect Dimmerly…** again.

## Where the key is kept

Dimmerly gives Mullion a key, and Mullion keeps it with OmniWM's other widget data, in a `.store` file in `~/.local/state/omniwm/shell` (or under `$XDG_STATE_HOME`). OmniWM doesn't encrypt that file or put it in the Keychain, and backups of your home folder include it. Any software running in your account can read it, and so may other accounts on the Mac, depending on the permissions of the file and of the folders above it. Other software could also answer at Dimmerly's port while Local Control isn't running, and be sent the key.

A copied key alone doesn't work from another program. Dimmerly remembers the code signature of the OmniWM you approved, and refuses the key from anything else, and from any other account. You can move OmniWM or update it without connecting again, as long as it stays signed by the same developer with the hardened runtime. This doesn't stop all other software in your account. What can still get through:

- Software that changes Dimmerly's saved settings, where the approved apps are listed.
- Software that gets OmniWM to act for it. Every widget or style in OmniWM counts as OmniWM, so one that OmniWM allows to connect to `127.0.0.1` and that has the key can use it.
- Software with administrator rights.

An OmniWM without a developer's signature, such as one you built yourself, has only the key: any program in your account that copies it can use it. Dimmerly says so when it asks, and in **Settings > General > Local Control**.

If Dimmerly can't check OmniWM's signature, for example because OmniWM was updated while it runs, Mullion keeps its key and tries again. If that lasts, restart OmniWM.

If you think the key was copied, remove Mullion in Dimmerly and connect again.
