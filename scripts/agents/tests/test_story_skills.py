"""Check workflow skill migrations and the links between shared skills."""

from itertools import product
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[3]
SKILLS = ROOT / "utils/agents/skills"
RETIRED = ("start-story", "finish-story", "address-feedback", "babysit-pr",
           "pr-follow-up", "swarm", "zerg", "audit-skills", "setup-skills")
REPLACEMENTS = ("story", "pull-requests", "accelerate", "manage-skills")


def deploy_skills(home, checkout=None):
    # Source the same functions as deploy.sh without running the installer.
    subprocess.run(
        ["sh", "-eu", "-c", 'fail(){ echo "$1" >&2; exit 1; }\nwarn(){ echo "$1" >&2; }\n'
         '. "$1"\nlink_agent_skills', "sh", ROOT / "scripts/agents/link-skills.sh"],
        cwd=home, check=True, timeout=15,
        env={"HOME": str(home), "DOTFILES_ROOT": str(checkout or home / "dotfiles"), "PATH": os.defpath},
        capture_output=True,
    )


class StorySkillsTests(unittest.TestCase):
    def test_active_skills_and_references(self):
        for name in RETIRED:
            self.assertFalse(os.path.lexists(SKILLS / name), name)
        for name in REPLACEMENTS:
            self.assertTrue((SKILLS / name / "SKILL.md").is_file(), name)

        story_links = set()
        for doc in (*SKILLS.rglob("*"), SKILLS.parent / "README.md", SKILLS.parent / "backlog.md"):
            if doc.suffix not in (".md", ".yaml") or not doc.is_file():
                continue
            text = doc.read_text(encoding="utf-8")
            # Swarm and zerg still name modes.  Only $name invokes a skill directly.
            invocations = set(re.findall(r"\$([\w-]+)", text))
            self.assertEqual(invocations.intersection(RETIRED), set(), str(doc))
            if SKILLS in doc.parents:
                for name in RETIRED:
                    if name not in ("swarm", "zerg"):
                        self.assertNotIn(f"`{name}`", text, str(doc))
            for ref in re.findall(r"\]\(([^)\s]+)\)", text):
                url = urlsplit(ref)
                if url.scheme or url.netloc:
                    continue
                dest = doc.parent / unquote(url.path) if url.path else doc
                if doc == SKILLS / "story/SKILL.md":
                    story_links.add(dest.resolve())
                with self.subTest(source=doc.relative_to(SKILLS.parent), link=ref):
                    self.assertTrue(dest.exists(), str(doc))
                    if url.fragment:
                        headings = re.findall(r"^#+ (.+)$", dest.read_text(encoding="utf-8"), re.M)
                        anchors = [re.sub(r"[^\w -]", "", h.lower()).replace(" ", "-") for h in headings]
                        self.assertIn(unquote(url.fragment), anchors, str(doc))
        for skill in ("pull-requests", "accelerate"):
            self.assertTrue(any(SKILLS / skill in dest.parents for dest in story_links), skill)

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_prunes_only_identifiable_skill_links(self):
        with tempfile.TemporaryDirectory(prefix="skill links ") as tmp:
            home = Path(tmp).resolve()
            shared = home / "dotfiles/utils/agents/skills"
            other = shared.parent / "other" / "foreign"
            retired = shared.parent / "drafts" / "retired"
            for folder in (other, retired, shared / "current"):
                folder.mkdir(parents=True)
                (folder / "SKILL.md").touch()
            roots = (home / ".agents/skills", home / ".claude/skills", home / ".gemini/config/skills")
            for root in roots:
                root.mkdir(parents=True)
                for name, dest in (("foreign", other), ("notes.txt", shared / "notes.txt"),
                                   ("Notes", shared / "Notes"),
                                   ("my-link", shared / "unknown"), ("old", shared / "current"),
                                   ("retired", retired), ("gone", shared / "gone")):
                    (root / name).symlink_to(dest)
            (roots[1] / "custom").symlink_to(roots[0] / "gone")
            deploy_skills(home)
            self.assertTrue((roots[1] / "custom").is_symlink())
            for root in roots:
                for name in ("foreign", "notes.txt", "Notes", "my-link"):
                    self.assertTrue((root / name).is_symlink(), root / name)
                for name in ("old", "retired", "gone"):
                    self.assertFalse(os.path.lexists(root / name), root / name)

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_fails_before_creating_siblings_of_a_blocked_merge_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            parent = home / ".agents"
            parent.mkdir()
            (parent / "skills").write_text("local file", encoding="utf-8")
            with self.assertRaises(subprocess.CalledProcessError):
                deploy_skills(home)
            self.assertFalse(os.path.lexists(parent / "skills-local"))
            self.assertEqual((parent / "skills").read_text(encoding="utf-8"), "local file")

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_does_not_follow_custom_profile_parents(self):
        for name in (".agents", ".claude", ".gemini", ".gemini/config"):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                (shared / "demo").mkdir(parents=True)
                (shared / "demo/SKILL.md").touch()
                foreign = home / "custom"
                skills = foreign / ("config/skills" if name == ".gemini" else "skills")
                skills.mkdir(parents=True)
                (skills / "retired").symlink_to(shared / "retired")
                parent = home / name
                parent.parent.mkdir(parents=True, exist_ok=True)
                parent.symlink_to(foreign)
                if name == ".agents":
                    with self.assertRaises(subprocess.CalledProcessError):
                        deploy_skills(home)
                else:
                    deploy_skills(home)
                self.assertTrue(parent.is_symlink())
                self.assertTrue((skills / "retired").is_symlink())
                self.assertFalse(os.path.lexists(skills / "demo"))

    def setup_skills(self, home, checkout=None, *, expected=0):
        manager = (checkout or home / "dotfiles") / "utils/agents/skills/manage-skills/scripts/manage.py"
        result = subprocess.run(
            [sys.executable, "-IB", manager, "setup"], cwd=home, env={"HOME": str(home), "PATH": os.defpath},
            capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result.stdout

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_setup_and_deploy_share_a_live_checkout_under_a_home_alias(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve() / "home"
            alias = home.parent / "home-alias"
            shutil.copytree(SKILLS, home / "dotfiles/utils/agents/skills")
            alias.symlink_to(home)
            deploy_skills(alias)
            self.assertIn("Setup: 0 changes", self.setup_skills(alias))
            override = alias / ".agents/skills-local/story"
            shutil.copytree(SKILLS / "story", override)
            self.setup_skills(alias)
            self.assertTrue((alias / ".agents/skills/story").samefile(override))
            shutil.rmtree(override)
            self.setup_skills(alias)
            shutil.copytree(SKILLS / "story", override)
            deploy_skills(alias)
            self.assertTrue((alias / ".agents/skills/story").samefile(override))
            self.assertIn("Setup: 0 changes", self.setup_skills(alias))

            # A logical path is also used by deploy.sh after moving the checkout.
            shutil.rmtree(override)
            self.setup_skills(alias)
            moved = alias / "relocated checkout"
            (alias / "dotfiles").rename(moved)
            deploy_skills(alias, moved)
            self.assertIn("Setup: 0 changes", self.setup_skills(alias, moved))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_local_alias_to_installed_skill_cannot_create_a_cycle_under_linked_home(self):
        for installer, link in product(("setup", "deploy"), ("directory", "file")):
            with self.subTest(installer=installer, link=link), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve() / "home"
                alias = home.parent / "home-alias"
                shared = home / "dotfiles/utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                alias.symlink_to(home)
                deploy_skills(alias)
                override = alias / ".agents/skills-local/story"
                if link == "directory":
                    override.symlink_to("../skills/story")
                else:
                    override.mkdir()
                    (override / "SKILL.md").symlink_to("../../skills/story/SKILL.md")
                if installer == "deploy":
                    deploy_skills(alias)
                else:
                    report = self.setup_skills(alias, expected=1)
                    self.assertIn("depends on an installed link", report)
                for root in (".agents/skills", ".claude/skills", ".gemini/config/skills"):
                    self.assertTrue((alias / root / "story/SKILL.md").is_file(), root)

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_legacy_whole_skill_links_under_a_linked_home(self):
        for installer in ("setup", "deploy"):
            with self.subTest(installer=installer), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve() / "home"
                alias = home.parent / "home-alias"
                checkout = alias / "src/dotfiles"
                home.mkdir()
                alias.symlink_to(home)
                shared = checkout / "utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                legacy = shared if installer == "setup" else shared.resolve()
                roots = (alias / ".agents/skills", alias / ".claude/skills", alias / ".gemini/config/skills")
                for root in roots:
                    root.parent.mkdir(parents=True)
                    root.symlink_to(legacy)
                if installer == "deploy":
                    deploy_skills(alias, checkout)
                else:
                    self.setup_skills(alias, checkout)
                self.assertFalse(roots[0].is_symlink())
                for root in roots:
                    self.assertTrue(root.samefile(roots[0]))
                    self.assertTrue((root / "story").samefile(shared / "story"))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_checks_local_links_before_removing_legacy_roots(self):
        consumers = (".agents/skills", ".claude/skills", ".gemini/config/skills")
        for via in consumers:
            with self.subTest(via=via), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve() / "home"
                alias = home.parent / "home-alias"
                shared = home / "dotfiles/utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                alias.symlink_to(home)
                for name in consumers:
                    root = alias / name
                    root.parent.mkdir(parents=True)
                    root.symlink_to(shared)
                local = alias / ".agents/skills-local/story"
                local.mkdir(parents=True)
                manifest = local / "SKILL.md"
                manifest.symlink_to(os.path.relpath(alias / via / "story/SKILL.md", local))
                deploy_skills(alias)
                for name in consumers:
                    self.assertTrue((alias / name / "story/SKILL.md").is_file())
                    self.assertTrue((alias / name).samefile(shared))

                # A link to an independent local definition is safe to install.
                manifest.unlink()
                shutil.copyfile(SKILLS / "story/SKILL.md", alias / "override.md")
                manifest.symlink_to(alias / "override.md")
                deploy_skills(alias)
                for name in consumers:
                    self.assertTrue((alias / name / "story").samefile(local))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_relinks_a_moved_default_checkout(self):
        for use_alias in (False, True):
            with self.subTest(use_alias=use_alias), tempfile.TemporaryDirectory() as tmp:
                self.check_relocated_checkout(Path(tmp).resolve(), use_alias)

    def check_relocated_checkout(self, tmp, use_alias):
        home = tmp / "home"
        relative = Path("utils/agents/skills/story")
        original, moved = home / "dotfiles", home / "relocated checkout"
        (original / relative).mkdir(parents=True)
        (original / relative / "SKILL.md").touch()
        roots = (home / ".agents/skills", home / ".claude/skills", home / ".gemini/config/skills")
        for root in roots:
            root.mkdir(parents=True)
        deploy_skills(home)
        original.rename(moved)
        if use_alias:
            alias = tmp / "home-alias"
            alias.symlink_to(home)
            home = alias
        deploy_skills(home, moved)
        for root in roots:
            self.assertTrue((root / "story").samefile(moved / relative))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_migration(self):
        for whole_roots, overrides in product((False, True), repeat=2):
            case = self.subTest(whole_roots=whole_roots, overrides=overrides)
            with case, tempfile.TemporaryDirectory(prefix="story skills ") as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                local = home / ".agents/skills-local"
                merged = home / ".agents/skills"
                consumers = [home / ".claude/skills", home / ".gemini/config/skills"]
                foreign = home / "package"
                foreign.mkdir()
                local_names = ("address-feedback", "pr-follow-up") if overrides else ()
                foreign_names = ("babysit-pr", "swarm") if overrides else ()
                # Retiring a shared name must not remove someone else's copy.
                preserved = {name: local / name for name in local_names}
                for directory in preserved.values():
                    directory.mkdir(parents=True)
                preserved.update({name: foreign for name in foreign_names})
                roots = [merged, *consumers]
                for root in ([merged] if whole_roots else roots):
                    root.mkdir(parents=True)
                    (root / "vendor").symlink_to(foreign)
                    for name in foreign_names:
                        (root / name).symlink_to(foreign)
                # An upgrade keeps the existing pull-requests directory and adds accelerate.
                previous = (*RETIRED, "pull-requests")
                for name in previous:
                    (shared / name).mkdir(parents=True)
                deploy_skills(home)
                for root in roots:
                    self.assertEqual(root.is_symlink(), whole_roots and root in consumers)
                    for name in previous:
                        self.assertTrue((root / name).samefile(preserved.get(name, shared / name)))

                for name in RETIRED:
                    (shared / name).rmdir()
                for name in REPLACEMENTS:
                    shutil.copytree(SKILLS / name, shared / name, dirs_exist_ok=True)
                override = local / "accelerate"
                override.mkdir()
                for use_local in (True, True, False):
                    if not use_local:
                        override.rmdir()
                    deploy_skills(home)
                    for root in roots:
                        self.assertTrue((root / "vendor").samefile(foreign))
                        for name in RETIRED:
                            if name in preserved:
                                self.assertTrue((root / name).samefile(preserved[name]))
                            else:
                                self.assertFalse(os.path.lexists(root / name), root / name)
                        for name in REPLACEMENTS:
                            expected = override if use_local and name == override.name else shared / name
                            self.assertTrue((root / name).samefile(expected))


if __name__ == "__main__":
    unittest.main()
