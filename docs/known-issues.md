# Known issues

- **Microphone capsule stays on after a call.** After a Google Meet call in Chrome, the capsule can stay orange after the call ends, even once the tab is closed. Nothing is recording then: macOS shows no orange dot, and Core Audio reports no process using an input. Mullion only shows OmniWM's `privacy.microphone`; OmniWM (`PrivacyMonitor`) updates it when Core Audio notifies a change and seems to miss the notice when Chrome ends its audio process while it is still recording. Restarting OmniWM clears it. Seen with OmniWM 0.9.0; not yet reported upstream.
