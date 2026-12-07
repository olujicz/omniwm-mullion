# OmniWM Mullion

An [OmniWM](https://github.com/OmniNull/OmniWM) shell style: a vertical Liquid Glass workspace bar in native macOS colours. See [styles/mullion](styles/mullion/README.md).

## Install

In OmniWM, open **Settings > Styles & Widgets > Get Styles > Add from GitHub…**, paste this repository's URL, install **Mullion** and choose **Use Style**.

## Develop

The style lives in `styles/mullion/`; only that folder is installed.

```sh
make check      # type-check the style and its strings against the installed OmniWM (needs luau-lsp)
make install    # copy the style to ~/.config/omniwm/shell/mullion
make uninstall  # move it to ~/.config/omniwm/shell/.backups/make-mullion-<date>
```

`make install` does not select the style. Choose it in **Settings > Styles & Widgets**, or run `omniwmctl shell profile mullion`. Raise `version` in `styles/mullion/style.luau` to offer gallery users an update.

## Licence

GPL-2.0-only. See [LICENSE](LICENSE).
