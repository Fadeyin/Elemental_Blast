"""Local, check of committed HEAD in a temporary copy."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4"))
    parser.add_argument("--capture", action="store_true", help="Record the level playthrough on a graphical desktop (requires FFmpeg)")
    args = parser.parse_args()
    if not args.godot:
        parser.error("Godot not found: pass --godot PATH")
    out = Path(tempfile.mkdtemp(prefix="elemental-m0-"))
    print(out, flush=True)
    env = os.environ.copy()
    env.pop("EB_REPLAY", None)
    for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        env[key] = str(out / key)
        (out / key).mkdir(exist_ok=True)
    results = {}
    sha = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    dirty = bool(subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT))

    if dirty:
        print("NOTE: working changes excluded; checking committed HEAD only.")
    snapshot = tempfile.TemporaryDirectory(prefix="eb-snapshot-")
    project = Path(snapshot.name)
    index_env = dict(os.environ, GIT_INDEX_FILE=str(out / "snapshot.index"))
    subprocess.run(["git", "read-tree", sha], cwd=ROOT, env=index_env, check=True)
    subprocess.run(["git", "checkout-index", "--all", "--prefix=" + project.as_posix() + "/"],
                   cwd=ROOT, env=index_env, check=True)

    def run(name, cmd, profile=env):
        log = out / (name + ".log")
        try:
            with log.open("wb") as f:
                rc = subprocess.run(cmd, cwd=project, env=profile, stdout=f,
                                    stderr=subprocess.STDOUT, timeout=180).returncode
        except (OSError, subprocess.TimeoutExpired) as exc:
            with log.open("ab") as f:
                f.write(str(exc).encode())
            rc = -1
        data = log.read_text(encoding="utf8", errors="replace")
        errors = re.findall(r"^.*(?:ERROR:|Parse Error:|Failed to load script|ObjectDB instances leaked|CrashHandlerException).*", data, re.M)
        ok = not rc and not errors
        results[name] = {"ok": ok, "exit": rc, "errors": errors[:5]}
        print(name, "OK" if ok else "FAIL", flush=True)
        return data

    version = run("version", [args.godot, "--version"]).strip()
    engine = [args.godot, "--headless", "--path", str(project)]
    # Godot 4.6 can crash while unloading the editor after importing assets.
    # Only the disposable asset pass omits game singletons and editor docks.
    # Restore the exact committed settings before launching any gameplay.
    settings = project / "project.godot"
    original = settings.read_bytes()
    try:
        assets = re.sub(rb"(?ms)^\[(?:autoload|editor_plugins)\]\s*.*?(?=^\[|\Z)", b"", original)
        settings.write_bytes(assets)
        run("import", engine + ["--import", "res://tools/import.tscn"])
    finally:
        settings.write_bytes(original)
    results["import"]["mode"] = "assets_only"
    imported = project / ".godot" / "imported"
    results["import"]["textures"] = len(list(imported.glob("*.ctex")))
    if not results["import"]["textures"]:
        results["import"]["ok"] = False
        results["import"]["errors"].append("No imported textures")
    run("startup", engine + ["--quit-after", "120"])
    for scene in ("main_menu", "game_board", "level_editor"):
        run(scene, engine + ["--quit-after", "120", "res://scenes/" + scene + ".tscn"])
    gut = run("gut", engine + ["-s", "addons/gut/gut_cmdln.gd", "-gexit"])
    counts = {key: int(value) for key, value in re.findall(
        r"^(Tests|Passing Tests|Failing Tests)[ \t]+(\d+)", gut, re.M)}
    results["gut"]["counts"] = counts
    if counts.get("Tests", 0) < 75 or counts.get("Passing Tests") != counts["Tests"]:
        results["gut"]["ok"] = False
        print("GUT incomplete or failing:", counts)
    # GUT writes progress too. Never reuse its profile for the campaign test.
    home = out / "campaign"
    home.mkdir()
    campaign = dict(env, EB_TEST_PROFILE=home.as_posix())
    for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "HOME"):
        campaign[key] = str(home)
    preview = out / "editor-test"
    preview.mkdir()
    isolated = dict(env, EB_TEST_PROFILE=preview.as_posix())
    for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "HOME"):
        isolated[key] = str(preview)
    editor_log = run("editor_replay", engine + ["--fixed-fps", "30", "--quit-after", "500",
                     "-s", "res://tests/editor_replay.gd"], isolated)
    if "EDITOR_REPLAY_PASS " not in editor_log:
        results["editor_replay"]["ok"] = False
        results["editor_replay"]["errors"].append("Editor retry or profile restoration failed")
    movie = out / "level_001.avi"
    player = [args.godot, "--path", str(project)]
    player += ["--write-movie", str(movie)] if args.capture else ["--headless"]
    trace = run("level_001", player + ["--fixed-fps", "30", "--quit-after", "1200",
                                      "-s", "res://tests/play_level.gd"], campaign)
    check = results["level_001"]
    markers = re.findall(r"^LEVEL_PASS (.+)$", trace, re.M)
    if len(markers) != 1:
        check["ok"] = False
        check["errors"].append("Level 1 did not finish with verified progress")
    else:
        check["playthrough"] = json.loads(markers[0])
    if args.capture and check["ok"]:
        victory = check["playthrough"]["victory_frame"] / 30 - 0.4
        for name, timestamp in (("menu", 1.5), ("victory", victory)):
            frame = out / (name + ".png")
            run(name + "_frame", ["ffmpeg", "-i", str(movie), "-ss", str(timestamp),
                                  "-frames:v", "1", str(frame)])
            results[name + "_frame"]["ok"] &= frame.is_file()
    # Separate battle profiles prevent rewards and tutorials leaking between maps.
    for level in range(2, 11):
        name = f"bot_{level:03d}"
        home = out / name
        home.mkdir()
        profile = dict(env, EB_TEST_PROFILE=home.as_posix())
        for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "HOME"):
            profile[key] = str(home)
        seed = 9102
        log = run(name, engine + ["--fixed-fps", "30", "--quit-after", "10000",
                                  "-s", "res://tests/campaign_bot.gd", "--", str(level), str(seed)], profile)
        lines = re.findall(r"^BOT_RESULT (.+)$", log, re.M)
        check = results[name]
        if len(lines) != 1 or "TEARDOWN_DONE" not in log:
            check["ok"] = False
            check["errors"].append("Missing cleanup marker or invalid battle result count")
            continue
        try:
            battle = json.loads(lines[0])
            moves = battle["moves"]
            outcome = battle["outcome"]
            valid = (battle["level"] == level and battle["seed"] == seed and battle["targets"] > 0
                     and moves and len(moves) <= battle["budget"] and (
                         (outcome == "win" and moves[-1][2] == 0 and moves[-1][3] > 0)
                         or (outcome == "loss" and moves[-1][3] == 0)
                         or (outcome == "budget" and len(moves) == battle["budget"])))
        except (KeyError, IndexError, TypeError, ValueError):
            check["ok"] = False
            check["errors"].append("Malformed battle result")
            continue
        check["battle"] = battle
        if not valid:
            check["ok"] = False
            check["errors"].append("Invalid battle result")
    # Replay recorded clicks, not a second pass of the bot planner.
    source = results["bot_006"]
    if source["ok"]:
        original = source["battle"]
        replay = out / "L06-replay.json"
        replay.write_text(json.dumps(original), encoding="utf8")
        home = out / "replay-profile"
        home.mkdir()
        profile = dict(env, EB_TEST_PROFILE=home.as_posix(), EB_REPLAY=str(replay))
        for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "HOME"):
            profile[key] = str(home)
        trace = run("replay_006", engine + ["--fixed-fps", "30", "--quit-after", "10000",
                    "-s", "res://tests/campaign_bot.gd", "--", "6", str(original["seed"])], profile)
        check = results["replay_006"]
        try:
            line, = re.findall(r"^BOT_RESULT (.+)$", trace, re.M)
            repeated = json.loads(line)
            check["same"] = all(original[k] == repeated[k] for k in
                                ("seed", "level", "targets", "moves", "boards", "outcome"))
            check["states"] = len(original["boards"])
            check["ok"] &= (check["same"] and original["chip_vfx"] and not repeated["chip_vfx"]
                            and "TEARDOWN_DONE" in trace and check["states"] == len(original["moves"]) + 1)
        except (KeyError, TypeError, ValueError):
            check["ok"] = False
        if not check["ok"]:
            check["errors"].append("Replay failed or board changed with chip effects disabled")
    run("drafts", [sys.executable, str(project / "tests/test_drafts.py")])
    snapshot.cleanup()
    passed = version.startswith("4.6.") and all(r["ok"] for r in results.values())
    report = dict(sha=sha, dirty=dirty, version=version, required="4.6.x", passed=passed, checks=results)
    (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf8")
    print("PASS" if passed else "BLOCKED: inspect report.json and logs; requires Godot 4.6.x")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
