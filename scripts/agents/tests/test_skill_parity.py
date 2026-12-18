"""Verify POSIX deploy.sh and manage.py setup agree across edge cases."""

from itertools import product
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

_HERE = str(Path(__file__).resolve().parent)
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
from _skill_fixtures import (
    ROOT, SHARED, WINDOWS, deploy_skills, minimal_checkout, run_manage, skill, snapshot, symlink,
)

SKILL_ROOTS = (".agents/skills", ".claude/skills", ".gemini/config/skills")
PROFILE_PATHS = (".agents", ".claude", ".gemini", ".gemini/config", *SKILL_ROOTS)


def layout(home):
    prefix = str(home)
    def entry(p):
        if p.is_symlink():
            return ("link", os.readlink(p).replace(prefix, "~"))
        return "dir" if p.is_dir() else ("file" if p.exists() else None)
    return {
        rel: {c.name: entry(c) for c in (home / rel).iterdir()}
        if rel.endswith("skills") and (home / rel).is_dir() and not (home / rel).is_symlink()
        else entry(home / rel)
        for rel in PROFILE_PATHS
    }


def linked_home(tmp):
    real = Path(tmp).resolve() / "home"
    alias = real.parent / "home-alias"
    real.mkdir()
    alias.symlink_to(real)
    return real, alias


@unittest.skipIf(WINDOWS, "POSIX deployment only")
class SkillParityTests(unittest.TestCase):
    def setup_skills(self, home, checkout=None, *, expected=0):
        root = Path(checkout) if checkout is not None else Path(home) / "dotfiles"
        res = run_manage(root / SHARED / "manage-skills/scripts/manage.py", "setup",
                         env={"HOME": str(home), "PATH": os.defpath}, cwd=home, timeout=15)
        if expected is not None:
            self.assertEqual(res.returncode, expected, res.stdout)
        return res.stdout

    def run_installer(self, installer, home, checkout=None, *, deploy_root=None, expected=0):
        if installer == "deploy":
            return deploy_skills(home, deploy_root if deploy_root is not None else checkout).stderr
        return self.setup_skills(home, checkout, expected=expected)

    def test_parity_matrix(self):
        def prepare(label, h, s, l):
            if label == "held_override":
                skill(s, "fresh-skill")
                symlink(h / ".agents/skills/story", s / "story")
                symlink(h / ".agents/skills/retired-skill", s / "retired-skill")
                (l / "story").mkdir(parents=True)
            elif label == "node_modules":
                (l / "node_modules/left-pad").mkdir(parents=True)
            elif label in ("dotfiles_alias", "other_alias"):
                alias, dst = (h / "dotfiles", f"{h}/dotfiles/{SHARED}/") if label == "dotfiles_alias" else (h / "myskills", h / "myskills")
                symlink(alias, s.parents[2] if label == "dotfiles_alias" else s)
                for r in SKILL_ROOTS[:2]:
                    symlink(h / r, dst)
            elif label == "missing_manager":
                (s / "manage-skills/SKILL.md").rename(s / "manage-skills/SKILL.md.off")
                symlink(h / ".agents/skills/story", s / "story")
            elif label == "installed_dependency":
                symlink(h / ".agents/skills/story", s / "story")
                symlink(l / "story/SKILL.md", h / ".agents/skills/story/SKILL.md")
            elif label == "consumer_dependency":
                symlink(h / ".claude/skills/story", s / "story")
                symlink(l / "story/SKILL.md", h / ".claude/skills/story/SKILL.md")
                symlink(h / ".agents/skills/story", l / "story")
            elif label == "dotted_alias":
                symlink(h / "dotfiles", s.parents[2])
                symlink(h / ".agents/skills", f"{h}/./dotfiles//{SHARED}/.")
                symlink(h / ".claude/skills", f"{h}/.agents/./skills/")
            elif label in ("logical_checkout", "double_slash"):
                symlink(h / ".agents/skills", s if label == "logical_checkout" else f"/{s}")
            elif label == "prune_identifiable":
                other, retired = skill(s.parent / "other", "foreign"), skill(s.parent / "drafts", "retired")
                for r in SKILL_ROOTS:
                    for name, dst in (("foreign", other), ("notes.txt", s / "notes.txt"), ("Notes", s / "Notes"),
                                      ("my-link", s / "unknown"), ("old", s / "story"), ("retired", retired), ("gone", s / "gone")):
                        symlink(h / r / name, dst)
                symlink(h / ".claude/skills/custom", h / ".agents/skills/gone")
            elif label.startswith("legacy_trailing_slash"):
                for r, dst in ((".agents/skills", f"{s}/"), (".claude/skills", f"{s}/"), (".gemini/config/skills", f"{h}/.agents/skills/")):
                    symlink(h / r, dst)
                if label.endswith("_blocked"):
                    (l / "wip").mkdir(parents=True)
            elif label.startswith("profile_parent_"):
                rel = label.removeprefix("profile_parent_")
                symlink(h / "custom" / ("config/skills/retired" if rel == ".gemini" else "skills/retired"), s / "retired")
                symlink(h / rel, h / "custom")
            elif label.startswith("custom_"):
                kind = label.removeprefix("custom_")
                symlink(h / "custom/skills/retired", s / "retired")
                if kind == "parent_link":
                    symlink(h / ".agents", h / "custom")
                elif kind == "parent_file":
                    (h / ".agents").write_text("custom", encoding="utf-8")
                elif kind == "merge_file":
                    (h / ".agents").mkdir()
                    (h / ".agents/skills").write_text("custom", encoding="utf-8")
                else:
                    symlink(h / ".agents/skills", h / ("custom/skills" if kind == "merge_link" else "missing"))
            elif label.startswith("local_"):
                kind = label.removeprefix("local_")
                l.parent.mkdir(exist_ok=True)
                if kind == "file":
                    l.write_text("notes", encoding="utf-8")
                else:
                    dst = h / ("missing" if kind == "dangling" else "notes.txt")
                    if kind == "link_to_file":
                        dst.write_text("notes", encoding="utf-8")
                    symlink(l, dst)
            elif label.startswith("incomplete_"):
                kind = label.removeprefix("incomplete_")
                for r in SKILL_ROOTS:
                    symlink(h / r / "accelerate", s / "accelerate")
                if kind == "shared":
                    (s / "accelerate/SKILL.md").unlink()
                else:
                    (l / "accelerate" / ("SKILL.md" if kind == "manifest_dir" else "")).mkdir(parents=True)
                skill(s, "fresh-skill")
            elif label == "locked_link":
                (h / "locked/mine").mkdir(parents=True)
                symlink(l / "mine", h / "locked/mine")
                (h / "locked").chmod(0)
            elif label == "installed_locked_skill":
                skill(l, "mine")
                symlink(h / ".agents/skills/mine", l / "mine")
                symlink(h / ".claude/skills/mine", h / ".agents/skills/mine")
                (l / "mine").chmod(0)
            elif label == "unreadable_definition":
                symlink(h / ".agents/skills/story", s / "story")
                (skill(l, "story") / "SKILL.md").chmod(0)
            elif label in ("unsearchable_catalog", "unreadable_catalog"):
                skill(l, "mine")
                for r in SKILL_ROOTS:
                    symlink(h / r / "mine", l / "mine")
                l.chmod(0o444 if label == "unsearchable_catalog" else 0)

        # (label, held, warn_key, status, opts)
        cases = [
            ("held_override", "story", "deferring", 1, {}),
            ("node_modules", None, None, 0, {}),
            ("dotfiles_alias", None, None, 0, {"aliased": True}),
            ("other_alias", None, "custom", 1, {"aliased": True, "unchanged": "."}),
            ("missing_manager", None, "verify", 1, {"unchanged": "."}),
            ("installed_dependency", "story", "deferring", 1, {}),
            ("consumer_dependency", "story", "deferring", 1, {}),
            ("dotted_alias", None, None, 0, {"aliased": True}),
            ("logical_checkout", None, "custom", 1, {"logical": True, "unchanged": "."}),
            ("double_slash", None, "custom", 1, {"unchanged": "."}),
            ("prune_identifiable", None, None, 1, {}),
            ("legacy_trailing_slash", None, None, 0, {}),
            ("legacy_trailing_slash_blocked", "wip", "legacy", 1, {"unchanged": "."}),
            *((f"custom_{k}", None, "custom", 1, {"unchanged": "."})
              for k in ("parent_link", "parent_file", "merge_link", "merge_file", "broken_merge_link")),
            *((f"profile_parent_{r}", None, "custom", 1, {"keep": "custom"})
              for r in (".claude", ".gemini", ".gemini/config")),
            *((f"local_{k}", None, "not a directory", 1, {"unchanged": "."}) for k in ("file", "dangling", "link_to_file")),
            *((f"incomplete_{k}", "accelerate", "deferring", 1, {}) for k in ("empty", "manifest_dir", "shared")),
        ]
        if os.geteuid() != 0:
            cases += [
                ("locked_link", "mine", "deferring", 1, {}),
                ("installed_locked_skill", "mine", "deferring", 1, {}),
                ("unreadable_definition", "story", "deferring", 1, {}),
                ("unsearchable_catalog", None, "verify", 1, {"unchanged": ".agents/skills"}),
                ("unreadable_catalog", None, "verify", 1, {"unchanged": ".agents/skills"}),
            ]

        for label, held, warn_key, status, opts in cases:
            # When deploy leaves state unchanged, running setup on the same sandbox proves parity too.
            installers = ("deploy",) if "unchanged" in opts else ("deploy", "setup")
            with self.subTest(case=label), tempfile.TemporaryDirectory() as tmp:
                layouts = []
                for installer in installers:
                    home = Path(tmp).resolve() / installer
                    checkout = home / ("src/dotfiles" if opts.get("aliased") else "dotfiles")
                    if opts.get("logical"):
                        (home / "data/code").mkdir(parents=True)
                        symlink(home / "code", home / "data/code")
                        checkout = home / "code/dotfiles"
                    shared, local = minimal_checkout(checkout), home / ".agents/skills-local"
                    prepare(label, home, shared, local)
                    guarded = (local, local / "mine", local / "story/SKILL.md", home / "locked")
                    for p in guarded:
                        self.addCleanup(lambda p=p: os.path.lexists(p) and not p.is_symlink() and p.chmod(0o755))
                    watch = opts.get("unchanged") or opts.get("keep")
                    before = (snapshot(home / watch), layout(home)) if watch else None
                    out = self.run_installer(installer, home, checkout, expected=None)
                    if installer == "deploy":
                        self.assertIn(warn_key, out) if warn_key else self.assertEqual(out, "")
                        self.assertEqual(f"agent skill {held} " in out, bool(held))
                    if watch:
                        self.assertEqual(snapshot(home / watch), before[0])
                        if "unchanged" in opts:
                            self.assertEqual(layout(home), before[1])
                    layouts.append(layout(home))
                    if installer == "deploy":
                        self.assertIn("Setup: 0 changes", self.setup_skills(home, checkout, expected=status))
                        if "unchanged" in opts:
                            self.assertEqual((snapshot(home / watch), layout(home)), before)
                    for p in guarded:
                        if os.path.lexists(p) and not p.is_symlink():
                            p.chmod(0o755)
                if len(layouts) == 2:
                    self.assertEqual(layouts[0], layouts[1])
                if label == "held_override":
                    self.assertIsNone(layouts[0][".claude"])
                    self.assertIn("retired-skill", layouts[0][".agents/skills"])
                elif label == "legacy_trailing_slash":
                    self.assertEqual(layouts[0][".gemini/config/skills"], ("link", "~/.agents/skills/"))
                elif label == "prune_identifiable":
                    self.assertIn("custom", layouts[0][".claude/skills"])
                    for r in SKILL_ROOTS:
                        for n in ("foreign", "notes.txt", "Notes", "my-link"):
                            self.assertIn(n, layouts[0][r])
                        for n in ("old", "retired", "gone"):
                            self.assertNotIn(n, layouts[0][r])
                elif label.startswith("incomplete_"):
                    for r in SKILL_ROOTS:
                        self.assertIn("fresh-skill", layouts[0][r])
                        self.assertEqual(layouts[0][r]["accelerate"], ("link", f"~/dotfiles/{SHARED}/accelerate"))

    def test_path_spelling_and_relocation_parity(self):
        # Trailing-slash symlinked HOME with legacy link and double deploy idempotency.
        for installer in ("deploy", "setup"):
            with self.subTest(case="trailing_slash_legacy", installer=installer), tempfile.TemporaryDirectory() as tmp:
                _, alias = linked_home(tmp)
                spelled, checkout = f"{alias}/", alias / "dotfiles"
                shared = minimal_checkout(checkout)
                symlink(alias / ".agents/skills", f"{spelled}/dotfiles/{SHARED}")
                for _ in range(2 if installer == "deploy" else 1):
                    out = self.run_installer(installer, spelled, checkout, deploy_root=f"{spelled}/dotfiles")
                    if installer == "deploy":
                        self.assertEqual(out, "")
                self.assertFalse((alias / ".agents/skills").is_symlink())
                for r in SKILL_ROOTS:
                    self.assertTrue((alias / r / "story").samefile(shared / "story"))
                self.assertIn("Setup: 0 changes", self.setup_skills(spelled, checkout))

        # Pre-existing "//" links repaired and pruned, with and without a symlinked HOME.
        for installer, linked in product(("deploy", "setup"), (False, True)):
            with self.subTest(case="double_slash_links", installer=installer, linked=linked), tempfile.TemporaryDirectory() as tmp:
                real, alias = linked_home(tmp)
                home = alias if linked else real
                spelled, checkout = f"{home}/", home / "dotfiles"
                shared = minimal_checkout(checkout)
                symlink(home / ".agents/skills/story", f"{spelled}/.agents/skills-local/story")
                symlink(home / ".claude/skills/story", f"{spelled}/.agents/skills/story")
                symlink(home / ".agents/skills/retired", f"{spelled}/.agents/skills-local/retired")
                self.run_installer(installer, spelled, checkout, deploy_root=f"{spelled}/dotfiles")
                for r in SKILL_ROOTS[:2]:
                    self.assertTrue((home / r / "story").samefile(shared / "story"))
                self.assertFalse(os.path.lexists(home / ".agents/skills/retired"))
                self.assertIn("Setup: 0 changes", self.setup_skills(spelled, checkout))

        # Legacy whole-catalog links under a symlinked HOME (logical and physical targets).
        for installer, physical in product(("deploy", "setup"), (False, True)):
            with self.subTest(case="linked_home_legacy", installer=installer, physical=physical), tempfile.TemporaryDirectory() as tmp:
                _, alias = linked_home(tmp)
                checkout = alias / "src/dotfiles"
                shared = minimal_checkout(checkout)
                for r in SKILL_ROOTS:
                    symlink(alias / r, shared.resolve() if physical else shared)
                self.run_installer(installer, alias, checkout)
                self.assertFalse((alias / ".agents/skills").is_symlink())
                for r in SKILL_ROOTS:
                    self.assertTrue((alias / r).samefile(alias / ".agents/skills"))
                    self.assertTrue((alias / r / "story").samefile(shared / "story"))

        # Live checkout shared under a HOME alias, plus relocating the default checkout.
        for use_alias in (False, True):
            with self.subTest(case="relocated_checkout", use_alias=use_alias), tempfile.TemporaryDirectory() as tmp:
                real, alias = linked_home(tmp)
                home = alias if use_alias else real
                original, moved = home / "dotfiles", home / "relocated checkout"
                minimal_checkout(original)
                for r in SKILL_ROOTS:
                    (home / r).mkdir(parents=True)
                deploy_skills(home)
                if use_alias:
                    self.assertIn("Setup: 0 changes", self.setup_skills(home))
                    for installer in ("setup", "deploy"):
                        override = skill(home / ".agents/skills-local", "story")
                        self.run_installer(installer, home)
                        self.assertTrue((home / ".agents/skills/story").samefile(override))
                        if installer == "deploy":
                            self.assertIn("Setup: 0 changes", self.setup_skills(home))
                        shutil.rmtree(override)
                        self.setup_skills(home)
                original.rename(moved)
                deploy_skills(home, moved)
                for r in SKILL_ROOTS:
                    self.assertTrue((home / r / "story").samefile(moved / SHARED / "story"))
                self.assertIn("Setup: 0 changes", self.setup_skills(home, moved))

        # Local alias back to an installed skill cannot cycle under a linked HOME.
        for installer, kind in product(("deploy", "setup"), ("directory", "file")):
            with self.subTest(case="linked_home_cycle", installer=installer, kind=kind), tempfile.TemporaryDirectory() as tmp:
                _, alias = linked_home(tmp)
                minimal_checkout(alias / "dotfiles")
                deploy_skills(alias)
                override = alias / ".agents/skills-local/story"
                symlink(override, "../skills/story") if kind == "directory" else symlink(override / "SKILL.md", "../../skills/story/SKILL.md")
                out = self.run_installer(installer, alias, expected=1)
                self.assertIn("story" if installer == "deploy" else "depends on an installed link", out)
                for r in SKILL_ROOTS:
                    self.assertTrue((alias / r / "story/SKILL.md").is_file(), r)

    def test_held_skill_recovery_lifecycle(self):
        # Held skills keep stale links and update other skills; fixing resumes cleanup.
        for broken in ("directory", "manifest"):
            kept = ("story", "ghost", "retired-skill")
            with self.subTest(case=f"stale_{broken}"), tempfile.TemporaryDirectory() as tmp:
                runs = {}
                for installer in ("deploy", "setup"):
                    home = Path(tmp).resolve() / installer
                    shared, local = minimal_checkout(home / "dotfiles"), home / ".agents/skills-local"
                    skill(shared, "retired-skill")
                    skill(local, "ghost")
                    for r in SKILL_ROOTS:
                        (home / r).mkdir(parents=True)
                    deploy_skills(home)
                    symlink(local / "story/SKILL.md", home / ".agents/skills/story/SKILL.md")
                    shutil.rmtree(local / "ghost")
                    symlink(local / "ghost", home / "missing") if broken == "directory" else symlink(local / "ghost/SKILL.md", home / "missing.md")
                    shutil.rmtree(shared / "retired-skill")
                    skill(shared, "fresh-skill")
                    before = {r: {n: os.readlink(home / r / n) for n in kept} for r in SKILL_ROOTS}
                    out = self.run_installer(installer, home, expected=1)
                    if installer == "deploy":
                        for kw in ("story", "ghost", "deferring"):
                            self.assertIn(kw, out)
                    for r in SKILL_ROOTS:
                        for n in kept:
                            self.assertEqual(os.readlink(home / r / n), before[r][n])
                        for ok in ("fresh-skill", "accelerate"):
                            self.assertTrue((home / r / ok).samefile(shared / ok))
                    runs[("held", installer)] = layout(home)
                    if installer == "deploy":
                        self.assertIn("Setup: 0 changes", self.setup_skills(home, expected=1))
                    shutil.rmtree(local / "story")
                    (local / "ghost").unlink() if broken == "directory" else shutil.rmtree(local / "ghost")
                    out = self.run_installer(installer, home, expected=0)
                    if installer == "deploy":
                        self.assertEqual(out, "")
                    for r in SKILL_ROOTS:
                        self.assertTrue((home / r / "story").samefile(shared / "story"))
                        for gone in ("ghost", "retired-skill"):
                            self.assertFalse(os.path.lexists(home / r / gone))
                    runs[("fixed", installer)] = layout(home)
                self.assertEqual(runs[("held", "deploy")], runs[("held", "setup")])
                self.assertEqual(runs[("fixed", "deploy")], runs[("fixed", "setup")])

        # Missing consumer roots are deferred and legacy consumer roots are kept, then recovered.
        for mode in ("missing", "legacy"):
            with self.subTest(case=f"{mode}_consumers"), tempfile.TemporaryDirectory() as tmp:
                runs = {}
                for installer in ("deploy", "setup"):
                    home = Path(tmp).resolve() / installer
                    shared = minimal_checkout(home / "dotfiles")
                    if mode == "legacy":
                        (home / ".agents/skills").mkdir(parents=True)
                        for r in SKILL_ROOTS[1:]:
                            symlink(home / r, shared)
                    symlink(home / ".agents/skills-local/story/SKILL.md", home / ".claude/skills/story/SKILL.md")
                    out = self.run_installer(installer, home, expected=1)
                    if installer == "deploy":
                        self.assertIn("story", out)
                        self.assertIn("deferring" if mode == "missing" else "legacy", out)
                    self.assertTrue((home / ".agents/skills/accelerate").samefile(shared / "accelerate"))
                    self.assertFalse(os.path.lexists(home / ".agents/skills/story"))
                    for r in SKILL_ROOTS[1:]:
                        if mode == "missing":
                            self.assertFalse(os.path.lexists(home / r.split("/")[0]))
                        else:
                            self.assertEqual(os.readlink(home / r), str(shared))
                    runs[("held", installer)] = layout(home)
                    if installer == "deploy":
                        self.assertIn("Setup: 0 changes", self.setup_skills(home, expected=1))
                    shutil.rmtree(home / ".agents/skills-local/story")
                    out = self.run_installer(installer, home, expected=0)
                    if installer == "deploy":
                        self.assertEqual(out, "")
                    for r in SKILL_ROOTS[1:]:
                        self.assertEqual(os.readlink(home / r), str(home / ".agents/skills"))
                        self.assertTrue((home / r / "story").samefile(shared / "story"))
                    runs[("fixed", installer)] = layout(home)
                self.assertEqual(runs[("held", "deploy")], runs[("held", "setup")])
                self.assertEqual(runs[("fixed", "deploy")], runs[("fixed", "setup")])

        # Local links through any legacy root are checked before removing legacy roots.
        for via in SKILL_ROOTS:
            with self.subTest(case="legacy_local_check", via=via), tempfile.TemporaryDirectory() as tmp:
                _, alias = linked_home(tmp)
                shared = minimal_checkout(alias / "dotfiles")
                for r in SKILL_ROOTS:
                    symlink(alias / r, shared)
                local = alias / ".agents/skills-local/story"
                manifest = local / "SKILL.md"
                symlink(manifest, os.path.relpath(alias / via / "story/SKILL.md", local))
                self.assertIn("legacy", deploy_skills(alias).stderr)
                for r in SKILL_ROOTS:
                    self.assertTrue((alias / r / "story/SKILL.md").is_file() and (alias / r).samefile(shared))
                self.assertIn("Setup: 0 changes", self.setup_skills(alias, expected=1))
                manifest.unlink()
                shutil.copyfile(shared / "story/SKILL.md", alias / "override.md")
                manifest.symlink_to(alias / "override.md")
                self.assertEqual(deploy_skills(alias).stderr, "")
                for r in SKILL_ROOTS:
                    self.assertTrue((alias / r / "story").samefile(local))

    def test_deploy_without_usable_python(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            shared = minimal_checkout(home / "dotfiles")
            deploy_skills(home)
            stub = home / "bin/python3"
            stub.parent.mkdir()
            stub.write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
            stub.chmod(0o755)
            shutil.copyfile(shared / "story/SKILL.md", home / "override.md")
            symlink(home / ".agents/skills-local/story/SKILL.md", home / "override.md")
            skill(shared, "fresh-skill")
            before = snapshot(home / ".agents/skills")
            result = deploy_skills(home, path=f"{stub.parent}{os.pathsep}{os.defpath}")
            self.assertIn("verify", result.stderr)
            self.assertEqual(snapshot(home / ".agents/skills"), before)

    def test_real_shared_catalog_smoke(self):
        with tempfile.TemporaryDirectory() as tmp:
            layouts = []
            expected = {f.parent.name for f in (ROOT / SHARED).glob("*/SKILL.md")}
            for installer in ("deploy", "setup"):
                home = Path(tmp).resolve() / installer
                checkout = home / "dotfiles"
                shutil.copytree(ROOT / SHARED, checkout / SHARED, ignore=shutil.ignore_patterns("__pycache__"))
                if installer == "deploy":
                    self.assertEqual(deploy_skills(home, checkout).stderr, "")
                    self.assertIn("Setup: 0 changes", self.setup_skills(home, checkout))
                else:
                    self.setup_skills(home, checkout)
                layouts.append(layout(home))
            self.assertEqual(layouts[0], layouts[1])
            self.assertEqual(set(layouts[0][".agents/skills"]), expected)


if __name__ == "__main__":
    unittest.main()
