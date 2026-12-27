# Security policy

## Supported versions

Only the latest Mullion in OmniWM's Community and the latest `mullion-helper` get security fixes.

## Report a vulnerability

Please don't open a public issue. Use [Report a vulnerability](https://github.com/olujicz/omniwm-mullion/security/advisories/new) instead; only the maintainer sees it. Say what an attacker could do, how to reproduce it, and which versions you have.

These matter most:

- `mullion-helper` and `mullion-helper-idevices` ([how they are kept apart](helper/README.md#two-executables))
- `provider.zsh` and the scripts it loads, which run with OmniWM's permissions once you allow them
- the release workflow, which signs the helper

Report a problem in OmniWM itself to [OmniWM](https://github.com/OmniNull/OmniWM), and one in libimobiledevice to [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice).

## Check a download

`mullion-helper` is signed with a Developer ID and notarized by Apple. Homebrew checks the archive's SHA-256 when it installs it.
