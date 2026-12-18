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


def deploy_skills(home, checkout=None, path=os.defpath):
    # Source the same functions as deploy.sh without running the installer.
    return subprocess.run(
        ["sh", "-eu", "-c", 'fail(){ echo "$1" >&2; exit 1; }\nwarn(){ echo "$1" >&2; }\n'
         '. "$1"\nlink_agent_skills', "sh", ROOT / "scripts/agents/link-skills.sh"],
        cwd=home, check=True, timeout=15,
        env={"HOME": str(home), "DOTFILES_ROOT": str(checkout or home / "dotfiles"), "PATH": path},
        capture_output=True, text=True,
    )


def add_manager(shared):
    """Deploy, like setup, verifies nothing without the manage-skills definition."""
    (shared / "manage-skills").mkdir(parents=True, exist_ok=True)
    (shared / "manage-skills/SKILL.md").touch()


def snapshot(root):
    """Record every entry below root without following links."""
    state = {}
    for folder, dirs, files in os.walk(root):
        for name in (*dirs, *files):
            path = Path(folder, name)
            if path.is_symlink():
                state[path.relative_to(root)] = ("link", os.readlink(path))
            elif path.is_dir():
                state[path.relative_to(root)] = ("dir",)
            else:
                state[path.relative_to(root)] = ("file", path.read_bytes())
    return state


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
            add_manager(shared)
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
    def test_deploy_skips_before_creating_siblings_of_a_blocked_merge_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            parent = home / ".agents"
            parent.mkdir()
            (parent / "skills").write_text("local file", encoding="utf-8")
            add_manager(home / "dotfiles/utils/agents/skills")
            result = deploy_skills(home)
            self.assertIn("custom skills file", result.stderr)
            self.assertFalse(os.path.lexists(parent / "skills-local"))
            self.assertFalse(os.path.lexists(home / ".claude"))
            self.assertEqual((parent / "skills").read_text(encoding="utf-8"), "local file")

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_skips_skill_links_under_a_custom_agents_root(self):
        for case in ("parent link", "parent file", "merge link", "merge file", "broken merge link"):
            with self.subTest(case=case), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                (shared / "demo").mkdir(parents=True)
                (shared / "demo/SKILL.md").touch()
                custom = home / "custom"
                (custom / "skills").mkdir(parents=True)
                agents = home / ".agents"
                if case == "parent link":
                    agents.symlink_to(custom)
                elif case == "parent file":
                    agents.write_text("custom", encoding="utf-8")
                else:
                    agents.mkdir()
                    merged = agents / "skills"
                    if case == "merge link":
                        merged.symlink_to(custom / "skills")
                    elif case == "merge file":
                        merged.write_text("custom", encoding="utf-8")
                    else:
                        merged.symlink_to(home / "missing")
                before = snapshot(home)
                result = deploy_skills(home)
                self.assertIn("leaving agent skills unchanged", result.stderr)
                self.assertEqual(snapshot(home), before)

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
                result = deploy_skills(home)
                if name == ".agents":
                    self.assertIn("custom link or file", result.stderr)
                    self.assertFalse(os.path.lexists(home / ".claude"))
                self.assertTrue(parent.is_symlink())
                self.assertTrue((skills / "retired").is_symlink())
                self.assertFalse(os.path.lexists(skills / "demo"))

    def setup_skills(self, home, checkout=None, *, expected=0):
        manager = (checkout or home / "dotfiles") / "utils/agents/skills/manage-skills/scripts/manage.py"
        result = subprocess.run(
            [sys.executable, "-IB", manager, "setup"], cwd=home, env={"HOME": str(home), "PATH": os.defpath},
            capture_output=True, text=True, timeout=15,
        )
        if expected is not None:
            self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result.stdout

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_and_setup_agree_on_held_and_ignored_sources(self):
        def held_override(home, checkout):
            # An empty override is held.  The stale link waits and no consumer root appears.
            shared = checkout / "utils/agents/skills"
            merged = home / ".agents/skills"
            (shared / "fresh-skill").mkdir()
            (shared / "fresh-skill/SKILL.md").write_text(
                "---\nname: fresh-skill\ndescription: A new skill.\n---\nUse it.\n", encoding="utf-8")
            merged.mkdir(parents=True)
            (merged / "story").symlink_to(shared / "story")
            (merged / "retired-skill").symlink_to(shared / "retired-skill")
            (home / ".agents/skills-local/story").mkdir(parents=True)

        def node_modules(home, checkout):
            (home / ".agents/skills-local/node_modules/left-pad").mkdir(parents=True)

        def dotfiles_alias(home, checkout):
            (home / "dotfiles").symlink_to(checkout)
            legacy = home / "dotfiles/utils/agents/skills"
            for name in (".agents/skills", ".claude/skills"):
                (home / name).parent.mkdir(parents=True)
                (home / name).symlink_to(f"{legacy}/")

        def other_alias(home, checkout):
            # Setup only recognizes ~/dotfiles, so both installers keep this alias.
            (home / "myskills").symlink_to(checkout / "utils/agents/skills")
            for name in (".agents/skills", ".claude/skills"):
                (home / name).parent.mkdir(parents=True)
                (home / name).symlink_to(home / "myskills")

        def missing_manager(home, checkout):
            shared = checkout / "utils/agents/skills"
            (shared / "manage-skills/SKILL.md").rename(shared / "manage-skills/SKILL.md.off")
            (home / ".agents/skills").mkdir(parents=True)
            (home / ".agents/skills/story").symlink_to(shared / "story")

        def unreadable_definition(home, checkout):
            shared = checkout / "utils/agents/skills"
            (home / ".agents/skills").mkdir(parents=True)
            (home / ".agents/skills/story").symlink_to(shared / "story")
            override = home / ".agents/skills-local/story"
            shutil.copytree(shared / "story", override)
            (override / "SKILL.md").chmod(0)

        def installed_dependency(home, checkout):
            shared = checkout / "utils/agents/skills"
            (home / ".agents/skills").mkdir(parents=True)
            (home / ".agents/skills/story").symlink_to(shared / "story")
            override = home / ".agents/skills-local/story"
            override.mkdir(parents=True)
            (override / "SKILL.md").symlink_to(home / ".agents/skills/story/SKILL.md")

        def unsearchable_catalog(home, checkout):
            local = home / ".agents/skills-local"
            shutil.copytree(checkout / "utils/agents/skills/story", local / "mine")
            text = (local / "mine/SKILL.md").read_text(encoding="utf-8")
            (local / "mine/SKILL.md").write_text(text.replace("name: story", "name: mine"), encoding="utf-8")
            (home / ".agents/skills").mkdir(parents=True)
            (home / ".agents/skills/mine").symlink_to(local / "mine")
            local.chmod(0o444)  # listable but not searchable

        def consumer_dependency(home, checkout):
            # The held override resolves through Claude's mirror, which must stay put.
            shared = checkout / "utils/agents/skills"
            for root in (".agents/skills", ".claude/skills"):
                (home / root).mkdir(parents=True)
            (home / ".claude/skills/story").symlink_to(shared / "story")
            override = home / ".agents/skills-local/story"
            override.mkdir(parents=True)
            (override / "SKILL.md").symlink_to(home / ".claude/skills/story/SKILL.md")
            (home / ".agents/skills/story").symlink_to(override)

        def locked_link(home, checkout):
            # Python before 3.13 raises instead of reporting this link as unusable.
            locked = home / "locked"
            (locked / "mine").mkdir(parents=True)
            (home / ".agents/skills-local").mkdir(parents=True)
            (home / ".agents/skills-local/mine").symlink_to(locked / "mine")
            locked.chmod(0)

        def installed_locked_skill(home, checkout):
            # An installed local skill whose folder becomes unsearchable is held.
            local = home / ".agents/skills-local"
            shutil.copytree(checkout / "utils/agents/skills/story", local / "mine")
            text = (local / "mine/SKILL.md").read_text(encoding="utf-8")
            (local / "mine/SKILL.md").write_text(text.replace("name: story", "name: mine"), encoding="utf-8")
            for root in (".agents/skills", ".claude/skills"):
                (home / root).mkdir(parents=True)
            (home / ".agents/skills/mine").symlink_to(local / "mine")
            (home / ".claude/skills/mine").symlink_to(home / ".agents/skills/mine")
            (local / "mine").chmod(0)

        def double_slash(home, checkout):
            # abspath keeps two leading slashes, so setup treats this spelling as custom.
            (home / ".agents").mkdir()
            (home / ".agents/skills").symlink_to(f"/{checkout}/utils/agents/skills")

        def dotted_alias(home, checkout):
            (home / "dotfiles").symlink_to(checkout)
            (home / ".agents").mkdir()
            (home / ".agents/skills").symlink_to(f"{home}/./dotfiles//utils/agents/skills/.")
            # A consumer already linked to the merge directory, spelled loosely.
            (home / ".claude").mkdir()
            (home / ".claude/skills").symlink_to(f"{home}/.agents/./skills/")

        def logical_checkout(home, checkout):
            # Setup only knows the physical checkout, so a logical spelling stays custom.
            (home / ".agents").mkdir()
            (home / ".agents/skills").symlink_to(checkout / "utils/agents/skills")

        def layout(home):
            state = {}
            for name in (".agents", ".claude", ".gemini", ".gemini/config",
                         ".agents/skills", ".claude/skills", ".gemini/config/skills"):
                path = home / name
                if path.is_symlink():
                    state[name] = os.readlink(path).replace(str(home), "~")
                elif path.is_dir() and name.endswith("skills"):
                    state[name] = {entry.name: os.readlink(entry).replace(str(home), "~")
                                   for entry in path.iterdir() if entry.is_symlink()}
                else:
                    state[name] = path.exists()
            return state

        # fixture, held name, deploy warning, setup status once deploy has run
        cases = [
            (held_override, "story", None, 1),
            (node_modules, None, None, 0),
            (dotfiles_alias, None, None, 0),
            (other_alias, None, "custom skills link", 1),
            (missing_manager, None, "could not verify skill sources", 1),
            (installed_dependency, "story", None, 1),
            (consumer_dependency, "story", None, 1),
            (dotted_alias, None, None, 0),
            (logical_checkout, None, "custom skills link", 1),
            (double_slash, None, "custom skills link", 1),
        ]
        if os.geteuid() != 0:
            # Permissions do not restrict root.
            cases += [(locked_link, "mine", None, 1),
                      (installed_locked_skill, "mine", None, 1),
                      (unreadable_definition, "story", None, 1),
                      (unsearchable_catalog, None, "could not verify skill sources", 1)]
        for fixture, held, warning, status in cases:
            with self.subTest(fixture=fixture.__name__), tempfile.TemporaryDirectory() as tmp:
                layouts = []
                for installer in ("deploy", "setup"):
                    home = Path(tmp).resolve() / installer
                    aliased = fixture in (dotfiles_alias, other_alias, dotted_alias)
                    checkout = home / ("src/dotfiles" if aliased else "dotfiles")
                    if fixture is logical_checkout:
                        (home / "data/code").mkdir(parents=True)
                        (home / "code").symlink_to(home / "data/code")
                        checkout = home / "code/dotfiles"
                    shutil.copytree(SKILLS, checkout / "utils/agents/skills")
                    fixture(home, checkout)
                    local = home / ".agents/skills-local"
                    for folder in (local, local / "mine", home / "locked"):
                        self.addCleanup(lambda f=folder: os.path.isdir(f) and f.chmod(0o755))
                    if installer == "deploy":
                        result = deploy_skills(home, checkout)
                        if warning:
                            self.assertIn(warning, result.stderr)
                        else:
                            self.assertNotIn("custom skills", result.stderr)
                        self.assertEqual(f"agent skill {held} " in result.stderr, bool(held))
                    else:
                        self.setup_skills(home, checkout, expected=None)
                    layouts.append(layout(home))
                    if installer == "deploy":
                        # A held skill is still a finding, but nothing is left to change.
                        report = self.setup_skills(home, checkout, expected=status)
                        self.assertIn("Setup: 0 changes", report)
                    for folder in (local, local / "mine", home / "locked"):
                        if os.path.lexists(folder) and not folder.is_symlink():
                            folder.chmod(0o755)
                self.assertEqual(layouts[0], layouts[1])
                if fixture is held_override:
                    self.assertFalse(os.path.lexists(home / ".claude"))
                    self.assertIn("retired-skill", layouts[0][".agents/skills"])

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_changes_nothing_when_python_cannot_check_linked_sources(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            shutil.copytree(SKILLS, home / "dotfiles/utils/agents/skills")
            deploy_skills(home)
            bin_dir = home / "bin"
            bin_dir.mkdir()
            (bin_dir / "python3").write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
            (bin_dir / "python3").chmod(0o755)
            local = home / ".agents/skills-local"
            (home / "override.md").write_text((SKILLS / "story/SKILL.md").read_text(encoding="utf-8"),
                                              encoding="utf-8")
            (local / "story").mkdir(parents=True)
            (local / "story/SKILL.md").symlink_to(home / "override.md")
            (home / "dotfiles/utils/agents/skills/fresh-skill").mkdir()
            (home / "dotfiles/utils/agents/skills/fresh-skill/SKILL.md").touch()
            before = snapshot(home / ".agents/skills")
            result = deploy_skills(home, path=f"{bin_dir}{os.pathsep}{os.defpath}")
            self.assertIn("could not verify skill sources", result.stderr)
            self.assertEqual(snapshot(home / ".agents/skills"), before)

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
    def test_deploy_updates_other_skills_around_a_blocked_source(self):
        for broken in ("directory", "manifest"):
            with self.subTest(broken=broken), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                local = home / ".agents/skills-local"
                shutil.copytree(SKILLS, shared)
                roots = (home / ".agents/skills", home / ".claude/skills", home / ".gemini/config/skills")
                for root in roots:
                    root.mkdir(parents=True)
                for folder in (shared / "retired-skill", local / "ghost"):
                    folder.mkdir(parents=True)
                    (folder / "SKILL.md").write_text("---\nname: x\n---\n", encoding="utf-8")
                deploy_skills(home)
                for root in roots:
                    for name in ("story", "ghost", "retired-skill"):
                        self.assertTrue((root / name / "SKILL.md").is_file(), root / name)

                # A local story override that resolves through its own installed link.
                override = local / "story"
                override.mkdir()
                (override / "SKILL.md").symlink_to(roots[0] / "story/SKILL.md")
                shutil.rmtree(local / "ghost")
                if broken == "directory":
                    (local / "ghost").symlink_to(home / "missing")
                else:
                    (local / "ghost").mkdir()
                    (local / "ghost/SKILL.md").symlink_to(home / "missing.md")
                # Pending updates for other skills.
                shutil.rmtree(shared / "retired-skill")
                (shared / "fresh-skill").mkdir()
                (shared / "fresh-skill/SKILL.md").write_text("---\nname: x\n---\n", encoding="utf-8")
                kept = ("story", "ghost", "retired-skill")
                before = {root: {name: os.readlink(root / name) for name in kept} for root in roots}

                result = deploy_skills(home)
                self.assertIn("agent skill story unchanged", result.stderr)
                self.assertIn("agent skill ghost unchanged", result.stderr)
                # A blocked source could resolve through a stale link, so pruning waits.
                self.assertIn("deferring stale skill link cleanup", result.stderr)
                for root in roots:
                    for name in kept:
                        self.assertEqual(os.readlink(root / name), before[root][name], root / name)
                    self.assertTrue((root / "fresh-skill").samefile(shared / "fresh-skill"), root)
                    self.assertTrue((root / "accelerate").samefile(shared / "accelerate"), root)

                # Fixing the sources lets the deferred cleanup run.
                shutil.rmtree(override)
                if broken == "directory":
                    (local / "ghost").unlink()
                else:
                    shutil.rmtree(local / "ghost")
                result = deploy_skills(home)
                self.assertNotIn("deferring", result.stderr)
                for root in roots:
                    self.assertTrue((root / "story").samefile(shared / "story"), root)
                    for name in ("ghost", "retired-skill"):
                        self.assertFalse(os.path.lexists(root / name), root / name)

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_skips_a_non_directory_local_catalog(self):
        for case in ("file", "dangling link", "link to file"):
            with self.subTest(case=case), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                (shared / "demo").mkdir(parents=True)
                (shared / "demo/SKILL.md").touch()
                (home / ".agents").mkdir()
                local = home / ".agents/skills-local"
                if case == "file":
                    local.write_text("notes", encoding="utf-8")
                elif case == "dangling link":
                    local.symlink_to(home / "missing")
                else:
                    (home / "notes.txt").write_text("notes", encoding="utf-8")
                    local.symlink_to(home / "notes.txt")
                before = snapshot(home)
                result = deploy_skills(home)
                self.assertIn("is not a directory", result.stderr)
                self.assertEqual(snapshot(home), before)

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_incomplete_override_keeps_working_links(self):
        for case in ("empty", "manifest directory", "shared"):
            with self.subTest(case=case), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                roots = (home / ".agents/skills", home / ".claude/skills", home / ".gemini/config/skills")
                for root in roots:
                    root.mkdir(parents=True)
                deploy_skills(home)
                # A work-in-progress override must not replace the working shared link.
                override = home / ".agents/skills-local/accelerate"
                if case == "shared":
                    (shared / "accelerate/SKILL.md").unlink()
                else:
                    override.mkdir()
                if case == "manifest directory":
                    (override / "SKILL.md").mkdir()
                (shared / "fresh-skill").mkdir()
                (shared / "fresh-skill/SKILL.md").touch()
                before = {root: os.readlink(root / "accelerate") for root in roots}
                result = deploy_skills(home)
                self.assertIn("agent skill accelerate unchanged", result.stderr)
                for root in roots:
                    self.assertEqual(os.readlink(root / "accelerate"), before[root], root)
                    self.assertTrue((root / "fresh-skill").samefile(shared / "fresh-skill"), root)

    @unittest.skipIf(os.name == "nt" or os.geteuid() == 0, "POSIX permissions only")
    def test_deploy_keeps_links_from_an_unreadable_catalog(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            shared = home / "dotfiles/utils/agents/skills"
            shutil.copytree(SKILLS, shared)
            local = home / ".agents/skills-local"
            (local / "mine").mkdir(parents=True)
            (local / "mine/SKILL.md").touch()
            roots = (home / ".agents/skills", home / ".claude/skills", home / ".gemini/config/skills")
            for root in roots:
                root.mkdir(parents=True)
            deploy_skills(home)
            before = snapshot(home / ".agents/skills")
            local.chmod(0)
            try:
                result = deploy_skills(home)
            finally:
                local.chmod(0o755)
            self.assertIn("could not verify skill sources", result.stderr)
            self.assertEqual(snapshot(home / ".agents/skills"), before)
            for root in roots:
                self.assertTrue((root / "mine").is_symlink(), root)

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_blocked_skill_defers_missing_consumer_roots(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            shared = home / "dotfiles/utils/agents/skills"
            shutil.copytree(SKILLS, shared)
            merged = home / ".agents/skills"
            consumers = (home / ".claude/skills", home / ".gemini/config/skills")
            # Creating ~/.claude/skills now would make this override loop through itself.
            override = home / ".agents/skills-local/story"
            override.mkdir(parents=True)
            (override / "SKILL.md").symlink_to(consumers[0] / "story/SKILL.md")
            result = deploy_skills(home)
            self.assertIn("agent skill story unchanged", result.stderr)
            for root in consumers:
                self.assertIn(f"deferring {root}", result.stderr)
                self.assertFalse(os.path.lexists(root), root)
            # Deferring a root also leaves its parents alone.
            self.assertFalse(os.path.lexists(home / ".claude"))
            self.assertFalse(os.path.lexists(home / ".gemini"))
            self.assertTrue((merged / "accelerate").samefile(shared / "accelerate"))
            self.assertFalse(os.path.lexists(merged / "story"))

            shutil.rmtree(override)
            deploy_skills(home)
            for root in consumers:
                self.assertEqual(os.readlink(root), str(merged))
                self.assertTrue((root / "story").samefile(shared / "story"))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_legacy_roots_written_with_a_trailing_slash(self):
        for blocked in (False, True):
            with self.subTest(blocked=blocked), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve()
                shared = home / "dotfiles/utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                merged = home / ".agents/skills"
                claude, gemini = home / ".claude/skills", home / ".gemini/config/skills"
                for root, dest in ((merged, f"{shared}/"), (claude, f"{shared}/"), (gemini, f"{merged}/")):
                    root.parent.mkdir(parents=True, exist_ok=True)
                    root.symlink_to(dest)
                if blocked:
                    (home / ".agents/skills-local/wip").mkdir(parents=True)
                result = deploy_skills(home)
                self.assertNotIn("custom skills", result.stderr)
                if blocked:
                    self.assertIn("legacy link", result.stderr)
                    self.assertEqual(os.readlink(merged), f"{shared}/")
                    self.assertEqual(os.readlink(claude), f"{shared}/")
                else:
                    self.assertFalse(merged.is_symlink())
                    self.assertTrue((merged / "story").samefile(shared / "story"))
                    self.assertEqual(os.readlink(claude), str(merged))
                self.assertEqual(os.readlink(gemini), f"{merged}/")

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_deploy_and_setup_accept_a_home_with_a_trailing_slash(self):
        for installer in ("deploy", "setup"):
            with self.subTest(installer=installer), tempfile.TemporaryDirectory() as tmp:
                real = Path(tmp).resolve() / "home"
                alias = real.parent / "home-alias"
                real.mkdir()
                alias.symlink_to(real)
                home, checkout = f"{alias}/", alias / "dotfiles"
                shared = checkout / "utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                merged = alias / ".agents/skills"
                merged.parent.mkdir()
                # The whole-catalog link older installers wrote for this HOME.
                merged.symlink_to(f"{home}/dotfiles/utils/agents/skills")
                if installer == "deploy":
                    # The second run must recognize the links the first one wrote.
                    # deploy.sh spells DOTFILES_ROOT as "$HOME/dotfiles".
                    for _ in range(2):
                        result = deploy_skills(home, f"{home}/dotfiles")
                        self.assertNotIn("custom skills", result.stderr)
                else:
                    self.setup_skills(home, checkout)
                self.assertFalse(merged.is_symlink())
                for root in (merged, alias / ".claude/skills", alias / ".gemini/config/skills"):
                    self.assertTrue((root / "story").samefile(shared / "story"))
                self.assertIn("Setup: 0 changes", self.setup_skills(home, checkout))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_skill_links_written_under_a_home_with_a_trailing_slash(self):
        for installer, linked in product(("deploy", "setup"), (False, True)):
            with self.subTest(installer=installer, linked=linked), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp).resolve() / "home"
                home.mkdir()
                if linked:
                    # Like /home -> /var/home, the checkout's physical path differs.
                    home.parent.joinpath("alias").symlink_to(home)
                    home = home.parent / "alias"
                spelled, checkout = f"{home}/", home / "dotfiles"
                shared = checkout / "utils/agents/skills"
                shutil.copytree(SKILLS, shared)
                merged, claude = home / ".agents/skills", home / ".claude/skills"
                merged.mkdir(parents=True)
                claude.mkdir(parents=True)
                # Links an earlier deploy wrote for a local override that is gone now.
                merged.joinpath("story").symlink_to(f"{spelled}/.agents/skills-local/story")
                claude.joinpath("story").symlink_to(f"{spelled}/.agents/skills/story")
                merged.joinpath("retired").symlink_to(f"{spelled}/.agents/skills-local/retired")
                if installer == "deploy":
                    deploy_skills(spelled, f"{spelled}/dotfiles")
                else:
                    self.setup_skills(spelled, checkout)
                for root in (merged, claude):
                    self.assertTrue((root / "story").samefile(shared / "story"))
                self.assertFalse(os.path.lexists(merged / "retired"))
                self.assertIn("Setup: 0 changes", self.setup_skills(spelled, checkout))

    @unittest.skipIf(os.name == "nt", "POSIX deployment only")
    def test_blocked_skill_keeps_legacy_consumer_roots(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp).resolve()
            shared = home / "dotfiles/utils/agents/skills"
            shutil.copytree(SKILLS, shared)
            merged = home / ".agents/skills"
            merged.mkdir(parents=True)
            consumers = (home / ".claude/skills", home / ".gemini/config/skills")
            for root in consumers:
                root.parent.mkdir(parents=True)
                root.symlink_to(shared)
            override = home / ".agents/skills-local/story"
            override.mkdir(parents=True)
            (override / "SKILL.md").symlink_to(consumers[0] / "story/SKILL.md")
            result = deploy_skills(home)
            self.assertIn("agent skill story unchanged", result.stderr)
            self.assertIn("leaving legacy skills link in place", result.stderr)
            for root in consumers:
                self.assertEqual(os.readlink(root), str(shared))
                self.assertTrue((root / "story/SKILL.md").is_file())
            # Unblocked skills still reach the merge directory.
            self.assertTrue((merged / "accelerate").samefile(shared / "accelerate"))
            self.assertFalse(os.path.lexists(merged / "story"))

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
        add_manager(original / relative.parent)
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
                add_manager(shared)
                local_names = ("address-feedback", "pr-follow-up") if overrides else ()
                foreign_names = ("babysit-pr", "swarm") if overrides else ()
                # Retiring a shared name must not remove someone else's copy.
                preserved = {name: local / name for name in local_names}
                for directory in preserved.values():
                    directory.mkdir(parents=True)
                    (directory / "SKILL.md").touch()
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
                    (shared / name / "SKILL.md").touch()
                deploy_skills(home)
                for root in roots:
                    self.assertEqual(root.is_symlink(), whole_roots and root in consumers)
                    for name in previous:
                        self.assertTrue((root / name).samefile(preserved.get(name, shared / name)))

                for name in RETIRED:
                    shutil.rmtree(shared / name)
                for name in REPLACEMENTS:
                    shutil.copytree(SKILLS / name, shared / name, dirs_exist_ok=True)
                override = local / "accelerate"
                override.mkdir()
                (override / "SKILL.md").touch()
                for use_local in (True, True, False):
                    if not use_local:
                        shutil.rmtree(override)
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
