"""Exercise acceleration preferences in disposable home directories."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


CLI = Path(__file__).resolve().parents[3] / "utils/agents/skills/manage-skills/scripts/manage.py"
SWARM = {"provider": "router", "model": "vendor/model", "effort": "high", "fast": False}
ZERG = {"fast": True, "max_workers": 4}


class AccelerationTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="acceleration test ")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name).resolve()
        self.local = self.home / ".agents/accelerate.json"

    def run_cli(self, save=None, *, home=None, invalid=False):
        home = home or self.home
        env = {"HOME": str(home), "USERPROFILE": str(home)}
        if os.name == "nt":
            env["SystemRoot"] = os.environ["SystemRoot"]
        command = [sys.executable, "-IB", "-X", "utf8", CLI]
        command.extend(["show" if save is None else "configure", "accelerate"])
        result = subprocess.run(command, cwd=home, env=env, timeout=10, capture_output=True,
                                input=save if isinstance(save, str) else json.dumps(save), encoding="utf-8")
        self.assertNotIn("private-token", result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        if invalid:
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "")
            return
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_defaults_are_read_only_until_explicit_save(self):
        expected = {"source": "defaults", "swarm": {}, "zerg": {}}
        self.assertEqual(self.run_cli(), expected)
        self.assertFalse(self.local.parent.exists())
        saved = {"source": str(self.local), "swarm": {}, "zerg": {}}
        self.assertEqual(self.run_cli({"swarm": {}}), saved)
        self.assertTrue(self.local.is_file())

    def test_saved_settings_are_per_machine_and_preserve_unrelated_options(self):
        expected = {"source": str(self.local), "swarm": SWARM, "zerg": ZERG}
        self.assertEqual(self.run_cli({"swarm": SWARM, "zerg": ZERG}), expected)
        self.assertEqual(self.run_cli(), expected)
        other = self.home / "other profile"
        other.mkdir()
        self.assertEqual(self.run_cli(home=other)["source"], "defaults")
        updated = {**expected, "zerg": dict(ZERG, max_workers=2)}
        self.assertEqual(self.run_cli({"zerg": {"max_workers": 2}}), updated)
        self.assertEqual(self.run_cli({"swarm": {}}), {**updated, "swarm": {}})
        self.assertEqual(list(self.local.parent.iterdir()), [self.local])

    def test_equivalent_save_does_not_rewrite_or_touch_file(self):
        self.local.parent.mkdir()
        original = json.dumps({"zerg": ZERG}).encode("utf-8")
        self.local.write_bytes(original)
        os.utime(self.local, (1_600_000_000, 1_600_000_000))
        before = self.local.stat()
        self.run_cli({"swarm": {}, "zerg": dict(reversed(list(ZERG.items())))})
        self.assertEqual(self.local.read_bytes(), original)
        self.assertEqual(self.local.stat().st_mtime_ns, before.st_mtime_ns)

    def test_invalid_saves_keep_previous_settings(self):
        self.run_cli({"swarm": SWARM})
        original = self.local.read_bytes()
        for bad in ("", "null", "[]", '{"swarm": {}, "swarm": {}}',
                    '{"zerg": {"fast": true, "fast": false}}', {"unknown": "private-token"},
                    {"swarm": []}, {"zerg": None}, {"swarm": {"token": "private-token"}},
                    {"swarm": {"model": "x"}}, {"zerg": {"provider": "y"}},
                    {"swarm": dict(SWARM, provider="")}, {"zerg": dict(SWARM, model="bad id")},
                    {"zerg": {"effort": 1}}, {"swarm": {"fast": 1}}, {"zerg": {"max_workers": True}},
                    {"zerg": {"max_workers": 1.5}}, {"zerg": {"max_workers": 0}}):
            with self.subTest(value=bad):
                self.run_cli(bad, invalid=True)
                self.assertEqual(self.local.read_bytes(), original)

    def test_invalid_local_settings_require_explicit_replacement(self):
        self.local.parent.mkdir()
        self.local.write_text('{"token": "private-token"}', encoding="utf-8")
        self.run_cli(invalid=True)
        self.assertIn("private-token", self.local.read_text(encoding="utf-8"))
        self.assertEqual(self.run_cli({"zerg": ZERG})["zerg"], ZERG)

    def test_non_regular_target_is_preserved(self):
        self.local.mkdir(parents=True)
        self.run_cli(invalid=True)
        self.run_cli({"zerg": ZERG}, invalid=True)
        self.assertTrue(self.local.is_dir())

    def test_linked_parent_does_not_redirect_writes(self):
        target = self.home / "elsewhere"
        target.mkdir()
        if os.name == "nt":
            subprocess.run(["cmd.exe", "/d", "/c", "mklink", "/J", self.local.parent, target],
                           check=True, stdout=subprocess.DEVNULL)
        else:
            self.local.parent.symlink_to(target, target_is_directory=True)
        self.run_cli({"zerg": ZERG}, invalid=True)
        self.assertEqual(list(target.iterdir()), [])

    def test_symlink_is_never_followed_or_replaced(self):
        self.local.parent.mkdir()
        target = self.home / "other.json"
        try:
            self.local.symlink_to(target)
        except OSError:
            if os.name == "nt":
                self.skipTest("Windows symlink permission unavailable")
            raise
        self.run_cli({"zerg": ZERG}, invalid=True)
        self.assertFalse(target.exists())
        target.write_bytes(b"{}")
        self.run_cli(invalid=True)
        self.run_cli({"swarm": SWARM}, invalid=True)
        self.assertTrue(self.local.is_symlink())
        self.assertEqual(target.read_bytes(), b"{}")


if __name__ == "__main__":
    unittest.main()
