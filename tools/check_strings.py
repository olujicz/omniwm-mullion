# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz

"""Checks a style's strings/en.luau against the text its code shows.

Usage: check_strings.py <style folder> <OmniWM Resources folder | Shell.xcstrings>

OmniWM's strings come from the app's compiled en.lproj and other .lproj
Shell.strings, or, without the app (as in CI), from Shell.xcstrings in
OmniWM's sources: every key there counts as English, and a key with a
localization other than English as translated.

Fails when:
- a key passed to omniwm.l10n, or a manifest or settings title, is in neither
  en.luau nor OmniWM's own Shell.strings (it would show untranslated and
  unlisted);
- en.luau lists a key that OmniWM already translates (listing it would hide
  those translations);
- en.luau lists a key that nothing in the style uses.
"""

import json
import pathlib
import re
import subprocess
import sys

style = pathlib.Path(sys.argv[1])
resources = pathlib.Path(sys.argv[2])


def strings_file(path):
    if not path.exists():
        return {}
    out = subprocess.run(
        ["plutil", "-convert", "json", "-o", "-", str(path)],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    return json.loads(out)


def luau_string(text):
    return text.replace('\\"', '"').replace("\\\\", "\\")


# Comments and string literals, blanked out before the options table is read
# so braces and names inside them do not count.
NOISE = re.compile(
    r"--\[(=*)\[.*?\]\1\]|--[^\n]*|\[(=*)\[.*?\]\2\]"
    r"|\"(?:[^\"\\\n]|\\.)*\"|'(?:[^'\\\n]|\\.)*'",
    re.DOTALL,
)


def option_names(source):
    """The entries of a manifest's or settings file's options table, as
    (names, names with a title), or None without one. Entries are the keys
    one level inside the table whose value is a table."""
    code = NOISE.sub(lambda m: '""' if m.group()[0] in "\"'" else " ", source)
    start = re.search(r"\boptions\s*=\s*\{", code)
    if not start:
        return None
    names, titled = set(), set()
    depth, entry = 1, None
    for m in re.finditer(r"([A-Za-z_]\w*)\s*=(?!=)\s*(\{)?|[{}]", code[start.end() :]):
        key, brace = m.group(1), m.group(2)
        if key is None:
            depth += 1 if m.group() == "{" else -1
            if depth == 0:
                break
            continue
        if depth == 1 and brace:
            names.add(key)
            entry = key
        elif depth == 2 and key == "title":
            titled.add(entry)
        if brace:
            depth += 1
    return names, titled


if resources.suffix == ".xcstrings":
    # Stale entries are left over from strings OmniWM no longer uses.
    catalog = {
        key: entry
        for key, entry in json.loads(resources.read_text())["strings"].items()
        if entry.get("extractionState") != "stale"
    }
    english = set(catalog)
    translated = {
        key
        for key, entry in catalog.items()
        if any(locale != "en" for locale in entry.get("localizations", {}))
    }
else:
    english = set(strings_file(resources / "en.lproj" / "Shell.strings"))
    translated = set()
    for folder in resources.glob("*.lproj"):
        if folder.name not in ("en.lproj", "Base.lproj"):
            translated.update(strings_file(folder / "Shell.strings"))

en_source = (style / "strings" / "en.luau").read_text()
listed = {
    luau_string(k)
    for k in re.findall(r'^\s*\["((?:[^"\\]|\\.)*)"\]\s*=', en_source, re.MULTILINE)
}
listed.update(re.findall(r"^\s*([A-Za-z_]\w*)\s*=", en_source, re.MULTILINE))

unread = []  # files whose options table could not be read
used = set()  # keys that must resolve somewhere
literals = set()  # every string literal and option name in the style
for file in style.rglob("*.luau"):
    if file.parent.name == "strings":
        continue
    source = file.read_text()
    used.update(
        luau_string(k)
        for k in re.findall(r'omniwm\.l10n\(\s*"((?:[^"\\]|\\.)*)"', source)
    )
    literals.update(luau_string(k) for k in re.findall(r'"((?:[^"\\]|\\.)*)"', source))
    if file.name.endswith(".manifest.luau") or file.name == "settings.luau":
        used.update(
            luau_string(k)
            for k in re.findall(r'\btitle\s*=\s*"((?:[^"\\]|\\.)*)"', source)
        )
        options = option_names(source)
        if options is not None:
            names, titled = options
            if not names:
                unread.append(
                    f"{file.relative_to(style)}: no option names read from options"
                )
            literals.update(names)
            used.update(names - titled)

problems = list(unread)
for key in sorted(used - listed - set(english)):
    problems.append(f"strings/en.luau: missing {key!r}")
for key in sorted(listed & translated):
    problems.append(
        f"strings/en.luau: {key!r} is translated by OmniWM; remove it so its translations apply"
    )
for key in sorted(listed - used - literals):
    problems.append(f"strings/en.luau: {key!r} is not used")

if problems:
    print("\n".join(problems))
    sys.exit(1)
