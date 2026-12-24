#!/usr/bin/python3 -I
"""Check that what the code and the docs point at exists: doc files, quoted section titles, links and named tests.

A section is named as  docs/research/input.md "Carbon hotkeys share one ID space",  a test by its name in backticks
or as  (test: <Suite>.<name>).  Prints each reference that leads nowhere and ends with 1 when there is one.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOC_REFERENCE = re.compile(r'((?:[\w-]+/)*[\w-]+\.md)\b`?\)?(?:[,:]? \(?"([^"$]+)")?')
LINK = re.compile(r"\]\(([^)#:]+)(?:#[^)]*)?\)")
NAMED_TEST = re.compile(r"`(?:\w+\.)?(test[A-Z]\w+)`|`(\w+Tests)(?:\.(?!swift`)(\w+)|\.swift)?`|\(test: (\w+)(?:\.(\w+))?")
# Docs of the source apps, which the research notes name as evidence.
OF_A_SOURCE_APP = re.compile(r"^src/|^AGENTS\.md$|Specs\.md$")
# This file tells where code came from, so it names files and tests of other projects.
NAMES_OTHER_PROJECTS = "docs/upstream.md"


def text_files(*folders):
    for folder in folders:
        for path in sorted((ROOT / folder).rglob("*")):
            if path.is_file() and path.suffix in {".swift", ".h", ".c", ".m", ".sh", ".py", ".md"}:
                yield path


def unwrapped(text):
    """The text on one line, without what starts a line of a comment, so that a title may run over a line's end."""
    return re.sub(r"\s*\n\s*(?:///?|#|\*)?\s*", " ", text)


def plain(title):
    return title.replace("`", "").strip()


def headings(path):
    return {plain(title) for title in re.findall(r"^#+ (.+)$", path.read_text(), re.M)}


def find_doc(name, source):
    """A doc is named by its path in the repo, in docs, or beside the file that names it."""
    for folder in (ROOT, ROOT / "docs", ROOT / "docs/research", ROOT / "docs/window-tracking", source.parent):
        if (folder / name).is_file():
            return folder / name
    return None


def problems(path, tests):
    text, where = path.read_text(), path.relative_to(ROOT)
    flat = unwrapped(text)
    if str(where) == NAMES_OTHER_PROJECTS or path == pathlib.Path(__file__).resolve():
        return
    for name, title in DOC_REFERENCE.findall(flat):
        doc = find_doc(name, path)
        if doc is None:
            if where.is_relative_to("docs/research") and OF_A_SOURCE_APP.search(name):
                continue
            yield f"{where}: no doc {name}"
        elif title and plain(title) not in headings(doc):
            yield f'{where}: {name} has no section "{title}"'
    if path.suffix == ".md":
        for link in LINK.findall(text):
            if not (path.parent / link).exists():
                yield f"{where}: broken link {link}"
    for names in NAMED_TEST.findall(flat):
        for name in filter(None, names):
            if name not in tests:
                yield f"{where}: no test {name}"


def main():
    tests = {folder.name for folder in (ROOT / "Tests").iterdir()}
    for path in text_files("Tests"):
        tests.update(re.findall(r"\b(?:func|struct|class|enum|extension) (\w+)", path.read_text()))
    files = [*text_files("Sources", "Tests", "scripts", "docs"), *(ROOT / name for name in ("CLAUDE.md", "README.md", "NOTICES.md"))]
    found = sorted({problem for path in files for problem in problems(path, tests)})
    print("\n".join(found) if found else f"{len(files)} files checked")
    sys.exit(1 if found else 0)


main()
