"""devdash files tree: prints the tree of the files given in stdin, for the files pane (fzf)

    python3 tree.py ROOT EXPANDED_FILE < "<git code>\t<relative path>" lines

The colors are the theme's: DEVDASH_TREE_PALETTE="name=#rrggbb ..." (faint, accent, accent2, fg, dim, info, warn,
error), given by devdash-files; the hacker ones when it's missing

Each output line is "<absolute path>\t<dir|file>\t<relative path>\t<colored tree row>". Directories come first, then
files, each sorted by name; directories are folded unless they're listed in EXPANDED_FILE. A directory shows the
git status of its content (the most important one)
"""

import os
import sys
from pathlib import Path

RESET = "\x1b[0m"


def rgb(hex_color: str, bold: bool = False) -> str:
    red, green, blue = (int(hex_color[i : i + 2], 16) for i in (1, 3, 5))
    return f"\x1b[{'1;' if bold else ''}38;2;{red};{green};{blue}m"


# the theme's palette (hacker by default)
PALETTE = {
    "faint": "#2c3a33",
    "accent": "#2fbf71",
    "accent2": "#4ade80",
    "fg": "#a3b8ab",
    "dim": "#46564d",
    "info": "#22a6c8",
    "warn": "#d4a017",
    "error": "#d9485f",
}
for entry in os.environ.get("DEVDASH_TREE_PALETTE", "").split():
    name, _, value = entry.partition("=")
    if name in PALETTE and len(value) == 7 and value.startswith("#"):
        PALETTE[name] = value

BRANCH = rgb(PALETTE["faint"])
DIR = rgb(PALETTE["accent2"], bold=True)
FILE = rgb(PALETTE["fg"])
DIM = rgb(PALETTE["dim"])

# git mark of a status code: (character, color, importance)
MARKS = {
    "conflict": ("!", rgb(PALETTE["error"]), 5),
    "deleted": ("D", rgb(PALETTE["error"]), 4),
    "modified": ("M", rgb(PALETTE["warn"]), 3),
    "added": ("A", rgb(PALETTE["accent"]), 2),
    "renamed": ("R", rgb(PALETTE["accent2"]), 2),
    "new": ("?", rgb(PALETTE["info"]), 1),
}


def mark_of(code: str) -> str | None:
    """Kind of git change of a status code (`git status --porcelain`), or None if it's clean"""
    if code == "??":
        return "new"
    if "U" in code:
        return "conflict"
    if "D" in code:
        return "deleted"
    if code.startswith("R"):
        return "renamed"
    if code.startswith("A"):
        return "added"
    if "M" in code:
        return "modified"
    return None


class Node:
    def __init__(self) -> None:
        self.dirs: dict[str, Node] = {}
        self.files: dict[str, str | None] = {}
        self.mark: str | None = None
        self.count = 0


def add(root: Node, path: str, mark: str | None) -> None:
    parts = path.split("/")
    node = root
    for part in parts[:-1]:
        node.count += 1
        node = node.dirs.setdefault(part, Node())
        if mark and (node.mark is None or MARKS[mark][2] > MARKS[node.mark][2]):
            node.mark = mark
    node.count += 1
    node.files[parts[-1]] = mark


def render(
    node: Node, root: str, rel: str, prefix: str, expanded: set[str], out: list[str]
) -> None:
    entries = [
        (name, child)
        for name, child in sorted(node.dirs.items(), key=lambda item: item[0].lower())
    ]
    entries += [
        (name, mark)
        for name, mark in sorted(node.files.items(), key=lambda item: item[0].lower())
    ]
    for index, (name, value) in enumerate(entries):
        last = index == len(entries) - 1
        branch = f"{BRANCH}{prefix}{'└─ ' if last else '├─ '}"
        path = f"{rel}{name}"
        if isinstance(value, Node):
            closed = path not in expanded
            mark = f" {MARKS[value.mark][1]}●" if value.mark else ""
            count = f" {DIM}{value.count}" if closed else ""
            row = f"{branch}{DIR}{'▸' if closed else '▾'} {name}/{RESET}{mark}{count}{RESET}"
            out.append(f"{root}/{path}\tdir\t{path}\t{row}")
            if not closed:
                render(
                    value,
                    root,
                    f"{path}/",
                    prefix + ("   " if last else "│  "),
                    expanded,
                    out,
                )
        else:
            character, color = (
                (MARKS[value][0], MARKS[value][1]) if value else (" ", "")
            )
            out.append(
                f"{root}/{path}\tfile\t{path}\t{branch}{color}{character} {FILE}{name}{RESET}"
            )


def main() -> None:
    root, expanded_file = sys.argv[1], sys.argv[2]
    try:
        expanded = set(Path(expanded_file).read_text().split("\n"))
    except OSError:
        expanded = set()

    tree = Node()
    for line in sys.stdin:
        code, _, path = line.rstrip("\n").partition("\t")
        if path:
            add(tree, path, mark_of(code))

    out: list[str] = []
    render(tree, root.rstrip("/"), "", "", expanded, out)
    sys.stdout.write("\n".join(out) + ("\n" if out else ""))


if __name__ == "__main__":
    main()
