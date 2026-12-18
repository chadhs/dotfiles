"""Exercise the skill manager with a disposable checkout and user profile."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

_HERE = str(Path(__file__).resolve().parent)
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
from _skill_fixtures import (
    ROOT, SHARED, WINDOWS, dangling_link, directory_link, home_env, remove_link, run_manage,
    skill, snapshot, symlink, write_file,
)


class ManageSkillsTests(unittest.TestCase):
    skill = staticmethod(skill)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="manage skills ")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.home = self.root / "test home café"
        self.home.mkdir()
        self.shared = self.root / "source checkout" / SHARED
        shutil.copytree(ROOT / SHARED, self.shared, ignore=shutil.ignore_patterns("__pycache__"))
        self.manager = self.shared / "manage-skills/scripts/manage.py"
        self.local = self.home / ".agents/skills-local"
        self.merged = self.home / ".agents/skills"
        self.claude = self.home / ".claude/skills"
        self.gemini = self.home / ".gemini/config/skills"
        self.targets = (self.merged, self.claude, self.gemini)
        self.env = home_env(self.home, self.root)

    def manage(self, command, *options, success=True, unchanged=False):
        before = snapshot(self.root) if unchanged or command in ("audit", "show") else None
        result = run_manage(self.manager, command, *options, env=self.env, cwd=self.root)
        self.assertNotIn("Traceback", result.stdout)
        self.assertEqual(result.returncode, 0 if success else 1, result.stdout)
        if before is not None:
            # Include directory and link mtimes to catch repairs that rewrite correct links.
            self.assertEqual(before, snapshot(self.root))
        return result.stdout

    def assert_installed(self, source):
        for target in self.targets:
            self.assertTrue((target / source.name).samefile(source), target / source.name)

    def mkdir_targets(self):
        for target in self.targets:
            target.mkdir(parents=True)

    def setup_per_skill(self):
        self.mkdir_targets()
        self.manage("setup")

    def malformed_local(self, name="story"):
        folder = self.local / name
        write_file(folder / "SKILL.md", "missing frontmatter")
        return folder

    def outside_dir(self):
        outside = tempfile.TemporaryDirectory(prefix="locked skills ")
        self.addCleanup(outside.cleanup)
        return Path(outside.name).resolve()

    def lock_dir(self, path):
        path.chmod(0)
        self.addCleanup(path.chmod, 0o755)

    def test_bootstrap_audit_and_second_setup(self):
        self.assertIn("manage-skills", self.manage("audit", success=False))
        self.manage("setup")
        for definition in self.shared.glob("*/SKILL.md"):
            self.assert_installed(definition.parent)
        for mirror in (self.claude, self.gemini):
            self.assertTrue(mirror.samefile(self.merged))
        self.manage("audit")
        self.manage("setup", unchanged=True)

    def test_synced_claude_bundle_is_excluded_through_whole_directory_links(self):
        self.manage("setup")
        # A bundled skill can reuse a name and omit a description.
        write_file(self.claude / "synced/profile/story/SKILL.md",
                   "---\nname: story\n---\nBundled skill.\n")
        report = self.manage("audit", "--details")
        self.assertEqual(report.count("story [Claude synced]"), 1)
        self.assertNotIn("story [other]", report)
        self.assertIn("Name overlap: story", report)
        self.manage("setup", unchanged=True)

    def test_only_skill_directories_change_on_setup(self):
        for folder in (*self.targets, self.home / ".pi/agent", self.home / ".config/opencode"):
            folder.mkdir(parents=True)
        for name in (".codex/AGENTS.md", ".gemini/GEMINI.md", ".cursor/rules/personal.mdc"):
            path = self.home / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"# Private notes\r\n")
        (self.merged.parent / "accelerate.json").write_bytes(b'{"zerg": {"max_workers": 2}}\n')

        def outside_skills():
            roots = [target.relative_to(self.home) for target in self.targets]
            return {path: state for path, state in snapshot(self.home).items()
                    if not any(path == root or root in path.parents for root in roots)}

        before = outside_skills()
        self.manage("audit", success=False)
        self.manage("show", success=False)
        self.manage("setup")
        self.assertEqual(outside_skills(), before)
        self.manage("audit")
        self.manage("show")
        self.manage("setup", unchanged=True)

    def test_audit_distinguishes_built_in_overlap_from_installation_errors(self):
        self.manage("setup")
        profile = self.home / ".t3/userdata/providers/antigravity/active"
        for name in ("permissioned-github", "no-coauthor"):
            self.skill(profile / "antigravity-acp/builtin/skills", name)
        (profile / "config").mkdir()
        directory_link(profile / "config/skills", self.gemini)
        report = self.manage("audit", "--details")
        self.assertIn("permissioned-github", report)
        self.assertRegex(report, r"Name overlap: no-coauthor .*Antigravity built-in.*shared")
        self.manage("setup", unchanged=True)

    def test_show_and_setup_preserve_machine_choices(self):
        self.merged.parent.mkdir()
        roster = {"reviewers": [{"provider": "router", "vendor": v, "model": f"review-{v}"}
                                for v in ("a", "b")]}
        modes = {"swarm": {"provider": "router", "model": "parallel-model", "max_workers": 3},
                 "zerg": {}}
        for name, value in (("council", roster), ("accelerate", modes)):
            (self.merged.parent / f"{name}.json").write_text(json.dumps(value), encoding="utf-8")
        settings = snapshot(self.merged.parent)
        self.manage("setup")
        after = snapshot(self.merged.parent)
        for key, value in settings.items():
            self.assertEqual(after[key], value)
        report = self.manage("show")
        for model in ("review-a", "review-b", "parallel-model"):
            self.assertIn(model, report)
        audit_report = self.manage("audit")
        self.assertIn("council: machine preferences", audit_report)
        self.assertIn("accelerate: machine preferences", audit_report)
        self.manage("setup", unchanged=True)

    def test_audit_reports_unconfigured_and_saved_auto_preferences(self):
        self.manage("setup")
        unconfigured = self.manage("audit")
        self.assertIn("council: unconfigured (auto; run 'setup skills' or 'configure council')", unconfigured)
        self.assertIn("accelerate: unconfigured (auto; run 'setup skills' or 'configure accelerate')", unconfigured)
        for section, payload in (("council", {"mode": "auto"}), ("accelerate", {"swarm": {}, "zerg": {}})):
            result = subprocess.run(
                [sys.executable, "-IB", "-X", "utf8", self.manager, "configure", section],
                env=self.env, cwd=self.root, input=json.dumps(payload),
                capture_output=True, encoding="utf-8", timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
        configured = self.manage("audit")
        self.assertIn("council: auto", configured)
        self.assertIn("accelerate: auto", configured)
        self.manage("setup", unchanged=True)

    def test_local_skill_and_override_removal(self):
        self.setup_per_skill()
        override = self.skill(self.local, "story")
        private = self.skill(self.local, "private")
        self.manage("setup")
        self.assert_installed(override)
        self.assert_installed(private)
        self.manage("setup", unchanged=True)
        shutil.rmtree(override)
        shutil.rmtree(private)
        self.manage("setup")
        self.assert_installed(self.shared / "story")
        for target in self.targets:
            self.assertFalse(os.path.lexists(target / "private"))

    def test_replace_obsolete_managed_links_and_repair_missing_or_wrong_targets(self):
        self.mkdir_targets()
        for name in ("audit-skills", "setup-skills"):
            dangling_link([target / name for target in self.targets], self.shared / name)
        directory_link(self.merged / "story", self.shared / "council")
        self.manage("setup")
        self.assert_installed(self.shared / "story")
        self.assert_installed(self.manager.parents[1])
        for target in self.targets:
            for name in ("audit-skills", "setup-skills"):
                self.assertFalse(os.path.lexists(target / name))
        remove_link(self.claude / "story")
        self.manage("audit", success=False)
        self.manage("setup")
        self.assert_installed(self.shared / "story")
        self.manage("setup", unchanged=True)

    def test_real_directory_and_third_party_link_win_conflicts(self):
        real = self.skill(self.merged, "story")
        package = self.skill(self.root / "package", "council")
        self.claude.mkdir(parents=True)
        link = self.claude / "council"
        directory_link(link, package)
        before = snapshot(real), snapshot(package), os.readlink(link)
        report = self.manage("setup", success=False)
        self.assertIn("story", report)
        self.assertIn("council", report)
        self.assertEqual(before, (snapshot(real), snapshot(package), os.readlink(link)))

    def test_retired_live_draft_and_renamed_links_are_pruned_together(self):
        self.setup_per_skill()
        draft = self.skill(self.shared.parent / "drafts", "retired")
        current = self.shared / "story"
        for target in self.targets:
            directory_link(target / "retired", draft)
        directory_link(self.merged / "old-name", current)
        directory_link(self.claude / "old-name", self.merged / "old-name")
        directory_link(self.gemini / "old-name", current)
        report = self.manage("audit", "--details", success=False)
        self.assertIn("Stale link", report)
        for target in self.targets:
            for name in ("retired", "old-name"):
                rel = (target / name).relative_to(self.home).as_posix()
                self.assertIn("Would remove ~/" + rel, report)
        self.manage("setup")
        for target in self.targets:
            for name in ("retired", "old-name"):
                self.assertFalse(os.path.lexists(target / name))
        self.assertTrue((draft / "SKILL.md").is_file())
        self.assert_installed(current)
        self.manage("setup", unchanged=True)

    def test_setup_leaves_unmanaged_links_inside_checkout_alone(self):
        self.setup_per_skill()
        foreign = self.skill(self.shared.parent / "other", "foreign")
        local_app = self.skill(self.merged, "local-app")
        if not WINDOWS:
            note = self.shared / "notes.txt"
            note.write_text("personal notes", encoding="utf-8")
            (self.merged / "notes").symlink_to(note)
        for consumer in self.targets[1:]:
            directory_link(consumer / "local-app", local_app)
        for target in self.targets:
            directory_link(target / "foreign", foreign)
        self.manage("audit")
        self.manage("setup", unchanged=True)

    def test_setup_preserves_dangling_aliases_and_non_skill_drafts(self):
        self.setup_per_skill()
        folder = self.shared.parent / "drafts" / "not-a-skill"
        folder.mkdir(parents=True)
        dangling_link([root / "custom-alias" for root in self.targets], self.shared / "unknown")
        for root in self.targets:
            directory_link(root / "notes", folder)
            if not WINDOWS:
                (root / "notes.txt").symlink_to(self.shared / "notes.txt")
                # Normalizing this path would hide the missing intermediate directory.
                (root / "personal").symlink_to(self.shared / "missing/../story")
        self.manage("setup", success=False, unchanged=True)

    @unittest.skipIf(WINDOWS, "the manager creates directory junctions on Windows")
    def test_setup_preserves_handmade_relative_aliases(self):
        self.setup_per_skill()
        for root in self.targets:
            (root / "personal").symlink_to(os.path.relpath(self.shared / "story", root))
        # The name mismatch is a diagnostic, not authorization to remove the link.
        result = self.manage("setup", success=False, unchanged=True)
        self.assertIn("declared name differs", result)

    def assert_custom_root_preserved(self, target):
        foreign = self.root / "foreign skills"
        self.skill(foreign, "third-party")
        target.parent.mkdir(parents=True)
        directory_link(target, foreign)
        before = snapshot(foreign), os.readlink(target)
        self.manage("setup", success=False)
        self.assertEqual(before, (snapshot(foreign), os.readlink(target)))

    def test_custom_consumer_root_is_never_replaced_or_written_through(self):
        self.assert_custom_root_preserved(self.claude)

    def test_custom_merge_root_is_never_replaced_or_written_through(self):
        self.assert_custom_root_preserved(self.merged)

    @unittest.skipIf(WINDOWS, "relative POSIX directory links")
    def test_relative_merge_root_is_preserved_before_planning_any_writes(self):
        self.merged.parent.mkdir()
        self.merged.symlink_to(os.path.relpath(self.shared, self.merged.parent))
        self.manage("setup", success=False, unchanged=True)

    def check_relocated_checkout(self):
        original = self.home / "dotfiles" / SHARED / "story"
        original.mkdir(parents=True)
        for root in self.targets:
            root.mkdir(parents=True)
            directory_link(root / "story", original)
        (self.home / "dotfiles").rename(self.home / "former checkout")
        self.manage("setup")
        self.assert_installed(self.shared / "story")
        self.manage("setup", unchanged=True)

    def test_repair_dangling_links_to_a_relocated_default_checkout(self):
        self.check_relocated_checkout()

    @unittest.skipIf(WINDOWS, "POSIX home alias")
    def test_repair_physical_links_after_moving_checkout_under_a_home_alias(self):
        alias = self.root / "home-alias"
        alias.symlink_to(self.home)
        self.env["HOME"] = str(alias)
        self.check_relocated_checkout()

    def test_custom_agents_parent_is_reported_without_any_writes(self):
        parent = self.merged.parent
        for kind in ("file", "link"):
            if kind == "file":
                parent.write_text("private data", encoding="utf-8")
            else:
                parent.unlink()
                foreign = self.root / "foreign profile"
                foreign.mkdir()
                directory_link(parent, foreign)
            for action in ("audit", "show", "setup"):
                with self.subTest(kind=kind, action=action):
                    report = self.manage(action, success=False, unchanged=True)
                    self.assertIn("Custom parent ~/.agents", report)
                    self.assertNotIn("usage:", report)

    def test_local_alias_back_to_installed_entry_cannot_create_a_cycle(self):
        self.manage("setup")
        self.local.mkdir(exist_ok=True)
        directory_link(self.local / "story", self.merged / "story")
        self.manage("setup", success=False)
        self.assert_installed(self.shared / "story")

    def test_blocked_local_override_never_redirects_working_mirrors(self):
        self.setup_per_skill()
        remove_link(self.merged / "story")
        (self.merged / "story").write_text("protected", encoding="utf-8")
        self.skill(self.local, "story")
        self.manage("setup", success=False)
        self.assertEqual((self.merged / "story").read_text(encoding="utf-8"), "protected")
        for mirror in (self.claude, self.gemini):
            self.assertTrue((mirror / "story").samefile(self.shared / "story"))

    def installed_entries(self, name):
        return {(target, path): state for target in self.targets
                for path, state in snapshot(target).items() if path == Path(name)}

    def check_held_skill_leaves_other_updates_running(self, break_story):
        self.setup_per_skill()
        dangling_link([target / "retired" for target in self.targets], self.shared / "retired")
        fresh = self.skill(self.shared, "fresh")
        break_story()
        before = self.installed_entries("story"), snapshot(self.local)
        self.manage("audit", success=False)
        report = self.manage("setup", success=False)
        self.assertIn("~/.agents/skills-local/story", report)
        self.assertNotIn("No links changed", report)
        self.assertEqual(before, (self.installed_entries("story"), snapshot(self.local)))
        self.assert_installed(fresh)
        # Pruning waits: a held source's link chain may pass through a stale entry.
        self.assertIn("stale link removal deferred", report)
        for target in self.targets:
            self.assertTrue(os.path.lexists(target / "retired"))
        self.manage("setup", success=False, unchanged=True)
        story = self.local / "story"
        if story.is_dir() and story.resolve() == story:  # not a link or junction
            shutil.rmtree(story)
        else:
            remove_link(story)
        self.manage("setup")
        for target in self.targets:
            self.assertFalse(os.path.lexists(target / "retired"))
        self.assert_installed(self.shared / "story")

    def test_malformed_local_skill_holds_only_its_own_links(self):
        self.check_held_skill_leaves_other_updates_running(self.malformed_local)

    @unittest.skipIf(WINDOWS, "file symlinks need extra privileges on Windows")
    def test_local_definition_through_installed_entry_holds_only_its_own_links(self):
        self.check_held_skill_leaves_other_updates_running(
            lambda: symlink(self.local / "story/SKILL.md", self.merged / "story/SKILL.md")
        )

    def test_broken_source_link_holds_only_its_own_links(self):
        def broken():
            self.local.mkdir(parents=True)
            dangling_link(self.local / "story", self.root / "gone")
        self.check_held_skill_leaves_other_updates_running(broken)

    @unittest.skipIf(WINDOWS, "file symlinks need extra privileges on Windows")
    def test_broken_definition_link_holds_only_its_own_links(self):
        self.check_held_skill_leaves_other_updates_running(
            lambda: symlink(self.local / "story/SKILL.md", self.root / "gone.md")
        )

    @unittest.skipIf(WINDOWS or os.geteuid() == 0, "POSIX permissions, which root ignores")
    def test_unsearchable_source_link_beside_an_installed_link_holds_only_its_name(self):
        # Python before 3.13 raises while checking the installed link for staleness.
        package = self.skill(self.root / "package", "mine")
        # Outside self.root, which audit snapshots before and after.
        locked = self.outside_dir()
        self.skill(locked, "mine")
        self.local.mkdir(parents=True)
        directory_link(self.local / "mine", locked / "mine")
        self.merged.mkdir(parents=True)
        directory_link(self.merged / "mine", package)
        self.lock_dir(locked)
        self.manage("audit", success=False)
        report = self.manage("setup", success=False)
        self.assertIn("~/.agents/skills-local/mine", report)
        self.assertEqual(os.readlink(self.merged / "mine"), str(package))
        # Other skills still update, while the missing consumer roots wait.
        self.assertTrue((self.merged / "council").samefile(self.shared / "council"))
        self.assertFalse(os.path.lexists(self.claude))

    @unittest.skipIf(WINDOWS or os.geteuid() == 0, "POSIX permissions, which root ignores")
    def test_unsearchable_installed_entries_do_not_stop_setup(self):
        # Python before 3.13 raises while checking these entries.
        locked = self.outside_dir() / "locked"
        (locked / "synced").mkdir(parents=True)
        (locked / "dotfiles").mkdir()
        self.claude.mkdir(parents=True)
        directory_link(self.claude / "synced", locked / "synced")
        directory_link(self.home / "dotfiles", locked / "dotfiles")
        self.merged.mkdir(parents=True)
        directory_link(self.merged / "story", self.home / "dotfiles" / SHARED / "story")
        self.lock_dir(locked)
        self.manage("audit", success=False)
        self.manage("setup", success=False)
        self.assertTrue((self.merged / "council").samefile(self.shared / "council"))

    def check_held_consumer_root(self, *, legacy):
        self.merged.mkdir(parents=True)
        self.gemini.mkdir(parents=True)
        if legacy:
            self.claude.parent.mkdir(parents=True)
            directory_link(self.claude, self.shared)
            prior = os.readlink(self.claude)
        invalid = self.malformed_local()
        report = self.manage("setup", success=False)
        if legacy:
            self.assertIn("~/.claude/skills: legacy link", report)
            self.assertEqual(prior, os.readlink(self.claude))
        else:
            self.assertIn("~/.claude/skills: creation deferred", report)
            self.assertFalse(os.path.lexists(self.claude))
        for root in (self.merged, self.gemini):
            self.assertTrue((root / "council").samefile(self.shared / "council"))
            self.assertFalse(os.path.lexists(root / "story"))
        self.manage("setup", success=False, unchanged=True)
        shutil.rmtree(invalid)
        self.manage("setup")
        self.assertTrue(self.claude.samefile(self.merged))
        self.assert_installed(self.shared / "story")

    def test_held_skill_defers_creating_a_missing_consumer_root(self):
        self.check_held_consumer_root(legacy=False)

    def test_held_skill_keeps_legacy_consumer_root(self):
        self.check_held_consumer_root(legacy=True)

    def test_held_skill_keeps_legacy_merge_root(self):
        self.merged.parent.mkdir()
        directory_link(self.merged, self.shared)
        self.malformed_local()
        report = self.manage("setup", success=False, unchanged=True)
        self.assertIn("~/.agents/skills: legacy link", report)

    def test_malformed_preferences_are_preserved_and_not_printed(self):
        self.manage("setup")
        for name in ("council", "accelerate"):
            path = self.merged.parent / f"{name}.json"
            path.write_text('{"secret": "do-not-print"}', encoding="utf-8")
            for action in ("audit", "show", "setup"):
                result = self.manage(action, success=False, unchanged=True)
                self.assertIn(name, result)
                self.assertNotIn("do-not-print", result)
            path.unlink()


if __name__ == "__main__":
    unittest.main()
