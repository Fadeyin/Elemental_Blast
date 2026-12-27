"""Run a fixed-seed campaign in disposable, isolated Godot profiles."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--seeds", type=int, default=20)
    parser.add_argument("--first", type=int, default=9102)
    parser.add_argument("--levels", nargs="+", type=int, default=range(1, 51))
    parser.add_argument("--batch", action="store_true", help="Reuse one engine per level, restoring the baseline profile between seeds")
    args = parser.parse_args()
    if args.seeds < 1 or not set(args.levels) <= set(range(1, 51)):
        parser.error("Expected positive trials and levels 1..50")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    sha = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    (out / "sha.txt").write_text(sha)
    failures = 0
    with tempfile.TemporaryDirectory(prefix="eb-campaign-") as tmp:
        project = Path(tmp)
        index = dict(os.environ, GIT_INDEX_FILE=str(out / "snapshot.index"))
        subprocess.run(["git", "read-tree", sha], cwd=ROOT, env=index, check=True)
        subprocess.run(["git", "checkout-index", "--all", "--prefix=" + project.as_posix() + "/"],
                       cwd=ROOT, env=index, check=True)
        engine = [args.godot, "--headless", "--path", str(project)]

        def run(name, cmd, timeout):
            with tempfile.TemporaryDirectory(prefix="eb-profile-") as folder:
                env = dict(os.environ, EB_TEST_PROFILE=Path(folder).as_posix())
                for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "HOME"):
                    env[key] = folder
                log = out / (name + ".log")
                with log.open("wb") as stream:
                    try:
                        rc = subprocess.run(cmd, env=env, cwd=project, stdout=stream,
                                            stderr=subprocess.STDOUT, timeout=timeout).returncode
                    except subprocess.TimeoutExpired:
                        rc = -1
                data = log.read_text(encoding="utf8", errors="replace")
                if rc or re.search("ERROR:|Parse Error:|ObjectDB instances leaked|CrashHandlerException", data):
                    raise RuntimeError(f"{name} exit {rc}, see {log}")
                return data

        settings = project / "project.godot"
        original = settings.read_bytes()
        settings.write_bytes(re.sub(rb"(?ms)^\[(?:autoload|editor_plugins)\]\s*.*?(?=^\[|\Z)", b"", original))
        run("import", engine + ["--import", "res://tools/import.tscn"], 180)
        settings.write_bytes(original)
        with (out / "results.jsonl").open("w", encoding="utf8") as stream:
            if args.batch:
                for level in args.levels:
                    for attempt in range(2):
                        name = f"batch-{level:02}-{attempt}"
                        try:
                            log = run(name, engine + ["--disable-render-loop", "--single-threaded-scene",
                                "--fixed-fps", "30", "-s", "res://tests/campaign_bot.gd",
                                "--", str(level), str(args.first), str(args.seeds)], 30 * args.seeds)
                            break
                        except RuntimeError:
                            failures += 1
                            if attempt or "TEARDOWN_DONE" not in (out / (name + ".log")).read_text(errors="replace"):
                                raise
                            print(name, "FAILED, retrying with original seed range", flush=True)
                    blocks = log.split("BOT_START ")[1:]
                    if len(blocks) != args.seeds:
                        raise ValueError(f"Incomplete battle set for level {level}")
                    for seed, block in enumerate(blocks, args.first):
                        if block.count("TEARDOWN_DONE") != 1:
                            raise ValueError("Missing cleanup marker")
                        result, = re.findall(r"^BOT_RESULT (.+)$", block, re.M)
                        row = json.loads(result)
                        if (row["level"], row["seed"]) != (level, seed):
                            raise ValueError("Unexpected trial ID")
                        (out / f"L{level:02}-{seed}.log").write_text("BOT_START " + block, encoding="utf8")
                        print(json.dumps(row), file=stream, flush=True)
                    print(f"L{level:02} {args.seeds} trials", flush=True)
                return int(bool(failures))
            for seed in range(args.first, args.first + args.seeds):
                for level in args.levels:
                    name = f"L{level:02}-{seed}"
                    start = time.monotonic()
                    try:
                        log = run(name, engine + ["--disable-render-loop", "--fixed-fps", "30", "--quit-after", "10000",
                                                  "-s", "res://tests/campaign_bot.gd", "--",
                                                  str(level), str(seed)], 30)
                        if "TEARDOWN_DONE" not in log:
                            raise ValueError("cleanup incomplete")
                        result, = re.findall(r"^BOT_RESULT (.+)$", log, re.M)
                        row = json.loads(result)
                        if (row["level"], row["seed"]) != (level, seed):
                            raise ValueError("unexpected battle")
                    except (ValueError, RuntimeError, KeyError) as exc:
                        failures += 1
                        row = dict(level=level, seed=seed, outcome="error", error=str(exc))
                    row["seconds"] = round(time.monotonic() - start, 3)
                    print(json.dumps(row), file=stream, flush=True)
                    print(name, row["outcome"], row["seconds"], flush=True)
                    if failures >= 5:
                        raise SystemExit("Five failed runs. Inspect logs before continuing.")
    return int(bool(failures))


if __name__ == "__main__":
    raise SystemExit(main())
