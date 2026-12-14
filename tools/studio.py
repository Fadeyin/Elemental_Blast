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
    parser.add_argument("--capture", action="store_true", help="Record menu on a graphical desktop (requires FFmpeg)")
    args = parser.parse_args()
    if not args.godot:
        parser.error("Godot not found: pass --godot PATH")
    out = Path(tempfile.mkdtemp(prefix="elemental-m0-"))
    print(out, flush=True)
    env = os.environ.copy()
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

    def run(name, cmd):
        log = out / (name + ".log")
        try:
            with log.open("wb") as f:
                rc = subprocess.run(cmd, cwd=project, env=env, stdout=f,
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
    # Import every asset, but keep editor shutdown separate from game startup.
    # Godot 4.6 on Windows intermittently crashes if it opens the main menu
    # in the editor during --import. The next steps exercise the real scenes.
    # Recovery mode is limited to asset import, never runtime checks.
    run("import", engine + ["--import", "--recovery-mode", "res://tools/import.tscn"])
    imported = project / ".godot" / "imported"
    if not any(imported.glob("*.ctex")):
        results["import"]["ok"] = False
        results["import"]["errors"].append("No imported textures")
    run("startup", engine + ["--quit-after", "120"])
    for scene in ("main_menu", "game_board", "level_editor"):
        run(scene, engine + ["--quit-after", "120", "res://scenes/" + scene + ".tscn"])
    gut = run("gut", engine + ["-s", "addons/gut/gut_cmdln.gd", "-gexit"])
    counts = {key: int(value) for key, value in re.findall(
        r"^(Tests|Passing Tests|Failing Tests)[ \t]+(\d+)", gut, re.M)}
    results["gut"]["counts"] = counts
    if counts.get("Tests", 0) < 58 or counts.get("Passing Tests") != counts["Tests"]:
        results["gut"]["ok"] = False
        print("GUT incomplete or failing:", counts)
    if args.capture:
        movie = out / "menu.avi"
        run("capture", [args.godot, "--path", str(project), "--write-movie", str(movie),
                        "--fixed-fps", "30", "--quit-after", "120", "res://scenes/main_menu.tscn"])
        run("frame", ["ffmpeg", "-i", str(movie), "-ss", "2", "-frames:v", "1", str(out / "menu.png")])
        results["frame"]["ok"] &= (out / "menu.png").is_file()
    snapshot.cleanup()
    passed = version.startswith("4.6.") and all(r["ok"] for r in results.values())
    report = dict(sha=sha, dirty=dirty, version=version, required="4.6.x", passed=passed, checks=results)
    (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf8")
    print("PASS" if passed else "BLOCKED: inspect report.json and logs; requires Godot 4.6.x")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
