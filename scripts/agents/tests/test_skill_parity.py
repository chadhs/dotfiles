"""Verify POSIX deploy.sh and manage.py setup agree across edge cases."""

from contextlib import contextmanager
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
    write_file,
)

SKILL_ROOTS = (".agents/skills", ".claude/skills", ".gemini/config/skills")
PROFILE_PATHS = (".agents", ".claude", ".gemini", ".gemini/config", *SKILL_ROOTS)
SHARED_PREFIX = f"~/dotfiles/{SHARED}"
ABSENT, PRESENT = object(), object()


def layout(home):
    prefix = str(home)

    def entry(path):
        if path.is_symlink():
            return ("link", os.readlink(path).replace(prefix, "~"))
        return "dir" if path.is_dir() else ("file" if path.exists() else None)

    return {
        rel: (
            {child.name: entry(child) for child in (home / rel).iterdir()}
            if rel.endswith("skills") and (home / rel).is_dir() and not (home / rel).is_symlink()
            else entry(home / rel)
        )
        for rel in PROFILE_PATHS
    }


def as_tuple(value):
    return () if not value else ((value,) if isinstance(value, str) else tuple(value))


def link_roots(home, dst, name=None, roots=SKILL_ROOTS):
    for root in roots:
        symlink(home / root / name if name else home / root, dst)


def all_roots(entries, extra=None):
    merged = {root: dict(entries) for root in SKILL_ROOTS}
    for root, items in (extra or {}).items():
        merged[root].update(items)
    return merged


@unittest.skipIf(WINDOWS, "POSIX deployment only")
class SkillParityTests(unittest.TestCase):
    def setUp(self):
        self._seen = set()

    @contextmanager
    def sandbox(self, case, *, linked=False, checkout="dotfiles", **tags):
        with self.subTest(case=case, **tags), tempfile.TemporaryDirectory() as tmp:
            real = Path(tmp).resolve() / "home"
            real.mkdir()
            if linked:
                home = real.parent / "home-alias"
                home.symlink_to(real)
            else:
                home = real
            root = home / checkout
            yield home, root, minimal_checkout(root)

    def run_installer(self, installer, home, checkout=None, *,
                      deploy_root=None, path=os.defpath, expected=0):
        if installer == "deploy":
            return deploy_skills(home, deploy_root if deploy_root is not None else checkout,
                                 path=path).stderr
        if installer == "setup":
            root = Path(checkout) if checkout is not None else Path(home) / "dotfiles"
            res = run_manage(
                root / SHARED / "manage-skills/scripts/manage.py", "setup",
                env={"HOME": str(home), "PATH": os.defpath}, cwd=home, timeout=15,
            )
            if expected is not None:
                self.assertEqual(res.returncode, expected, res.stdout)
            return res.stdout
        raise ValueError(f"unknown installer: {installer}")

    def assert_zero_changes(self, home, checkout=None, *, expected=0):
        report = self.run_installer("setup", home, checkout, expected=expected)
        self.assertIn("Setup: 0 changes", report)

    def assert_same_skill(self, home, name, target, roots=SKILL_ROOTS):
        for root in roots:
            self.assertTrue((home / root / name).samefile(target), root)

    def assert_layout(self, actual, expected):
        for path, want in expected.items():
            if isinstance(want, dict):
                self.assertIsInstance(actual[path], dict, path)
                for key, val in want.items():
                    if val is ABSENT:
                        self.assertNotIn(key, actual[path], f"{path}/{key}")
                    elif val is PRESENT:
                        self.assertIn(key, actual[path], f"{path}/{key}")
                    else:
                        self.assertEqual(actual[path].get(key), val, f"{path}/{key}")
            else:
                self.assertEqual(actual[path], want, path)

    def make_checkout_path(self, home, mode):
        if mode == "dotfiles":
            return home / "dotfiles"
        if mode == "aliased":
            return home / "src/dotfiles"
        if mode == "logical":
            (home / "data/code").mkdir(parents=True)
            symlink(home / "code", home / "data/code")
            return home / "code/dotfiles"
        raise ValueError(f"unknown checkout mode: {mode}")

    def check_parity(self, label, prepare, *, held=(), warn=(), status=1, checkout="dotfiles",
                     unchanged=None, keep=None, expect=None, repair=None):
        self.assertNotIn(label, self._seen)
        self._seen.add(label)
        # When deploy leaves state unchanged, setup on the same sandbox proves parity too.
        single = unchanged is not None and repair is None
        installers = ("deploy",) if single else ("deploy", "setup")
        with self.subTest(case=label), tempfile.TemporaryDirectory() as tmp:
            runs = {}
            for installer in installers:
                home = Path(tmp).resolve() / installer
                root = self.make_checkout_path(home, checkout)
                shared = minimal_checkout(root)
                local = home / ".agents/skills-local"
                guarded = (local, local / "mine", local / "story/SKILL.md", home / "locked")
                try:
                    prepare(home, shared, local)
                    checkout_before = snapshot(root)
                    watch = unchanged or keep
                    before = (snapshot(home / watch), layout(home)) if watch else None
                    out = self.run_installer(installer, home, root, expected=None)
                    if installer == "deploy":
                        warns = as_tuple(warn)
                        for kw in warns:
                            self.assertIn(kw, out)
                        if not warns:
                            self.assertEqual(out, "")
                        for name in as_tuple(held):
                            self.assertIn(f"agent skill {name} ", out)
                        if not held:
                            self.assertNotIn("leaving agent skill ", out)
                    self.assertEqual(snapshot(root), checkout_before)
                    if watch:
                        self.assertEqual(snapshot(home / watch), before[0])
                        if unchanged is not None:
                            self.assertEqual(layout(home), before[1])
                    runs[("initial", installer)] = layout(home)
                    if installer == "deploy":
                        self.assert_zero_changes(home, root, expected=status)
                        self.assertEqual(snapshot(root), checkout_before)
                        if unchanged is not None:
                            self.assertEqual((snapshot(home / watch), layout(home)), before)
                    if repair is not None:
                        repair[0](home, shared, local)
                        out = self.run_installer(installer, home, root, expected=0)
                        if installer == "deploy":
                            self.assertEqual(out, "")
                            self.assert_zero_changes(home, root, expected=0)
                        self.assertEqual(snapshot(root), checkout_before)
                        runs[("repaired", installer)] = layout(home)
                finally:
                    for path in guarded:
                        if os.path.lexists(path) and not path.is_symlink():
                            path.chmod(0o755)
            if len(installers) == 2:
                self.assertEqual(runs[("initial", "deploy")], runs[("initial", "setup")])
            if expect:
                self.assert_layout(runs[("initial", "deploy")], expect)
            if repair is not None:
                self.assertEqual(runs[("repaired", "deploy")], runs[("repaired", "setup")])
                self.assert_layout(runs[("repaired", "deploy")], repair[1])

    def test_alias_and_legacy_root_parity(self):
        self.check_parity(
            "node_modules", lambda _h, _s, l: (l / "node_modules/left-pad").mkdir(parents=True),
            status=0,
        )
        for label, merge_target, claude_target in (
            ("dotfiles_alias", f"~/dotfiles/{SHARED}/", f"~/dotfiles/{SHARED}/"),
            ("dotted_alias", f"~/./dotfiles//{SHARED}/.", "~/.agents/./skills/"),
        ):
            def prepare_alias(home, shared, _local, mt=merge_target, ct=claude_target):
                symlink(home / "dotfiles", shared.parents[2])
                symlink(home / ".agents/skills", mt.replace("~", str(home)))
                symlink(home / ".claude/skills", ct.replace("~", str(home)))
            self.check_parity(label, prepare_alias, status=0, checkout="aliased")

        def other_alias(home, shared, _local):
            symlink(home / "myskills", shared)
            link_roots(home, home / "myskills", roots=SKILL_ROOTS[:2])

        for label, prepare, checkout in (
            ("other_alias", other_alias, "aliased"),
            ("logical_checkout", lambda h, s, _l: symlink(h / ".agents/skills", s), "logical"),
            ("double_slash", lambda h, s, _l: symlink(h / ".agents/skills", f"/{s}"), "dotfiles"),
        ):
            self.check_parity(label, prepare, warn="custom", checkout=checkout, unchanged=".")

        def missing_manager(home, shared, _local):
            (shared / "manage-skills/SKILL.md").rename(shared / "manage-skills/SKILL.md.off")
            symlink(home / ".agents/skills/story", shared / "story")
        self.check_parity("missing_manager", missing_manager, warn="verify", unchanged=".")

        def legacy_trailing_slash(home, shared, local, *, blocked=False):
            link_roots(home, f"{shared}/", roots=SKILL_ROOTS[:2])
            symlink(home / ".gemini/config/skills", f"{home}/.agents/skills/")
            if blocked:
                (local / "wip").mkdir(parents=True)
        self.check_parity(
            "legacy_trailing_slash", legacy_trailing_slash, status=0,
            expect={".gemini/config/skills": ("link", "~/.agents/skills/")},
        )
        self.check_parity(
            "legacy_trailing_slash_blocked",
            lambda h, s, l: legacy_trailing_slash(h, s, l, blocked=True),
            held="wip", warn="legacy", unchanged=".",
        )

    def test_custom_paths_and_local_catalog_parity(self):
        for kind, setup_custom in (
            ("parent_link", lambda h: symlink(h / ".agents", h / "custom")),
            ("parent_file", lambda h: write_file(h / ".agents", "custom")),
            ("merge_link", lambda h: symlink(h / ".agents/skills", h / "custom/skills")),
            ("merge_file", lambda h: write_file(h / ".agents/skills", "custom")),
            ("broken_merge_link", lambda h: symlink(h / ".agents/skills", h / "missing")),
        ):
            def prepare_custom(home, shared, _local, fn=setup_custom):
                symlink(home / "custom/skills/retired", shared / "retired")
                fn(home)
            self.check_parity(f"custom_{kind}", prepare_custom, warn="custom", unchanged=".")

        for rel, sub in (
            (".claude", "skills/retired"),
            (".gemini", "config/skills/retired"),
            (".gemini/config", "skills/retired"),
        ):
            def prepare_parent(home, shared, _local, r=rel, s=sub):
                symlink(home / "custom" / s, shared / "retired")
                symlink(home / r, home / "custom")
            self.check_parity(f"profile_parent_{rel}", prepare_parent, warn="custom", keep="custom")

        def link_to_file(home, local):
            write_file(home / "notes.txt", "notes")
            symlink(local, home / "notes.txt")

        for kind, setup_local in (
            ("file", lambda _h, l: write_file(l, "notes")),
            ("dangling", lambda h, l: symlink(l, h / "missing")),
            ("link_to_file", link_to_file),
        ):
            self.check_parity(
                f"local_{kind}", lambda h, _s, l, fn=setup_local: fn(h, l),
                warn="not a directory", unchanged=".",
            )

    def test_held_and_permission_parity(self):
        def held_override(home, shared, local):
            skill(shared, "fresh-skill")
            symlink(home / ".agents/skills/story", shared / "story")
            symlink(home / ".agents/skills/retired-skill", shared / "retired-skill")
            (local / "story").mkdir(parents=True)
        self.check_parity(
            "held_override", held_override, held="story", warn="deferring",
            expect={".claude": None, ".agents/skills": {"retired-skill": PRESENT}},
        )

        for label, via in (
            ("installed_dependency", ".agents/skills"),
            ("consumer_dependency", ".claude/skills"),
        ):
            def prepare_dep(home, shared, local, root=via):
                symlink(home / root / "story", shared / "story")
                symlink(local / "story/SKILL.md", home / root / "story/SKILL.md")
                if root != ".agents/skills":
                    symlink(home / ".agents/skills/story", local / "story")
            self.check_parity(label, prepare_dep, held="story", warn="deferring")

        incomplete_expect = all_roots(
            {"fresh-skill": PRESENT, "accelerate": ("link", f"{SHARED_PREFIX}/accelerate")}
        )
        for kind, break_it in (
            ("empty", lambda _s, l: (l / "accelerate").mkdir(parents=True)),
            ("manifest_dir", lambda _s, l: (l / "accelerate/SKILL.md").mkdir(parents=True)),
            ("shared", lambda s, _l: (s / "accelerate/SKILL.md").unlink()),
        ):
            def prepare_incomplete(home, shared, local, fn=break_it):
                link_roots(home, shared / "accelerate", "accelerate")
                fn(shared, local)
                skill(shared, "fresh-skill")
            self.check_parity(
                f"incomplete_{kind}", prepare_incomplete,
                held="accelerate", warn="deferring", expect=incomplete_expect,
            )

        if os.geteuid() == 0:
            return

        def locked_link(home, _shared, local):
            (home / "locked/mine").mkdir(parents=True)
            symlink(local / "mine", home / "locked/mine")
            (home / "locked").chmod(0)

        def installed_locked_skill(home, _shared, local):
            skill(local, "mine")
            symlink(home / ".agents/skills/mine", local / "mine")
            symlink(home / ".claude/skills/mine", home / ".agents/skills/mine")
            (local / "mine").chmod(0)

        def unreadable_definition(home, shared, local):
            symlink(home / ".agents/skills/story", shared / "story")
            (skill(local, "story") / "SKILL.md").chmod(0)

        for label, held, prepare in (
            ("locked_link", "mine", locked_link),
            ("installed_locked_skill", "mine", installed_locked_skill),
            ("unreadable_definition", "story", unreadable_definition),
        ):
            self.check_parity(label, prepare, held=held, warn="deferring")

        for label, mode in (("unsearchable_catalog", 0o444), ("unreadable_catalog", 0)):
            def prepare_locked(home, _shared, local, m=mode):
                skill(local, "mine")
                link_roots(home, local / "mine", "mine")
                local.chmod(m)
            self.check_parity(label, prepare_locked, warn="verify", unchanged=".agents/skills")

    def test_prune_identifiable_parity(self):
        def prepare(home, shared, _local):
            other = skill(shared.parent / "other", "foreign")
            retired = skill(shared.parent / "drafts", "retired")
            for name, dst in (
                ("accelerate", other), ("foreign", other),
                ("notes.txt", shared / "notes.txt"), ("Notes", shared / "Notes"),
                ("my-link", shared / "unknown"), ("old", shared / "story"),
                ("retired", retired), ("gone", shared / "gone"),
            ):
                link_roots(home, dst, name)
            symlink(home / ".claude/skills/custom", home / ".agents/skills/gone")

        self.check_parity(
            "prune_identifiable", prepare,
            expect=all_roots(
                {
                    "accelerate": ("link", "~/dotfiles/utils/agents/other/foreign"),
                    "foreign": PRESENT, "notes.txt": PRESENT, "Notes": PRESENT, "my-link": PRESENT,
                    "old": ABSENT, "retired": ABSENT, "gone": ABSENT,
                },
                {".claude/skills": {"custom": PRESENT}},
            ),
        )

    def test_held_skill_recovery_parity(self):
        stale_expect = all_roots(
            {
                "ghost": ("link", "~/.agents/skills/ghost"),
                **{
                    name: ("link", f"{SHARED_PREFIX}/{name}")
                    for name in ("story", "retired-skill", "fresh-skill", "accelerate")
                },
            },
            {".agents/skills": {"ghost": ("link", "~/.agents/skills-local/ghost")}},
        )
        stale_repaired = all_roots(
            {"story": ("link", f"{SHARED_PREFIX}/story"), "ghost": ABSENT, "retired-skill": ABSENT}
        )
        for broken, break_ghost, clear_ghost in (
            ("directory", lambda h, l: symlink(l / "ghost", h / "missing"),
             lambda l: (l / "ghost").unlink()),
            ("manifest", lambda h, l: symlink(l / "ghost/SKILL.md", h / "missing.md"),
             lambda l: shutil.rmtree(l / "ghost")),
        ):
            def prepare_stale(home, shared, local, fn=break_ghost):
                skill(shared, "retired-skill")
                skill(local, "ghost")
                for root in SKILL_ROOTS:
                    (home / root).mkdir(parents=True)
                deploy_skills(home)
                symlink(local / "story/SKILL.md", home / ".agents/skills/story/SKILL.md")
                shutil.rmtree(local / "ghost")
                fn(home, local)
                shutil.rmtree(shared / "retired-skill")
                skill(shared, "fresh-skill")

            def repair_stale(_home, _shared, local, fn=clear_ghost):
                shutil.rmtree(local / "story")
                fn(local)

            self.check_parity(
                f"stale_{broken}", prepare_stale,
                held=("story", "ghost"), warn=("story", "ghost", "deferring"),
                expect=stale_expect, repair=(repair_stale, stale_repaired),
            )

        consumer_repaired = {
            ".claude/skills": ("link", "~/.agents/skills"),
            ".gemini/config/skills": ("link", "~/.agents/skills"),
            ".agents/skills": {"story": ("link", f"{SHARED_PREFIX}/story")},
        }
        for label, legacy, warn_word, roots_expect in (
            ("missing_consumers", False, "deferring", {".claude": None, ".gemini": None}),
            ("legacy_consumers", True, "legacy", {
                ".claude/skills": ("link", SHARED_PREFIX),
                ".gemini/config/skills": ("link", SHARED_PREFIX),
            }),
        ):
            def prepare_consumers(home, shared, local, leg=legacy):
                if leg:
                    (home / ".agents/skills").mkdir(parents=True)
                    link_roots(home, shared, roots=SKILL_ROOTS[1:])
                symlink(local / "story/SKILL.md", home / ".claude/skills/story/SKILL.md")
            self.check_parity(
                label, prepare_consumers, held="story", warn=("story", warn_word),
                expect={**roots_expect, ".agents/skills": {"accelerate": PRESENT, "story": ABSENT}},
                repair=(lambda _h, _s, l: shutil.rmtree(l / "story"), consumer_repaired),
            )

    def test_deploy_only_safeguards(self):
        # Deploy preserves a real user skill directory while still linking sibling skills.
        with self.sandbox("real_skill_directory") as (home, checkout, _shared):
            real = skill(home / ".agents/skills", "council", "User local")
            before_checkout, before_real = snapshot(checkout), snapshot(real)
            self.assertEqual(deploy_skills(home, checkout).stderr, "")
            self.assertEqual(snapshot(checkout), before_checkout)
            self.assertEqual(snapshot(real), before_real)
            self.assert_layout(
                layout(home),
                {".agents/skills": {"council": "dir", "story": ("link", f"{SHARED_PREFIX}/story")}},
            )

        # Deploy refuses to rewrite installed links when python3 cannot verify overrides.
        with self.sandbox("without_usable_python") as (home, checkout, shared):
            symlink(home / ".agents/skills/story", shared / "story")
            stub = home / "bin/python3"
            write_file(stub, "#!/bin/sh\nexit 1\n")
            stub.chmod(0o755)
            shutil.copyfile(shared / "story/SKILL.md", home / "override.md")
            symlink(home / ".agents/skills-local/story/SKILL.md", home / "override.md")
            skill(shared, "fresh-skill")
            before_checkout = snapshot(checkout)
            before_skills = snapshot(home / ".agents/skills"), layout(home)
            path = f"{stub.parent}{os.pathsep}{os.defpath}"
            out = deploy_skills(home, checkout, path=path).stderr
            self.assertIn("verify", out)
            self.assertNotIn("leaving agent skill ", out)
            self.assertEqual(snapshot(checkout), before_checkout)
            self.assertEqual((snapshot(home / ".agents/skills"), layout(home)), before_skills)

    def test_path_spelling_and_relocation_parity(self):
        # Trailing-slash symlinked HOME with legacy link and double deploy idempotency.
        for installer in ("deploy", "setup"):
            with self.sandbox("trailing_slash_legacy", linked=True, installer=installer) as (
                alias, checkout, shared
            ):
                spelled = f"{alias}/"
                symlink(alias / ".agents/skills", f"{spelled}/dotfiles/{SHARED}")
                for _ in range(2 if installer == "deploy" else 1):
                    out = self.run_installer(
                        installer, spelled, checkout, deploy_root=f"{spelled}/dotfiles"
                    )
                    if installer == "deploy":
                        self.assertEqual(out, "")
                self.assertFalse((alias / ".agents/skills").is_symlink())
                self.assert_same_skill(alias, "story", shared / "story")
                self.assert_zero_changes(spelled, checkout)

        # Pre-existing "//" links repaired and pruned, with and without a symlinked HOME.
        for installer, linked in product(("deploy", "setup"), (False, True)):
            with self.sandbox("double_slash_links", linked=linked, installer=installer,
                              linked_home=linked) as (home, checkout, shared):
                spelled = f"{home}/"
                symlink(home / ".agents/skills/story", f"{spelled}/.agents/skills-local/story")
                symlink(home / ".claude/skills/story", f"{spelled}/.agents/skills/story")
                symlink(home / ".agents/skills/retired", f"{spelled}/.agents/skills-local/retired")
                self.run_installer(installer, spelled, checkout, deploy_root=f"{spelled}/dotfiles")
                self.assert_same_skill(home, "story", shared / "story", SKILL_ROOTS[:2])
                self.assertFalse(os.path.lexists(home / ".agents/skills/retired"))
                self.assert_zero_changes(spelled, checkout)

        # Legacy whole-catalog links under a symlinked HOME (logical and physical targets).
        for installer, physical in product(("deploy", "setup"), (False, True)):
            with self.sandbox("linked_home_legacy", linked=True, checkout="src/dotfiles",
                              installer=installer, physical=physical) as (alias, checkout, shared):
                link_roots(alias, shared.resolve() if physical else shared)
                self.run_installer(installer, alias, checkout)
                self.assertFalse((alias / ".agents/skills").is_symlink())
                for root in SKILL_ROOTS:
                    self.assertTrue((alias / root).samefile(alias / ".agents/skills"))
                self.assert_same_skill(alias, "story", shared / "story")

        # Live checkout shared under a HOME alias, plus relocating the default checkout.
        for use_alias in (False, True):
            with self.sandbox("relocated_checkout", linked=use_alias,
                              use_alias=use_alias) as (home, original, _shared):
                moved = home / "relocated checkout"
                for root in SKILL_ROOTS:
                    (home / root).mkdir(parents=True)
                deploy_skills(home)
                if use_alias:
                    self.assert_zero_changes(home)
                    for installer in ("setup", "deploy"):
                        override = skill(home / ".agents/skills-local", "story")
                        self.run_installer(installer, home)
                        self.assertTrue((home / ".agents/skills/story").samefile(override))
                        if installer == "deploy":
                            self.assert_zero_changes(home)
                        shutil.rmtree(override)
                        self.run_installer("setup", home)
                original.rename(moved)
                deploy_skills(home, moved)
                self.assert_same_skill(home, "story", moved / SHARED / "story")
                self.assert_zero_changes(home, moved)

        # Local alias back to an installed skill cannot cycle under a linked HOME.
        for installer, kind in product(("deploy", "setup"), ("directory", "file")):
            with self.sandbox("linked_home_cycle", linked=True,
                              installer=installer, kind=kind) as (alias, _checkout, _shared):
                deploy_skills(alias)
                override = alias / ".agents/skills-local/story"
                if kind == "directory":
                    symlink(override, "../skills/story")
                else:
                    symlink(override / "SKILL.md", "../../skills/story/SKILL.md")
                out = self.run_installer(installer, alias, expected=1)
                self.assertIn("story" if installer == "deploy" else "depends on an installed link",
                              out)
                for root in SKILL_ROOTS:
                    self.assertTrue((alias / root / "story/SKILL.md").is_file(), root)

        # Local links through any legacy root are checked before removing legacy roots.
        for via in SKILL_ROOTS:
            with self.sandbox("legacy_local_check", linked=True, via=via) as (
                alias, _checkout, shared
            ):
                link_roots(alias, shared)
                local = alias / ".agents/skills-local/story"
                manifest = local / "SKILL.md"
                symlink(manifest, os.path.relpath(alias / via / "story/SKILL.md", local))
                self.assertIn("legacy", deploy_skills(alias).stderr)
                for root in SKILL_ROOTS:
                    self.assertTrue((alias / root / "story/SKILL.md").is_file())
                    self.assertTrue((alias / root).samefile(shared))
                self.assert_zero_changes(alias, expected=1)
                manifest.unlink()
                shutil.copyfile(shared / "story/SKILL.md", alias / "override.md")
                manifest.symlink_to(alias / "override.md")
                self.assertEqual(deploy_skills(alias).stderr, "")
                self.assert_same_skill(alias, "story", local)

    def test_real_shared_catalog_smoke(self):
        with tempfile.TemporaryDirectory() as tmp:
            layouts = []
            expected = {f.parent.name for f in (ROOT / SHARED).glob("*/SKILL.md")}
            for installer in ("deploy", "setup"):
                home = Path(tmp).resolve() / installer
                checkout = home / "dotfiles"
                shutil.copytree(
                    ROOT / SHARED, checkout / SHARED,
                    ignore=shutil.ignore_patterns("__pycache__"),
                )
                if installer == "deploy":
                    self.assertEqual(deploy_skills(home, checkout).stderr, "")
                    self.assert_zero_changes(home, checkout)
                else:
                    self.run_installer("setup", home, checkout)
                layouts.append(layout(home))
            self.assertEqual(layouts[0], layouts[1])
            self.assertEqual(set(layouts[0][".agents/skills"]), expected)


if __name__ == "__main__":
    unittest.main()
