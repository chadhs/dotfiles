"""Exercise council selection with disposable profiles and no provider access."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


COUNCIL = Path(__file__).resolve().parents[3] / "utils/agents/skills/council"
AUTO = {"mode": "auto"}
FIRST = dict(provider="router", vendor="one", model="one/model-a", effort="high")
SECOND = dict(provider="router", vendor="two", model="two/model-b")
PAIR = {"reviewers": [FIRST, SECOND]}


class CouncilRosterTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="council test ")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name).resolve()
        self.local = self.home / ".agents/council.json"

    def roster(self, *args, home=None, data=None, invalid=False):
        home = home or self.home
        env = {"HOME": str(home), "USERPROFILE": str(home)}
        if os.name == "nt":
            env["SystemRoot"] = os.environ["SystemRoot"]
        result = subprocess.run(
            [sys.executable, "-IB", "-X", "utf8", COUNCIL / "scripts/roster.py", *args],
            env=env, cwd=home, input=json.dumps(data) if data is not None else "",
            capture_output=True, encoding="utf-8", timeout=10,
        )
        if invalid:
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "")
            self.assertNotIn("private@example.invalid", result.stderr)
            self.assertNotIn("Traceback", result.stderr)
            return
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_default_preview_is_read_only(self):
        self.assertEqual(self.roster(), {"source": "defaults", **AUTO})
        self.assertFalse(self.local.parent.exists())

    def test_init_never_overwrites_an_existing_roster(self):
        self.assertEqual(self.roster("--init"), {"source": str(self.local), **AUTO})
        self.assertEqual(json.loads(self.local.read_text(encoding="utf-8")), AUTO)
        self.roster("--save", data=PAIR)
        self.roster("--init", invalid=True)
        self.assertEqual(self.roster(), {"source": str(self.local), **PAIR})

    def test_save_auto_creates_file_and_switches_back_from_pinned(self):
        self.assertEqual(self.roster("--save", data=AUTO), {"source": str(self.local), **AUTO})
        self.assertTrue(self.local.is_file())
        self.assertEqual(self.roster("--save", data=PAIR), {"source": str(self.local), **PAIR})
        self.assertEqual(self.roster("--save", data=AUTO), {"source": str(self.local), **AUTO})
        self.assertEqual(json.loads(self.local.read_text(encoding="utf-8")), AUTO)

    def test_saving_identical_settings_preserves_file_and_directory(self):
        self.local.parent.mkdir()
        original = json.dumps(PAIR, sort_keys=True).encode("utf-8-sig")
        self.local.write_bytes(original)
        paths = (self.local, self.local.parent)
        for path in paths:
            os.utime(path, (946684800, 946684800))
        before = [path.stat().st_mtime_ns for path in paths]
        self.assertEqual(self.roster("--save", data=PAIR), {"source": str(self.local), **PAIR})
        self.assertEqual(self.local.read_bytes(), original)
        self.assertEqual([path.stat().st_mtime_ns for path in paths], before)

    def test_only_explicit_valid_save_repairs_a_malformed_file(self):
        self.local.parent.mkdir()
        for original in (b'{"private@example.invalid":', b'private@example.invalid\xff'):
            with self.subTest(original=original):
                self.local.write_bytes(original)
                self.roster(invalid=True)
                self.roster("--init", invalid=True)
                self.roster("--save", data={"reviewers": []}, invalid=True)
                self.assertEqual(self.local.read_bytes(), original)
                self.assertEqual(self.roster("--save", data=PAIR), {"source": str(self.local), **PAIR})

    def test_save_refuses_a_directory(self):
        self.local.mkdir(parents=True)
        self.roster("--save", data=PAIR, invalid=True)
        self.assertTrue(self.local.is_dir())

    @unittest.skipUnless(os.name == "posix", "requires POSIX read permissions")
    def test_unreadable_file_is_not_overwritten(self):
        self.local.parent.mkdir()
        original = b"private@example.invalid"
        self.local.write_bytes(original)
        self.local.chmod(0)
        try:
            if os.access(self.local, os.R_OK):
                self.skipTest("current user can read files without permission bits")
            self.roster(invalid=True)
            self.roster("--save", data=PAIR, invalid=True)
        finally:
            self.local.chmod(0o600)
        self.assertEqual(self.local.read_bytes(), original)

    @unittest.skipUnless(hasattr(os, "mkfifo"), "requires named pipes")
    def test_save_refuses_a_named_pipe(self):
        self.local.parent.mkdir()
        os.mkfifo(self.local)
        self.roster("--save", data=PAIR, invalid=True)
        self.assertTrue(self.local.is_fifo())

    def test_save_never_replaces_a_symlink_or_its_target(self):
        self.local.parent.mkdir()
        target = self.home / "another roster"
        try:
            self.local.symlink_to(target)
        except OSError:
            if os.name == "nt":
                self.skipTest("file symlink creation unavailable")
            raise
        self.roster("--save", data=PAIR, invalid=True)
        self.assertFalse(target.exists())
        target.write_bytes(b"private@example.invalid")
        self.roster("--save", data=PAIR, invalid=True)
        self.assertTrue(self.local.is_symlink())
        self.assertEqual(target.read_bytes(), b"private@example.invalid")

    def test_machine_selections_replace_defaults_and_remain_independent(self):
        other = self.home / "second profile"
        other.mkdir()
        third = dict(provider="another", vendor="one", model="model-c", optional=True)
        trio = {"reviewers": [dict(FIRST, provider="direct"), SECOND, third]}
        self.roster("--save", data=PAIR)
        self.roster("--save", data=trio, home=other)
        self.assertEqual(self.roster()["reviewers"], PAIR["reviewers"])
        self.assertEqual(self.roster(home=other)["reviewers"], trio["reviewers"])

    def test_invalid_save_preserves_previous_selection(self):
        self.roster("--save", data=PAIR)
        before = self.local.read_bytes()
        for bad in ({"mode": "manual"}, {"mode": ""}, {"mode": "auto", "reviewers": [FIRST, SECOND]},
                    {"mode": None}, {}):
            with self.subTest(payload=bad):
                self.roster("--save", data=bad, invalid=True)
                self.assertEqual(self.local.read_bytes(), before)
        for change in (dict(provider=""), dict(model=""), dict(effort=" "),
                       dict(model=FIRST["model"].upper()), dict(vendor="ONE"),
                       dict(optional=True), dict(optional="no"), dict(token="private@example.invalid")):
            with self.subTest(field=list(change)):
                self.roster("--save", data={"reviewers": [FIRST, dict(SECOND, **change)]}, invalid=True)
                self.assertEqual(self.local.read_bytes(), before)

    def test_bad_local_file_never_falls_back_to_defaults(self):
        self.local.parent.mkdir()
        for value in ("", "{", '{"reviewers":[]}', '{"reviewers":"private@example.invalid"}',
                      "[" * 2000 + '"private@example.invalid"' + "]" * 2000,
                      '{"reviewers":[], "reviewers":' + json.dumps(PAIR["reviewers"]) + '}'):
            with self.subTest(size=len(value)):
                self.local.write_text(value, encoding="utf-8")
                self.roster(invalid=True)
                self.assertEqual(self.local.read_text(encoding="utf-8"), value)


if __name__ == "__main__":
    unittest.main()
