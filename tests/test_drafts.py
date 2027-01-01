"""Check two generator runs in a disposable copy of the campaign."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


def checksums(folder):
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in folder.glob("*.json")}


class DraftTest(unittest.TestCase):
    def test_generator_keeps_campaign_and_previous_drafts(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            campaign = root / "levels"
            shutil.copytree(ROOT / "levels", campaign)
            generator = root / "tools/generate_campaign_levels.py"
            generator.parent.mkdir()
            shutil.copyfile(ROOT / "tools" / generator.name, generator)
            original = checksums(campaign)
            self.assertGreaterEqual(len(original), 50)
            previous = {}
            for _ in range(2):
                result = subprocess.run([sys.executable, str(generator)], cwd=campaign,
                                        check=True, capture_output=True, text=True, encoding="utf8")
                output = Path(result.stdout.splitlines()[0]).resolve()
                self.assertEqual(output.parent, (root / "drafts").resolve())
                self.assertNotIn(output, previous)
                self.assertEqual(checksums(campaign), original)
                for path, saved in previous.items():
                    self.assertEqual(checksums(path), saved)
                for n in range(1, 51):
                    level = output / f"level_{n:03d}.json"
                    self.assertIsInstance(json.loads(level.read_text(encoding="utf8")), dict)
                previous[output] = checksums(output)


if __name__ == "__main__":
    unittest.main()
