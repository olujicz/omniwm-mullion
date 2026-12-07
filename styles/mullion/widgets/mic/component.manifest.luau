-- Microphone button: shows while an app uses the microphone, orange when
-- live, red and slashed when muted; click mutes or unmutes the default input.
return {
    title = "Microphone",
    icon = "mic.fill",
    views = { "bar" },
    capabilities = {
        provider = true,
    },
    provider = {
        command = { "provider.zsh" },
    },
}
