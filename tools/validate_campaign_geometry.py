"""Audit campaign geometry and coordinate-only fixes against the M1.2 commit."""
import argparse
import json
import subprocess
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def xy(item):
    return item["x"], item["y"]


def geometry(data):
    if tuple(data[key] for key in ("cols", "rows", "enemy_rows")) != (8, 16, 10):
        raise ValueError("Expected 8x16 board and 8x10 enemy area")
    blocked = {xy(item) for item in data.get("obstacles", [])}
    starts = [xy(item) for item in data.get("start_monsters", [])]
    waves = {xy(item) for item in data.get("scheduled_spawns", [])}
    boss = set()
    for unit in data.get("boss_units", []):
        x, y, w, h = (unit[key] for key in ("anchor_x", "anchor_y", "width", "height"))
        if w < 1 or h < 1:
            raise ValueError("Invalid boss footprint")
        cells = {(i, j) for i in range(x, x + w) for j in range(y, y + h)}
        if (boss | blocked | set(starts) | waves) & cells:
            raise ValueError("Overlapping boss footprint")
        boss.update(cells)
    if any(not (type(x) is int and type(y) is int and 0 <= x < 8 and 0 <= y < 10)
           for x, y in blocked | set(starts) | waves | boss):
        raise ValueError("Object outside enemy area")
    if len(starts) != len(set(starts)):
        raise ValueError("Duplicate starting enemy")
    return blocked, starts, waves, boss


def audit(before, after):
    blocked, starts, waves, boss = geometry(before)
    new_blocked, new_starts, new_waves, new_boss = geometry(after)
    occupied = blocked | set(starts) | waves | boss
    candidates = {
        (x, y): [(nx, y) for nx in (x - 1, x + 1)
                 if 0 <= nx < 8 and (nx, y) not in occupied]
        for x, y in starts if (x, y) in blocked
    }
    claims = Counter(cell for choices in candidates.values() for cell in choices)
    expected = json.loads(json.dumps(before))
    fixed, pending = [], []
    for old, new, enemy in zip(starts, new_starts, expected.get("start_monsters", [])):
        if old == new:
            if old in candidates:
                pending.append({"cell": old, "hp": enemy["hp"], "same_row_neighbors": candidates[old],
                                "edge": old[0] in (0, 7)})
            continue
        if (old not in candidates or old[0] in (0, 7) or candidates[old] != [new]
                or claims[new] != 1 or new in new_blocked | new_waves | new_boss):
            raise ValueError(f"Unjustified relocation {old} -> {new}")
        enemy.update(x=new[0], y=new[1])
        fixed.append({"from": old, "to": new, "hp": enemy["hp"]})
    if expected != after:
        raise ValueError("Fields other than approved coordinates changed")
    return {"fixes": fixed, "pending": pending, "wave_obstacles": sorted(new_waves & new_blocked)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", default="035f1bafb268048beece3543d64dc01645f76b4c")
    parser.add_argument("--require-clear", action="store_true", help="Exit 1 for unresolved overlaps")
    args = parser.parse_args()
    paths = sorted((ROOT / "levels").glob("level_*.json"))
    if [p.name for p in paths] != [f"level_{i:03d}.json" for i in range(1, 51)]:
        parser.error("Expected exactly the 50 campaign maps")
    results = {}
    for path in paths:
        try:
            before = json.loads(subprocess.check_output(
                ["git", "show", f"{args.baseline}:levels/{path.name}"], cwd=ROOT))
            results[path.stem] = audit(before, json.loads(path.read_bytes()))
        except (ValueError, KeyError) as exc:
            parser.error(f"{path.name}: {exc}")
    fixed = sum(len(row["fixes"]) for row in results.values())
    pending = sum(len(row["pending"]) + len(row["wave_obstacles"]) for row in results.values())
    print(json.dumps({"levels": len(paths), "fixed": fixed, "unresolved": pending,
                      "results": results}, indent=2))
    return int(args.require_clear and pending > 0)


if __name__ == "__main__":
    raise SystemExit(main())
