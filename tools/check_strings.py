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


if resources.suffix == ".xcstrings":
    catalog = json.loads(resources.read_text())["strings"]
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
        options = re.search(r"\boptions\s*=\s*\{(.*)\}", source, re.DOTALL)
        if options:
            names = set(
                re.findall(
                    r"^\s{8}([A-Za-z_]\w*)\s*=\s*\{", options.group(1), re.MULTILINE
                )
            )
            titled = set(
                re.findall(
                    r"^\s{8}([A-Za-z_]\w*)\s*=\s*\{[^}]*\btitle\s*=",
                    options.group(1),
                    re.MULTILINE | re.DOTALL,
                )
            )
            literals.update(names)
            used.update(names - titled)

problems = []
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
