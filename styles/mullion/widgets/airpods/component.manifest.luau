-- AirPods noise control (Transparency, Adaptive, Noise Cancellation, Off when
-- allowed) through pods-control (brew install raulgg/tap/pods-control).
-- A pill above the controls pill, only while AirPods are connected: the
-- AirPods (battery, volume) and their noise-control modes.
return {
    title = "AirPods",
    icon = "airpodspro",
    views = { "bar" },
    capabilities = {
        provider = true,
    },
    provider = {
        command = { "provider.zsh" },
    },
}
