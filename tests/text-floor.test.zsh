#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Text floor (macOS 27 UI Kit): words and numerals are at least 10 pt, the
# kit's Mini label. Only chevrons and modifier glyphs, which are symbols and
# not text, may go to 9 pt. Where a count cannot reach 10 pt in its shape,
# the shape stays and the text goes.
#
# Every text node in the style is read here: its size must be a literal of
# 10 or more, a math.max with a floor of 10 or more, the bar text size (12 pt
# or more) less at most 2, the caption size, an if/else of those, or a local
# whose nearest "local" above it is one of them on one line, or a call to a
# local function whose every return is one of them. OmniWM's widgets shipped
# unchanged (tools/check.sh holds them to OmniWM's copy) are left out. Text built from a props table (ui.text(props)) cannot be read
# this way: each such call is listed below with what covers it, and
# tests/text-floor.test.luau renders those at every bar size.
# A text node without a size is not checked: OmniWM then draws it at 12 pt,
# or 10 pt for the small and caption styles (ShellTextStore.swift), both at
# or over the floor.
# Run: zsh tests/text-floor.test.zsh

source ${0:A:h}/lib.zsh

# Prints "file<TAB>expression" for each text size under the floor, and
# "file<TAB>(props)" for each ui.text called with a variable.
scan() {
    perl -e '
        local $/;
        # True when the whole of $e is one call to $fn: its "(" closes at the end.
        sub whole {
            my ($e, $fn) = @_;
            return 0 unless index($e, "$fn(") == 0;
            my $d = 0;
            for my $i (length($fn) .. length($e) - 1) {
                my $c = substr($e, $i, 1);
                $d++ if $c eq "(";
                $d-- if $c eq ")";
                return $i == length($e) - 1 if $d == 0;
            }
            return 0;
        }
        # $s is the file up to the text node: a name resolves to its nearest
        # "local name =" above it.
        sub ok {
            my ($e, $s, $seen) = @_;
            $e =~ s/^\s+|\s+$//g;
            return $1 >= 10 if $e =~ /^(\d+(?:\.\d+)?)$/;
            return ok($1, $s, $seen) && ok($2, $s, $seen) if $e =~ /^if .+? then (.+?) else (.+)$/;
            return $1 >= 10 if $e =~ /^math\.max\((\d+(?:\.\d+)?),/ && whole($e, "math.max");
            return 1 if $e =~ /^(?:glass|look|L)\.barTextSize\(ctx\)(?: - [12])?$/;
            return 1 if $e =~ /^(?:glass|look|L)\.CAPTION_SIZE$/;
            return ok($1, $s, $seen) if $e =~ /^(.+) \+ \d+(?:\.\d+)?$/;
            if ($e =~ /^([A-Za-z_]\w*)\(/ && whole($e, $1) && !$seen->{"$1()"}++
                && $s =~ /^local function \Q$1\E\(.*?\n(.*?)^end$/ms) {
                my @returns = $1 =~ /^\s*return (.+?)\s*$/mg;
                return @returns && !grep { !ok($_, $s, $seen) } @returns;
            }
            if ($e =~ /^([A-Za-z_]\w*)( - [12])?$/ && !$seen->{$1}++) {
                my ($var, $less, $rhs) = ($1, $2 // "");
                $rhs = $1 while $s =~ /^\s*local \Q$var\E = (.+?)\s*$/mg;
                return defined $rhs && ok("$rhs$less", $s, $seen);
            }
            return 0;
        }
        for my $f (@ARGV) {
            open my $h, "<", $f or die "$f: $!";
            my $s = <$h>;
            close $h;
            # OmniWM'"'"'s widgets shipped unchanged (tools/check.sh holds them
            # to OmniWM'"'"'s copy).
            my ($header) = $s =~ /\A((?:--[^\n]*\n)*)/;
            next if $f =~ m{/widgets/[^/]+/init\.luau$} && $header =~ /widget, unchanged/;
            $s =~ s/--[^\n]*//g;
            (my $name = $f) =~ s{^.*/styles/mullion/}{};
            while ($s =~ /\b\w+\.text\s*\(?\s*(\{((?:[^{}]++|(?1))*)\})/g) {
                my ($body, $at) = ($2, $-[0]);
                my ($d, @fields) = (0, "");
                for my $c (split //, $body) {
                    if ($c eq "," && $d == 0) { push @fields, ""; next }
                    $d++ if $c =~ /[{(\[]/;
                    $d-- if $c =~ /[})\]]/;
                    $fields[-1] .= $c;
                }
                my ($size) = grep { /^\s*size\s*=/ } @fields;
                next unless defined $size;
                $size =~ s/^\s*size\s*=\s*//;
                $size =~ s/\s+/ /g;
                $size =~ s/ $//;
                print "$name\t$size\n" unless ok($size, substr($s, 0, $at), {});
            }
            while ($s =~ /\b\w+\.text\s*(\((?!\s*\{)(?:[^()]++|(?1))*\))/g) {
                print "$name\t$1\n";
            }
        }
    ' $STYLE/**/*.luau(.N)
}

# Each ui.text(props) call and what holds it to the floor:
# - widgets/clock rolling: the clock's digits, rendered by the Luau test;
# - widgets/clock rolling's literal (":"), the same;
# - workspace-badges.luau countCapsule: the badge counts, rendered by the
#   Luau test;
# - workspace-marks.luau labelNode (props, and its layers): the shortcut
#   hint, checked below, and the header text, sized by labelTextSize (10 pt
#   floor);
# - parts.luau headline: sets its size to 13 pt itself;
# - look.luau caption: sets its size to 11 pt itself;
# - look.luau rowTitle: sets its size to 13 pt itself.
KNOWN=$'lib/look.luau\t(props)
lib/look.luau\t(props)
lib/mullion/parts.luau\t(props)
widgets/clock/init.luau\t(props)
widgets/clock/init.luau\t(props)
lib/mullion/workspace-marks.luau\t(props)
lib/mullion/workspace-marks.luau\t(layer)
lib/mullion/workspace-badges.luau\t(label)'

found=$(scan)
# batteries-panel.luau percent(): its size is a parameter, checked below.
under=$(print -r -- $found | grep -v $'\t(' | grep -vx $'lib/mullion/batteries-panel.luau\tsize')
check "text under the floor" "$under" ""
check "props text calls" "$(print -r -- $found | grep $'\t(' | sort)" "$(print -r -- $KNOWN | sort)"

# The shortcut hint (hintSwap) sets its size on the props: that expression
# is held to the same rules as a text node's size.
hint=$(sed -E 's/--.*$//' $STYLE/lib/mullion/workspace-marks.luau | grep -E -A2 '^\s*hint\.size = ')
check "hint size line" "$(print -r -- $hint | grep -c 'hint\.size = ')" "1"
hintExpr=$(print -r -- $hint | tr '\n' ' ' | sed -E 's/^ *hint\.size = //; s/ +/ /g; s/ $//')
probe=$(mktemp -d)
mkdir -p $probe/styles/mullion
print -r -- "local h = ui.text{ text = \"x\", size = $hintExpr }" > $probe/styles/mullion/hint.luau
check "hint size floored" "$(STYLE=$probe/styles/mullion scan)" ""
rm -r $probe

# The battery percentages take their size from their callers.
sizes=$(sed -E 's/--.*$//' $STYLE/lib/mullion/batteries-panel.luau | grep -oE 'percent\(ctx, .*, [0-9]+, true\)' \
    | sed -E 's/.*, ([0-9]+), true\)/\1/' | sort -u | tr '\n' ' ')
check "battery percent sizes" "$sizes" "13 22 "

# The scan itself: each probe marked "bad" must be reported, and only those.
probe=$(mktemp -d)
mkdir -p $probe/styles/mullion/widgets/clock
print -r -- 'local a = ui.text{ text = "bad", size = 9 }
local b = ui.text{ text = "bad", size = math.max(7, w) }
local c = ui.text{ text = "bad", size = mystery }
local small = math.max(10, w)
local d = ui.text{ text = "good", size = small + 1 }
local e = ui.text{ text = "bad", size = math.max(10, w) - 4 }
local f = ui.text{ text = "bad", size = math.max(10, w) * 0.5 }
local g = ui.text{ text = "bad", size = small - 2 }
local h = ui.text({ text = "bad", size = 9 })
local function first()
    local size = 13
    return ui.text{ text = "good", size = size }
end
local function second()
    local size = 7
    return ui.text{ text = "bad", size = size }
end
local function low(w)
    if w then
        return math.max(10, w)
    end
    return 9
end
local function high(w)
    return math.max(10, w)
end
local i = ui.text{ text = "bad", size = low(w) }
local j = ui.text{ text = "good", size = high(w) }
local k = ui.text(table.clone(x))' > $probe/styles/mullion/probe.luau
# Only a widget whose header says "widget, unchanged" is left out.
print -r -- '-- keeps the frame size unchanged
local a = ui.text{ text = "bad", size = 6 }' > $probe/styles/mullion/frame.luau
print -r -- '-- OmniWM'"'"'s Default clock widget, unchanged.
local a = ui.text{ text = "skipped", size = 6 }' > $probe/styles/mullion/widgets/clock/init.luau
check "scan catches" "$(STYLE=$probe/styles/mullion scan | cut -f2 | tr '\n' '|')" \
    "6|9|math.max(7, w)|mystery|math.max(10, w) - 4|math.max(10, w) * 0.5|small - 2|9|size|low(w)|(table.clone(x))|"
rm -r $probe

finish text-floor
