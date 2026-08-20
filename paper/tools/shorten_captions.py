#!/usr/bin/env python3
"""Give every float caption a short optional argument for the float lists.

Part of the term paper "The SIMT Bargain" (ELL305, IIT Delhi).

House style requires captions to be full sentences that state the conclusion the
reader should draw. That is right under a float and wrong in the List of Figures
and Tables, where the same captions ran to twenty pages. LaTeX solves this with
the optional argument of \\caption, which supplies a short entry for the list
while the long text stays on the page.

Writing more than two hundred short arguments by hand invites drift, so this
script derives each one from the caption's first sentence. It is safe to re-run:
any existing optional argument is regenerated, because every one of them was
produced by this script in the first place.

Cross-references are kept. \\cref and \\Cref survive being written to the .lof
file and re-executed there, and deleting them was worse than keeping them: it
left sentences such as "derived from at N = 4096". Citations, labels and
footnotes are dropped, because they carry no meaning in a list of figures.

Usage:
    python3 tools/shorten_captions.py chapters/*.tex
    python3 tools/shorten_captions.py --dry-run chapters/*.tex
"""

from __future__ import annotations

import argparse
import re
from typing import Optional, Tuple

MAX_LEN = 92

# Commands dropped together with their braced argument.
DROP_WITH_ARG = ("citep", "citet", "citealp", "cite", "label", "footnote")

ELLIPSIS = "\\,\\ldots"


def match_delim(s: str, open_idx: int) -> Optional[int]:
    """Index of the delimiter closing the brace or bracket at open_idx."""
    pairs = {"{": "}", "[": "]"}
    opener = s[open_idx]
    closer = pairs[opener]
    depth = 0
    i = open_idx
    while i < len(s):
        c = s[i]
        if c == "\\":
            i += 2
            continue
        if c == opener:
            depth += 1
        elif c == closer:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return None


def drop_commands(text: str) -> str:
    """Remove citation, label and footnote commands with their arguments."""
    pattern = re.compile(r"\\(" + "|".join(DROP_WITH_ARG) + r")(?![a-zA-Z])")
    while True:
        m = pattern.search(text)
        if not m:
            return text
        j = m.end()
        # Skip an optional argument, then the mandatory one.
        for delim in ("[", "{"):
            if j < len(text) and text[j] == delim:
                end = match_delim(text, j)
                if end is None:
                    return text[:m.start()] + text[j:]
                j = end + 1
        text = text[:m.start()] + text[j:]


def first_sentence(text: str) -> str:
    """First sentence, ignoring full stops inside braces or maths."""
    depth = 0
    in_math = False
    i = 0
    while i < len(text):
        c = text[i]
        if c == "\\":
            i += 2
            continue
        if c == "$":
            in_math = not in_math
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        elif c == "." and depth == 0 and not in_math:
            if text[i + 1:i + 2] in ("", " ", "\n"):
                prev = text[max(0, i - 4):i]
                if not prev.endswith(("e.g", "i.e", "cf", "vs", "Fig", "Eq",
                                      "no", "No", "etc")):
                    return text[:i]
        i += 1
    return text


def tidy(text: str) -> str:
    # A long caption may wrap a line inside a command argument with a comment
    # character. Whitespace is collapsed below, which would turn that comment
    # into a live one and swallow the rest of the short argument, so comments go
    # first.
    text = re.sub(r"(?<!\\)%[^\n]*\n?", "", text)
    text = drop_commands(text)
    text = re.sub(r"\s+", " ", text).strip()
    text = re.sub(r"\s+([,;:.])", r"\1", text)
    text = re.sub(r"\(\s*\)", "", text)
    text = re.sub(r"\s{2,}", " ", text)
    return text.strip(" ,;:")


def balanced(text: str) -> bool:
    return (text.count("{") == text.count("}")
            and text.count("$") % 2 == 0
            and text.count("[") == text.count("]"))


def shorten(caption: str) -> str:
    short = tidy(first_sentence(caption))
    if len(short) <= MAX_LEN and balanced(short):
        return short

    cut = short[:MAX_LEN]
    # Retreat to a word boundary, then keep retreating until the fragment is
    # syntactically self-contained: no half-open group, no partial command, no
    # unmatched maths.
    while cut and not balanced(cut.rstrip(" ,;:.\\")):
        if " " not in cut:
            break
        cut = cut[:cut.rfind(" ")]
    if " " in cut and not cut.endswith(" "):
        cut = cut[:cut.rfind(" ")]
    cut = re.sub(r"\\[a-zA-Z]*$", "", cut).rstrip(" ,;:.\\")
    if not balanced(cut):
        # Give up on truncation rather than emit something unbalanced.
        return short
    return cut + ELLIPSIS


def process(src: str) -> Tuple[str, int]:
    out = []
    i = 0
    changed = 0
    while True:
        idx = src.find("\\caption", i)
        if idx == -1:
            out.append(src[i:])
            break
        after = idx + len("\\caption")
        nxt = src[after:after + 1]

        # \captionsetup, \captionof, \caption* and friends: leave alone.
        if nxt not in ("[", "{"):
            out.append(src[i:after])
            i = after
            continue

        # Discard any existing optional argument: all of them are ours.
        opt_end = None
        if nxt == "[":
            opt_end = match_delim(src, after)
            if opt_end is None:
                out.append(src[i:after])
                i = after
                continue
            after = opt_end + 1
            if src[after:after + 1] != "{":
                out.append(src[i:after])
                i = after
                continue

        end = match_delim(src, after)
        if end is None:
            out.append(src[i:after])
            i = after
            continue

        body = src[after + 1:end]
        short = shorten(body)
        out.append(src[i:idx])
        if short and short != tidy(body):
            out.append("\\caption[" + short + "]{" + body + "}")
            changed += 1
        else:
            out.append("\\caption{" + body + "}")
        i = end + 1
    return "".join(out), changed


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("files", nargs="+")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--show", action="store_true",
                    help="print every short caption produced")
    args = ap.parse_args()

    total = 0
    for path in args.files:
        with open(path) as fh:
            src = fh.read()
        new, n = process(src)
        total += n
        if args.show:
            for m in re.finditer(r"\\caption\[([^\]]*)\]", new):
                print(f"  {path}: {m.group(1)}")
        if n and not args.dry_run:
            with open(path, "w") as fh:
                fh.write(new)
        print(f"{path}: {n} captions shortened")
    print(f"total: {total}")
    if args.dry_run:
        print("(dry run: nothing written)")


if __name__ == "__main__":
    main()
