"""Compares what an app kept before and after an update, field by field.

Usage: compare.py <Library folder before> <Library folder after>
The newer version may add fields. It may not lose or change one.
"""
import json
import plistlib
import sys
from pathlib import Path

PREFERENCES = "Preferences/com.asheesh8.tradejournal.plist"


def read_check_ins(library: Path) -> dict:
    """Newer versions keep check-ins in a file. Older ones kept them in the app's preferences."""
    file = library / "Application Support/check-ins.json"
    if file.exists():
        return json.loads(file.read_bytes())
    return json.loads(plistlib.loads((library / PREFERENCES).read_bytes())["check-in"])


def read_journal(library: Path) -> dict:
    return json.loads((library / "Application Support/ledger.json").read_bytes())


def count_values(value) -> int:
    if isinstance(value, dict):
        return sum(count_values(child) for child in value.values())
    if isinstance(value, list):
        return sum(count_values(child) for child in value)
    return 1


def find_changes(before, after, path: str) -> list[str]:
    if isinstance(before, dict) and isinstance(after, dict):
        changes = [f"{path}.{key} is gone" for key in before if key not in after]
        for key in before.keys() & after.keys():
            changes += find_changes(before[key], after[key], f"{path}.{key}")
        return changes
    if isinstance(before, list) and isinstance(after, list):
        if len(before) != len(after):
            return [f"{path} had {len(before)} entries and has {len(after)}"]
        changes = []
        for index, (old, new) in enumerate(zip(before, after)):
            changes += find_changes(old, new, f"{path}[{index}]")
        return changes
    return [] if before == after else [f"{path} was {before!r} and is {after!r}"]


def main() -> None:
    before, after = Path(sys.argv[1]), Path(sys.argv[2])
    changes = []
    for name, read in (("check-ins", read_check_ins), ("journal", read_journal)):
        old, new = read(before), read(after)
        print(f"AUDIT upgrade: {count_values(old)} values in {name} compared")
        changes += find_changes(old, new, name)
        if name == "check-ins" and not old.get("signed"):
            changes.append("the older version kept no signed check-in, so nothing was proven")
        if name == "journal" and not old.get("trades"):
            changes.append("the older version kept no trade, so nothing was proven")
    for change in changes:
        print(f"error: {change}")
    sys.exit(1 if changes else 0)


main()
