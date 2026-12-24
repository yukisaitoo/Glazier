#!/usr/bin/python3 -I
"""Tell how the installed app has been doing in everyday use, from what it wrote to the log by itself.

It builds nothing, starts nothing and shows nothing. It reads the app's lines from macOS's log, crash reports and the
times this Mac slept, and keeps the lines in build/field, one file a day, because macOS drops them after a day or two.
Lines of the test copy are left out. Window titles are cut from what is kept and printed.

Usage: scripts/report.py [--since 24h] [--lines]
  --since   how far back to report: a number and m, h or d. Default 24h.
  --lines   also print every line reported on.
"""
import argparse
import collections
import datetime
import json
import pathlib
import re
import statistics
import subprocess
import sys

SUBSYSTEM = "com.yukisaitoo.Glazier"
FIELD = pathlib.Path(__file__).resolve().parent.parent / "build" / "field"
MOST_DAYS, MOST_BYTES = 30, 20_000_000
# A window that resizes in steps, as a terminal does, ends this close to the frame it was asked for.
CLOSE = 20


def parse_time(text):
    return datetime.datetime.strptime(text, "%Y-%m-%d %H:%M:%S.%f%z")


def without_titles(text):
    """Cuts from a title to the last bracket, since a title can hold brackets itself, and keeps the error's number."""
    if "title:" not in text:
        return text
    code = re.search(r"Code=-?\d+", text)
    return re.sub(r"title:.*\)", "title cut)", text, flags=re.S) + (f" {code.group()}" if code else "")


def kept_lines():
    lines = []
    for path in sorted(FIELD.glob("*.ndjson")):
        lines += [json.loads(line) for line in path.read_text().splitlines() if line]
    return lines


def logged_lines(start):
    """The app's lines of the levels macOS keeps on disk, from `start` on."""
    command = ["/usr/bin/log", "show", "--style", "ndjson", "--predicate", f'subsystem == "{SUBSYSTEM}"']
    # With its zone: without one, log reads the time in the zone the Mac is in now.
    command += ["--start", start.strftime("%Y-%m-%d %H:%M:%S%z")]
    done = subprocess.run(command, capture_output=True, text=True)
    if done.returncode:
        sys.exit(f"log show failed: {done.stderr.strip()}")
    lines = []
    for raw in done.stdout.splitlines():
        entry = json.loads(raw)
        if entry.get("messageType") not in ("Default", "Error", "Fault") or "/build/test/" in entry.get("processImagePath", ""):
            continue
        lines.append({
            "time": entry["timestamp"], "process": entry["processID"], "level": entry["messageType"],
            "category": entry.get("category", ""), "text": without_titles(entry["eventMessage"])})
    return lines


def identity(line):
    return line["time"], line["process"], line["text"]


def harvest(now):
    """Adds what is new in the log to build/field. Returns every kept line, and whether lines were lost in between."""
    kept = kept_lines()
    last = max(kept, key=lambda line: parse_time(line["time"]), default=None)
    start = parse_time(last["time"]) - datetime.timedelta(seconds=1) if last else now - datetime.timedelta(days=7)
    logged = logged_lines(start)
    known = {identity(line) for line in kept}
    has_gap = last is not None and identity(last) not in {identity(line) for line in logged}
    new = [line for line in logged if identity(line) not in known]
    FIELD.mkdir(parents=True, exist_ok=True)
    for line in new:
        with open(FIELD / f"{line['time'][:10]}.ndjson", "a") as file:
            file.write(json.dumps(line, ensure_ascii=False) + "\n")
    prune(now)
    return sorted(kept + new, key=lambda line: parse_time(line["time"])), has_gap


def prune(now):
    files = sorted(FIELD.glob("*.ndjson"))
    oldest = (now - datetime.timedelta(days=MOST_DAYS)).strftime("%Y-%m-%d")
    while files and (files[0].stem < oldest or sum(file.stat().st_size for file in files) > MOST_BYTES):
        files.pop(0).unlink()


def asleep(since):
    """The spans in which this Mac slept or was awake without the user, a second wider on each side."""
    text = subprocess.run(["/usr/bin/pmset", "-g", "log"], capture_output=True, text=True).stdout
    spans, began = [], None
    for found in re.finditer(r"^(\S+ \S+ \S+) (Sleep|DarkWake|Wake) +\t(.*)$", text, re.M):
        time = datetime.datetime.strptime(found[1], "%Y-%m-%d %H:%M:%S %z")
        if found[2] == "Wake":
            if began and time > since:
                spans.append((began, time + datetime.timedelta(seconds=1)))
            began = None
        elif began is None:
            began = time - datetime.timedelta(seconds=1)
    return spans


def crashes(since):
    """Those of the installed app. macOS hides the folder names of a program that runs from a home folder, so the test copy
    cannot be told by its path. Only /Applications is written out."""
    for path in sorted((pathlib.Path.home() / "Library/Logs/DiagnosticReports").glob("Glazier*.ips")):
        header, _, body = path.read_text(errors="replace").partition("\n")
        header = json.loads(header)
        if header.get("bundleID") == SUBSYSTEM and re.search(r'"procPath"\s*:\s*"/Applications/', body.replace("\\/", "/")):
            # A crash report has a space before the zone, and the log has none.
            if datetime.datetime.strptime(header["timestamp"], "%Y-%m-%d %H:%M:%S.%f %z") > since:
                yield path


def times(values):
    values = sorted(value for value in values if value is not None)
    if not values:
        return "no times"
    return f"median {statistics.median(values):.0f} ms, slowest tenth from {values[int(len(values) * 0.9)]} ms, slowest {values[-1]} ms"


def counts(values):
    return ", ".join(f"{count} {value}" for value, count in collections.Counter(values).most_common())


def is_close(one, other):
    return all(abs(a - b) <= CLOSE for a, b in zip(one, other))


def report_switcher(found):
    print(f"  ended: {counts(o['ended'] for o in found)}")
    shown = [o for o in found if "shownAfter" in o]
    print(f"  from the key to the panel: {times(o['shownAfter'] for o in shown)}")
    short = [o for o in shown if o["missingPictures"]]
    print(f"  shown before every picture had landed: {len(short)} of {len(shown)}")
    lost = [o for o in found if o.get("focused") is False]
    told = [o for o in found if "focused" in o]
    print(f"  the picked window did not have the focus: {len(lost)} of {len(told)}" + (f" ({counts(o.get('app') for o in lost)})" if lost else ""))


def report_snap(found):
    print(f"  ended: {counts(o['ended'] for o in found)}. By {counts(o['trigger'] for o in found)}")
    print(f"  time: {times(o['took'] for o in found)}")
    placed = [o for o in found if "reached" in o]
    other = [o for o in placed if not o["fixedSize"] and not is_close(o["reached"], o["asked"])]
    print(f"  took another frame than asked: {len(other)} of {len(placed)}" + (f" ({counts(o.get('app') for o in other)})" if other else ""))
    moved = [o for o in placed if "later" in o and not is_close(o["later"], o["reached"])]
    print(f"  elsewhere a moment later: {len(moved)}" + (f" ({counts(o.get('app') for o in moved)})" if moved else ""))
    failed = [o for o in found if o["ended"] in ("noAnswer", "refused", "notSnappable", "notTracked", "noWindow")]
    if failed:
        print(f"  could not be made: {counts((o.get('app'), o['ended']) for o in failed)}")


def report_space(found):
    for way in ("step", "jump"):
        ways = [o for o in found if o["way"] == way]
        if ways:
            print(f"  {way}: {counts(o['ended'] for o in ways)}. Landed: {times(o.get('took') for o in ways if o['ended'] == 'landed')}")


def report_dock(found):
    print(f"  ended: {counts(o['ended'] for o in found)}")
    shown = [o for o in found if o["ended"] == "shown"]
    print(f"  from the Dock's word to the preview: {times(o['shownAfter'] for o in shown)}")
    print(f"  shown before every picture had landed: {sum(1 for o in shown if o['missingPictures'])} of {len(shown)}")


def report_tap(found):
    for o in found:
        print(f"  macOS switched the {o['name']} tap off {o['times']} times, {'for being slow' if o['byTimeout'] else 'on user input'}")


def report_stall(found):
    print(f"  the main thread was busy for 100 ms or more {sum(o['times'] for o in found)} times, at worst {max(o['longest'] for o in found)} ms")


REPORTS = {
    "switcher": report_switcher, "snap": report_snap, "space": report_space, "dock": report_dock, "tap": report_tap,
    "stall": report_stall}


def report_faults(faults):
    """What window tracking had wrong: lines of RescanAudit in Sources/WindowTracking."""
    # A check that finds many writes out a few and then how many more there were.
    more = [re.search(r"rescan fault more=(\d+)", line["text"]) for line in faults]
    untold = sum(int(found[1]) for found in more if found)
    kinds = counts(re.search(r"rescan fault (\w+)", line["text"])[1] for line, found in zip(faults, more) if not found)
    total = more.count(None) + untold
    print(f"\nWindow tracking was wrong {total} times: {kinds}" + (f", {untold} more of kinds not logged" if untold else ""))
    for line in faults[-20:]:
        print(f"  {line['time'][:19]} {line['text'].split('rescan fault ')[1]}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--since", default="24h")
    parser.add_argument("--lines", action="store_true")
    options = parser.parse_args()
    span = re.fullmatch(r"(\d+)([mhd])", options.since)
    if not span:
        parser.error("--since takes a number and m, h or d, such as 24h")
    now = datetime.datetime.now().astimezone()
    since = now - datetime.timedelta(**{{"m": "minutes", "h": "hours", "d": "days"}[span[2]]: int(span[1])})
    lines, has_gap = harvest(now)
    lines = [line for line in lines if parse_time(line["time"]) > since]
    print(f"Glazier since {since:%Y-%m-%d %H:%M}: {len(lines)} lines" + (f", the first from {lines[0]['time'][:16]}" if lines else ""))
    if has_gap:
        print("macOS had already dropped lines written after the last report: some are missing.")

    outcomes = collections.defaultdict(list)
    for line in lines:
        if line["category"] == "outcomes":
            for kind, outcome in json.loads(line["text"]).items():
                outcomes[kind].append(outcome)
    for kind, found in outcomes.items():
        print(f"\n{kind}: {len(found)}")
        if kind in REPORTS:
            REPORTS[kind](found)

    faults = [line for line in lines if "rescan fault " in line["text"]]
    if faults:
        report_faults(faults)

    spans = asleep(since)
    others = collections.defaultdict(list)
    for line in lines:
        if line["category"] != "outcomes" and line not in faults:
            time = parse_time(line["time"])
            is_asleep = any(began <= time <= ended for began, ended in spans)
            others[(line["level"], line["category"], re.sub(r"(?<!Code=)(?<!Code=-)\b\d+", "#", line["text"])[:200])].append(is_asleep)
    if others:
        print("\nWarnings and errors, alike ones together:")
    for (level, category, text), sleeps in sorted(others.items(), key=lambda item: -len(item[1])):
        note = f", {sum(sleeps)} while the Mac slept or was awake by itself" if any(sleeps) else ""
        print(f"  {len(sleeps)} x {'warning' if level == 'Default' else level.lower()} in {category}{note}: {text}")

    for path in crashes(since):
        print(f"\nCrash: {path}")
    if options.lines:
        print()
        for line in lines:
            print(line["time"][:23], line["category"], line["text"])


main()
