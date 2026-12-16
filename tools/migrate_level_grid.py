"""Audit or migrate the campaign's legacy 7x12 grid declarations."""
import argparse
import json
import re
from pathlib import Path

LEVELS = Path(__file__).resolve().parents[1] / "levels"
LEGACY = (7, 12, 10)
CURRENT = (8, 16, 10)
KEYS = ("cols", "rows", "enemy_rows")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="Update legacy declarations in place")
    args = parser.parse_args()
    changes = []
    report = []
    paths = sorted(LEVELS.glob("level_*.json"))
    if not paths:
        parser.error("No campaign levels found")

    for path in paths:
        original = path.read_bytes()
        data = json.loads(original)
        before = tuple(data.get(key) for key in KEYS)
        if before == CURRENT:
            continue
        if before != LEGACY:
            parser.error(f"{path.stem} has unexpected dimensions {before}")

        updated = original
        for key, old, new in zip(KEYS, LEGACY, CURRENT):
            if old == new:
                continue
            pattern = rb'(?m)^([ \t]*"' + key.encode() + rb'"[ \t]*:[ \t]*)' + str(old).encode() + rb'(?=[ \t]*,)'
            updated, count = re.subn(pattern, lambda match: match[1] + str(new).encode(), updated)
            if count != 1:
                parser.error(f"{path.stem} needs exactly one top-level {key} declaration")
        expected = {**data, **dict(zip(KEYS, CURRENT))}
        if json.loads(updated) != expected:
            parser.error(f"{path.stem} would change gameplay data")

        changes.append((path, updated))
        report.append({"id": path.stem, "before": list(before), "after": list(CURRENT)})

    if args.apply:
        for path, updated in changes:
            path.write_bytes(updated)

    print(json.dumps({"fields": KEYS, "levels": len(paths), "applied": args.apply, "changes": report}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
