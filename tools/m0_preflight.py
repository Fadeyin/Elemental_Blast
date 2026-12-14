"""Run M0 checks in a disposable checkout. Set GODOT to the Godot 4.6 binary."""
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
logs = Path(tempfile.mkdtemp(prefix="elemental-m0-"))
print("Logs", logs, flush=True)
godot = os.environ.get("GODOT", "godot")
version = subprocess.check_output([godot, "--version"], text=True).strip()
if not re.match(r"^4\.6\.", version):
    sys.exit(f"Expected Godot 4.6.x, got {version}")
print(version)
failed = []
checks = {
    "import": ["--import"],
    "startup": ["--quit-after", "120"],
    **{scene: ["--quit-after", "120", f"res://scenes/{scene}.tscn"]
       for scene in ("main_menu", "game_board", "level_editor")},
    "gut": ["-s", "res://addons/gut/gut_cmdln.gd", "-gexit"],
}
for name, args in checks.items():
    path = logs / (name + ".log")
    with path.open("wb") as stream:
        try:
            code = subprocess.run(
                [godot, "--headless", "--path", str(root), *args],
                cwd=root, timeout=300 if name in ("import", "gut") else 60,
                stdout=stream, stderr=subprocess.STDOUT,
            ).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"
    output = re.sub(r"\x1b\[[0-9;]*m", "", path.read_text(encoding="utf8", errors="replace"))
    errors = re.findall(r"^\s*(?:SCRIPT )?ERROR:.*", output, re.M)
    for error in errors[:5]:
        print(error.strip().encode("ascii", "backslashreplace").decode())
    if code or errors or (name == "gut" and not re.search(r"^Tests\s+[1-9]", output, re.M)):
        failed.append(name)
    print(name, "exit", code, "errors", len(errors), flush=True)
sys.exit(int(bool(failed)))
