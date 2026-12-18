"""Check workflow skill migrations and the links between shared skills."""

from itertools import product
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[3]
SKILLS = ROOT / "utils/agents/skills"
RETIRED = ("start-story", "finish-story", "address-feedback", "babysit-pr",
           "pr-follow-up", "swarm", "zerg", "audit-skills", "setup-skills")
REPLACEMENTS = ("story", "pull-requests", "accelerate", "manage-skills")


def deploy_skills(home):
    # Source the same functions as deploy.sh without running the installer.
    subprocess.run(
        ["sh", "-eu", "-c", '. "$1"\nlink_agent_skills', "sh", ROOT / "scripts/agents/link-skills.sh"],
        cwd=home, check=True, timeout=15,
        env={"HOME": str(home), "DOTFILES_ROOT": str(home / "dotfiles"), "PATH": os.defpath},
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
                                   ("my-link", shared / "unknown"), ("old", shared / "current"),
                                   ("retired", retired), ("gone", shared / "gone")):
                    (root / name).symlink_to(dest)
            deploy_skills(home)
            for root in roots:
                for name in ("foreign", "notes.txt", "my-link"):
                    self.assertTrue((root / name).is_symlink(), root / name)
                for name in ("old", "retired", "gone"):
                    self.assertFalse(os.path.lexists(root / name), root / name)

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
