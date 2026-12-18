"""Exercise the read-only skill audit against disposable user profiles."""

import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
SHARED = Path("utils/agents/skills")
WINDOWS = os.name == "nt"
POWERSHELL = shutil.which("pwsh")


def directory_link(link, target):
    if WINDOWS:
        # Junctions work without administrator rights or Developer Mode.
        subprocess.run(["cmd.exe", "/d", "/c", "mklink", "/J", str(link), str(target)],
                       check=True, stdout=subprocess.DEVNULL)
    else:
        link.symlink_to(target, target_is_directory=True)


def remove_link(link):
    if WINDOWS:
        link.rmdir()
    else:
        link.unlink()


def snapshot(root):
    """Include links and their targets without following dangling or directory links."""
    files = {}
    pending = [root]
    while pending:
        for path in pending.pop().iterdir():
            info = path.lstat()
            if path.is_symlink() or (WINDOWS and info.st_reparse_tag == stat.IO_REPARSE_TAG_MOUNT_POINT):
                content = os.readlink(path)
            elif path.is_dir():
                pending.append(path)
                content = None
            else:
                content = path.read_bytes()
            files[path.relative_to(root)] = info.st_mode, info.st_mtime_ns, content
    return files


class AuditSkillsTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="skill audit ")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.home = self.root / "test home café"
        self.repo = self.root / "source checkout" / "dotfiles"
        self.shared = self.repo / SHARED
        self.local = self.home / ".agents/skills-local"
        self.merged = self.home / ".agents/skills"
        self.consumers = [self.home / ".claude/skills", self.home / ".gemini/config/skills"]
        for file in ("scripts/doctor.sh", "scripts/agents/check-skills.sh", "scripts/profile.sh", "windows/doctor.ps1",
                     SHARED / "council/SKILL.md", SHARED / "council/assets/defaults.json"):
            (self.repo / file).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / file, self.repo / file)
        shutil.copytree(ROOT / SHARED / "manage-skills", self.shared / "manage-skills")
        self.local.mkdir(parents=True)
        self.merged.mkdir()
        self.skill(self.shared, "guide", "Shared sample")
        self.bin = Path(sys.executable).parent
        if not WINDOWS:
            self.bin = self.root / "bin"
            self.bin.mkdir()
            for tool in ("sh", "dirname", "uname", "readlink", "cat"):
                (self.bin / tool).symlink_to(shutil.which(tool))
            # The shell and PowerShell entry points use different launcher names.
            for launcher in ("python3", "python"):
                (self.bin / launcher).symlink_to(sys.executable)

    def skill(self, root, name, description):
        directory = root / name
        directory.mkdir(parents=True)
        (directory / "SKILL.md").write_text(
            f"---\nname: {name}\ndescription: {description}\n---\n\nPrivate skill body.\n",
            encoding="utf-8",
        )

    def link(self, whole_roots=False):
        sources = {p.name: p for root in (self.shared, self.local) for p in root.iterdir()}
        for name, src in sources.items():
            directory_link(self.merged / name, src)
        for consumer in self.consumers:
            consumer.parent.mkdir(parents=True, exist_ok=True)
            if whole_roots:
                directory_link(consumer, self.merged)
            else:
                consumer.mkdir()
                for name, src in sources.items():
                    directory_link(consumer / name, src if src.parent == self.shared else self.merged / name)

    def audit(self, *args, expected=0, powershell=False, **settings):
        # An allowlist keeps host-specific agent configuration out of every run.
        env = dict(HOME=str(self.home), USERPROFILE=str(self.home), XDG_CONFIG_HOME=str(self.home / ".config"),
                   TMPDIR=str(self.root), PATH=str(self.bin))
        if WINDOWS:
            for key in ("SystemRoot", "PATHEXT", "WINDIR", "COMSPEC"):
                if key in os.environ:
                    env[key] = os.environ[key]
            env.update(HOME=str(self.root / "wrong home"), TEMP=str(self.root), TMP=str(self.root))
        if powershell:
            # PowerShell writes StartupProfileData-NonInteractive under its startup
            # profile on Windows.  Switch to the monitored profile only for the audit.
            cache = tempfile.TemporaryDirectory()
            self.addCleanup(cache.cleanup)
            env.update(POWERSHELL_TELEMETRY_OPTOUT="1", POWERSHELL_UPDATECHECK="Off",
                       AUDIT_HOME=env["HOME"], AUDIT_PROFILE=env["USERPROFILE"],
                       AUDIT_SCRIPT=str(self.repo / "windows/doctor.ps1"),
                       HOME=cache.name, USERPROFILE=cache.name,
                       TEMP=cache.name, TMP=cache.name, TMPDIR=cache.name,
                       PSModuleAnalysisCachePath=str(Path(cache.name) / "ModuleAnalysisCache"),
                       XDG_CACHE_HOME=cache.name, XDG_DATA_HOME=cache.name,
                       XDG_CONFIG_HOME=cache.name, APPDATA=cache.name, LOCALAPPDATA=cache.name)
            command = [POWERSHELL, "-NoProfile", "-NonInteractive", "-Command",
                       "$env:HOME = $env:AUDIT_HOME; $env:USERPROFILE = $env:AUDIT_PROFILE; "
                       "& $env:AUDIT_SCRIPT -Skills", *args, "; exit $LASTEXITCODE"]
        elif WINDOWS:
            command = [sys.executable, "-IB", "-X", "utf8",
                       self.shared / "manage-skills/scripts/manage.py", "audit", *args]
        else:
            command = ["sh", self.repo / "scripts/doctor.sh", "--skills", *args]
        env.update(settings)
        before = snapshot(self.root)
        result = subprocess.run(
            command,
            cwd=self.root, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, encoding="utf-8", timeout=30,
        )
        after = snapshot(self.root)
        changed = sorted(str(p) for p in before.keys() | after.keys() if before.get(p) != after.get(p))
        self.assertFalse(changed, f"Audit changed {len(changed)} paths: {changed[:20]}")
        self.assertEqual(result.returncode, expected, result.stdout)
        self.assertNotIn("Private skill body", result.stdout)
        return result.stdout

    def test_per_skill_mirrors(self):
        self.link()
        report = self.audit("--details")
        self.assertIn("Shared sample", report)
        self.assertIn("skills/guide", report)

    def test_whole_root_links(self):
        self.link(whole_roots=True)
        self.assertIn("guide", self.audit())

    @unittest.skipUnless(POWERSHELL, "PowerShell 7 unavailable")
    def test_powershell_skips_editor_diagnostics_and_forwards_exit_status(self):
        self.link()
        self.assertNotIn("Shared sample", self.audit(powershell=True))
        self.assertIn("Shared sample", self.audit("-Details", powershell=True))
        remove_link(self.consumers[0] / "guide")
        self.assertIn("missing", self.audit(powershell=True, expected=1))

    @unittest.skipUnless(POWERSHELL and not WINDOWS, "requires PowerShell and POSIX launcher stubs")
    def test_powershell_falls_back_when_python_is_an_inactive_alias(self):
        self.link()
        (self.bin / "python").unlink()
        for launcher, body in (
            ("python", 'echo startup > "$TMPDIR/launcher-scratch"\nexit 49'),
            ("py", 'test "$1" = "-3" || exit 1\nshift\nexec python3 "$@"'),
        ):
            path = self.bin / launcher
            path.write_text("#!/bin/sh\n" + body + "\n", encoding="utf-8")
            path.chmod(0o755)
        self.assertIn("Shared sample", self.audit("-Details", powershell=True))

    def test_unicode_and_windows_line_endings(self):
        self.link()
        guide = self.shared / "guide/SKILL.md"
        guide.write_bytes("---\r\nname: guide\r\ndescription: Café ✓\r\n---\r\nRead me.\r\n".encode("utf-8-sig"))
        self.assertIn("Café ✓", self.audit("--details"))

    @unittest.skipUnless(POWERSHELL and not WINDOWS, "requires PowerShell and POSIX launcher stubs")
    def test_powershell_tries_later_python_executables_on_path(self):
        self.link()
        aliases = self.root / "aliases"
        aliases.mkdir()
        alias = aliases / "python"
        alias.write_text("#!/bin/sh\nexit 49\n", encoding="utf-8")
        alias.chmod(0o755)
        path = os.pathsep.join((str(aliases), str(self.bin)))
        self.assertIn("Shared sample", self.audit("-Details", powershell=True, PATH=path))

    @unittest.skipUnless(WINDOWS, "Windows deployment does not require Unix mirrors")
    def test_windows_shared_root_without_uninstalled_agents(self):
        for skill in self.shared.iterdir():
            directory_link(self.merged / skill.name, skill)
        report = self.audit("--details")
        self.assertIn("Shared sample", report)
        self.assertNotIn("missing.", report)

    def test_intentional_override(self):
        self.skill(self.local, "guide", "Local version")
        self.link()
        report = self.audit("--details")
        self.assertIn("Local version", report)
        self.assertIn("skills-local/guide", report)

    def test_unexpected_shadow(self):
        self.link()
        remove_link(self.consumers[0] / "guide")
        self.skill(self.consumers[0], "guide", "Shadow copy")
        self.assertIn("guide", self.audit(expected=1))

    def test_missing_mirror(self):
        self.link()
        remove_link(self.consumers[1] / "guide")
        self.assertIn("guide", self.audit(expected=1))

    def test_stale_link_after_removal(self):
        self.link()
        target = self.shared / "retired"
        target.mkdir()
        directory_link(self.merged / "retired", target)
        target.rmdir()
        self.assertIn("retired", self.audit(expected=1))

    def test_obsolete_managed_link_to_a_live_draft(self):
        self.link()
        drafts = self.repo / "utils/agents/drafts"
        self.skill(drafts, "retired", "Retired skill")
        directory_link(self.merged / "retired", drafts / "retired")
        self.assertIn("retired", self.audit(expected=1))

    def test_malformed_skill_name(self):
        self.skill(self.shared, "bad name", "Has spaces")
        self.link()
        self.assertIn("bad name", self.audit(expected=1))

    def test_invalid_definition(self):
        self.skill(self.shared, "blank-description", "")
        self.link()
        self.assertIn("blank-description", self.audit(expected=1))

    def test_missing_definition_in_managed_folder(self):
        (self.shared / "unfinished").mkdir()
        self.link()
        self.assertIn("unfinished", self.audit(expected=1))

    def test_nested_bundles_ignore_hidden_backups(self):
        self.link()
        root = self.consumers[0] / "synced/profile"
        self.skill(root, "book", "Read books")
        self.skill(root / ".staging", "old", "Obsolete copy")
        self.skill(self.home / ".cursor/skills-cursor", "canvas", "Draw")
        report = self.audit("--details")
        self.assertIn("Read books", report)
        self.assertNotIn("Obsolete copy", report)
        self.assertIn("canvas", report)

    def test_t3_instances(self):
        self.link()
        t3 = self.home / ".t3/userdata"
        t3.mkdir(parents=True)
        settings = {"providerInstances": {
            "work": {"driver": "claudeAgent", "config": {"secret": "never include"}},
            "unused": {"driver": "cursor", "enabled": False},
            "future": {"driver": "other"}
        }}
        (t3 / "settings.json").write_text(json.dumps(settings), encoding="utf-8-sig")
        report = self.audit()
        for name in settings["providerInstances"]:
            self.assertIn("T3/" + name, report)
        self.assertNotIn("never include", report)
        self.assertRegex(report, r"(?m)^guide\s+shared.*off.*\?")

    def test_t3_isolated_profile(self):
        self.link()
        profile = self.home / ".t3/userdata/providers/antigravity/active/config/skills"
        profile.mkdir(parents=True)
        report = self.audit(expected=1)
        self.assertIn("T3/antigravity", report)
        self.assertIn("missing", report)

    def test_t3_profiles_are_separate(self):
        self.link()
        t3 = self.home / ".t3/userdata"
        for name in ("first", "second"):
            folder = t3 / "providers/antigravity" / name / "config/skills"
            self.skill(folder, name, "Example")
            for skill in self.merged.iterdir():
                directory_link(folder / skill.name, skill)
        (t3 / "settings.json").write_text(json.dumps({"providerInstances": {
            "company": {"driver": "antigravity"}, "personal": {"driver": "antigravity"}
        }}))
        report = self.audit()
        self.assertNotIn("T3/antigravity,", report)
        self.assertRegex(report, r"(?m)^first\s+other.*\?.*path\s+-")
        self.assertRegex(report, r"(?m)^second\s+other.*\?.*-\s+path")

    def test_invalid_t3_config_still_reports_skills(self):
        self.link()
        t3 = self.home / ".t3/userdata"
        t3.mkdir(parents=True)
        (t3 / "settings.json").write_text(json.dumps({"providerInstances": {
            "bad": {"driver": "codex", "config": "corrupt"}
        }}))
        report = self.audit(expected=1)
        self.assertNotIn("Traceback", report)
        self.assertIn("guide", report)
        self.assertIn("T3/bad", report)

    def test_custom_claude_home_excludes_synced_from_shared(self):
        self.link()
        profile = self.home / "second claude"
        self.skill(profile / "skills/synced/team", "special", "Only for Claude")
        for skill in self.merged.iterdir():
            directory_link(profile / "skills" / skill.name, skill)
        report = self.audit("--details", CLAUDE_CONFIG_DIR=str(profile))
        self.assertEqual(report.count("Only for Claude"), 1)

    def test_shadow_outside_managed_roots(self):
        self.link()
        self.skill(self.home / ".config/opencode/skills", "guide", "Old copy")
        report = self.audit("--details", expected=1)
        self.assertIn("OpenCode", report)
        self.assertIn("Old copy", report)
        self.assertIn("conflict", report)

    def test_shared_catalog_is_documented_and_excludes_drafts(self):
        guide = (ROOT / "utils/agents/README.md").read_text(encoding="utf-8")
        active = {f.parent.name for f in (ROOT / SHARED).glob("*/SKILL.md")}
        documented = set(re.findall(r"\]\(skills/([^/]+)/SKILL\.md\)", guide))
        self.assertEqual(active, documented)


if __name__ == "__main__":
    unittest.main()
