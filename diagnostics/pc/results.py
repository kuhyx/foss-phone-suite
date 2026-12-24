#!/usr/bin/env python3
"""Collects what the diagnostics app found on the phone, and tells what failed and why.

    results.py            fetch new runs, then tell the newest outcome of every check
    results.py pull       only fetch (diagnostics-results.timer does this every 15 minutes)
    results.py show       only tell, without asking the phone
    results.py history    fetch new runs, then tell every run, newest first

    --serial NAME         ask this device (as in `adb devices`); emulators are asked only this way

The app has no network permission. It leaves one JSON file per run in its own folder on the
phone, and this script copies the new ones over adb to ~/.local/state/diagnostics/SERIAL/.
Nothing on the phone changes. Runs made while the phone is away come with the next fetch.
"""

import argparse
import json
import os
import socket
import subprocess
import sys
from collections import Counter
from datetime import datetime
from pathlib import Path

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "diagnostics"
RECORDS = "/sdcard/Android/data/com.kuhy.diagnostics/files/records"
SECONDS = 60  # the link to a phone far away can hang for minutes
WORDS = ("failed", "untested", "absent", "passed")  # Outcome in lib/src/check.dart
SHOWN = 160  # characters of raw measurements


def adb_runs() -> bool:
    """A server started from the timer would end with it, under everyone else's hands."""
    port = int(os.environ.get("ANDROID_ADB_SERVER_PORT", "5037"))
    try:
        socket.create_connection(("127.0.0.1", port), 2).close()
    except OSError:
        return False
    return True


def adb(*command: str) -> str:
    done = subprocess.run(["adb", *command], capture_output=True, text=True, timeout=SECONDS, check=False)
    if done.returncode:
        raise OSError((done.stderr or done.stdout).strip())
    return done.stdout


def devices() -> list[str]:
    lines = [line.split() for line in adb("devices").splitlines()[1:]]
    return [line[0] for line in lines if len(line) > 1 and line[1] == "device" and not line[0].startswith("emulator-")]


def fetch(device: str) -> None:
    serial = adb("-s", device, "shell", "getprop ro.serialno").strip()
    try:
        names = adb("-s", device, "shell", f"ls {RECORDS}").split()
    except OSError as e:
        if "No such file" in str(e):
            return  # never ran there
        raise
    folder = STATE / serial
    for name in names:
        target = folder / Path(name).name
        if not name.endswith(".json") or target.exists():
            continue
        folder.mkdir(parents=True, exist_ok=True)
        part = target.with_suffix(".part")
        adb("-s", device, "pull", f"{RECORDS}/{name}", str(part))
        part.rename(target)
        print(f"{serial}: {name}")


def pull(serial: str | None) -> None:
    if not adb_runs():
        print("No adb server, so no phone to ask.", file=sys.stderr)
        return
    for device in [serial] if serial else devices():
        try:
            fetch(device)
        except (OSError, subprocess.TimeoutExpired) as e:
            print(f"{device}: {e}. The next fetch tries again.", file=sys.stderr)


def runs(folder: Path) -> list[dict]:
    """Every run of one phone, newest first."""
    found = []
    for path in sorted(folder.glob("*.json"), reverse=True):
        try:
            found.append(json.loads(path.read_text()))
        except ValueError as e:
            print(f"Cannot read {path}: {e}", file=sys.stderr)
    return found


def tell(run: dict, check: dict) -> None:
    at = datetime.fromisoformat(run["at"]).astimezone().strftime("%Y-%m-%d %H:%M")
    word = "FAILED" if check["outcome"] == "failed" else check["outcome"]
    print(f"  {word:<9} {check['title']}  ({at}, app {run['app']})")
    if check["why"]:
        print(f"            {check['why']}")
    for what, values in check.get("measured", {}).items():
        text = json.dumps(values, ensure_ascii=False)
        print(f"            {what}: {text if len(text) <= SHOWN else text[:SHOWN] + ' …'}")


def tally(checks: list[dict]) -> str:
    counts = Counter(check["outcome"] for check in checks)
    return ", ".join(f"{counts[word]} {word}" for word in WORDS if counts[word])


def show(history: bool) -> None:
    folders = sorted(path for path in STATE.glob("*") if path.is_dir())
    if not folders:
        print("No runs yet. The app keeps them from version 0.0.8 on.")
    for folder in folders:
        found = runs(folder)
        if not found:
            continue
        newest = found[0]
        print(f"{newest['phone']}, Android {newest['android']} ({newest['patch']})  {folder}")
        if history:
            for run in found:
                print(f" {tally(run['checks'])}")
                for check in run["checks"]:
                    if check["outcome"] != "passed":
                        tell(run, check)
            continue
        last = {}
        for run in found:
            for check in run["checks"]:
                name = check["check"]
                if name not in last or last[name][1]["why"] == "Skipped":  # says nothing about the part
                    last[name] = (run, check)
        print(f" {tally([check for _, check in last.values()])}")
        for outcome in WORDS[:-1]:
            for run, check in last.values():
                if check["outcome"] == outcome:
                    tell(run, check)


def main(arguments: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("what", nargs="?", choices=("pull", "show", "history"))
    parser.add_argument("--serial")
    asked = parser.parse_args(arguments)
    if asked.what != "show":
        pull(asked.serial)
    if asked.what != "pull":
        show(asked.what == "history")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
