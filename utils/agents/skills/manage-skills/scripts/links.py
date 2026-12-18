"""Plan and apply only the user-level skill links owned by this checkout."""

from dataclasses import dataclass
import os
from pathlib import Path
import stat
import sys
import tempfile
from typing import Optional

if __name__ == "__main__":
    # deploy.sh calls this with no arguments to confirm a usable Python first.
    # Fail before importing audit so old versions cannot look like a skill problem.
    if sys.version_info < (3, 9):
        sys.exit("Python 3.9 or newer is required to check skill sources.")
    # deploy.sh invokes this check in isolated mode, like manage.py.
    sys.path.insert(0, str(Path(__file__).resolve().parent))

from audit import (AGY, CLAUDE, HOME, LOCAL, MERGED, PHYSICAL_HOME, SHARED, display, entries,
                   inspect, is_link, link_target, managed_target, stale_target)


# Following a symlinked HOME can change the spelling of a relative override.
# Do not resolve the installation links themselves: they lead to the sources.
INSTALL_ROOTS = {base / root.relative_to(HOME)
                 for base in (HOME, PHYSICAL_HOME) for root in (MERGED, CLAUDE, AGY)}


def uses_install(path):
    """Detect sources that would become circular after replacing a managed link."""
    seen = set()
    while True:
        # Two independent links can both use the same logical home prefix.
        if path.is_relative_to(HOME):
            path = PHYSICAL_HOME / path.relative_to(HOME)
        for part in reversed((path, *path.parents)):
            if part in INSTALL_ROOTS:
                return True
            dest = link_target(part)
            if dest is not None:
                if part in seen:
                    return True
                seen.add(part)
                path = dest / path.relative_to(part)
                break
        else:
            return False


def create_link(path, source):
    if os.name == "nt":
        import _winapi
        _winapi.CreateJunction(str(source), str(path))
    else:
        path.symlink_to(source, target_is_directory=True)


def remove_link(path):
    # Never descend into a target or remove an ordinary directory.
    if os.name == "nt" and path.lstat().st_reparse_tag == stat.IO_REPARSE_TAG_MOUNT_POINT:
        path.rmdir()
    elif path.is_symlink():
        path.unlink()
    else:
        raise OSError("Expected a managed link")


def check_parents(path):
    parent = path.parent
    while parent != HOME:
        if is_link(parent) or (parent.exists() and not parent.is_dir()):
            raise OSError(f"Custom parent {display(parent)}.  Leaving it untouched.")
        if parent == parent.parent:
            raise OSError("Target outside the user profile")
        parent = parent.parent


@dataclass(frozen=True)
class Change:
    action: str
    path: Path
    source: Optional[Path] = None
    previous: Optional[Path] = None

    def apply(self):
        check_parents(self.path)
        if link_target(self.path, absolute_only=True) != self.previous or (
            self.previous is None and os.path.lexists(self.path)
        ):
            raise OSError("Destination changed during setup.  Run the audit again.")
        if self.source is not None and not self.source.is_dir():
            raise OSError("Source missing during setup.  Run the audit again.")
        if self.source is not None and self.source.parent == MERGED and link_target(self.source) != LOCAL / self.path.name:
            raise OSError("Local override unavailable.  Leaving the mirror untouched.")
        if self.action == "remove":
            remove_link(self.path)
        elif self.action == "mkdir":
            if self.previous:
                remove_link(self.path)
            self.path.mkdir(parents=True)
        elif self.previous is None:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            create_link(self.path, self.source)
        else:
            # Prepare the replacement before disturbing a working link.
            with tempfile.TemporaryDirectory(dir=self.path.parent, prefix=".skills-") as tmp:
                replacement = Path(tmp) / "link"
                create_link(replacement, self.source)
                if os.name == "nt":
                    remove_link(self.path)
                os.replace(replacement, self.path)


def plan():
    """Validate both catalogs before pruning, then compute a stable link layout.

    A problem with a source root stops every change.  A problem with one skill
    holds only that name: its installed entries stay as they are everywhere.
    """
    try:
        check_parents(MERGED)
    except OSError as exc:
        return [], {str(exc)}
    changes, fatal, problems, sources, held = [], set(), set(), {}, set()
    for root in (SHARED, LOCAL):
        if uses_install(root):
            fatal.add(f"{display(root)} points back to the installation.")
            continue
        # Without search permission every child looks missing, and its links stale.
        if os.path.isdir(root) and not os.access(root, os.R_OK | os.X_OK):
            fatal.add(f"Cannot list {display(root)}.  Check directory permissions.")
            continue
        broken = {}
        for folder in entries(root, fatal, broken):
            skill = inspect(folder)
            if skill.error:
                problems.add(f"{display(folder)}: {skill.error}.  Repair the source first.")
                held.add(folder.name)
            elif uses_install(folder / "SKILL.md"):
                problems.add(f"{display(folder)} depends on an installed link.  Check the override.")
                held.add(folder.name)
            sources[folder.name] = folder  # a machine-local directory wins
        problems.update(broken.values())
        held.update(broken)
    if fatal or not (SHARED / "manage-skills/SKILL.md").is_file():
        fatal.add("Cannot verify skill sources.  No links changed.")
        return [], fatal | problems
    # Never fall back to the other catalog's definition of a held name.
    sources = {name: source for name, source in sources.items() if name not in held}

    blocked = set()

    def populate(root, expected, *, empty=False):
        for name, source in expected.items():
            path = root / name
            if empty or not os.path.lexists(path):
                changes.append(Change("link", path, source))
                continue
            previous = managed_target(path)
            if previous == source:
                continue
            if previous is None:
                problems.add(f"{display(path)}: existing file, directory, or third-party link preserved.")
                if root == MERGED:
                    blocked.add(name)
            else:
                changes.append(Change("repair", path, source, previous))
        if empty:
            return
        for path in sorted(root.iterdir()):
            if path.name in sources or path.name in held or path.name.startswith("."):
                continue
            previous = stale_target(path)
            if previous is not None and held:
                # A held source's link chain may still pass through this entry.
                problems.add(f"{display(path)}: stale link removal deferred until held skills are repaired.")
            elif previous is not None:
                changes.append(Change("remove", path, previous=previous))

    # A held override may still resolve through a legacy whole-catalog link.
    legacy = f"legacy link to {display(SHARED)} preserved until the skill sources are repaired."
    previous = link_target(MERGED, absolute_only=True)
    if held and previous == SHARED:
        problems.add(f"{display(MERGED)}: {legacy}  No links changed.")
        return [], problems
    empty = not os.path.lexists(MERGED) or previous == SHARED
    if empty:
        changes.append(Change("mkdir", MERGED, previous=previous))
    elif is_link(MERGED) or not MERGED.is_dir():
        problems.add(f"{display(MERGED)}: custom merge directory preserved.")
        return [], problems
    populate(MERGED, sources, empty=empty)

    mirrors = {name: (MERGED / name if source.parent == LOCAL else source)
               for name, source in sources.items() if name not in blocked}
    for root in (CLAUDE, AGY):
        try:
            check_parents(root)
        except OSError as exc:
            problems.add(str(exc))
            continue
        previous = link_target(root, absolute_only=True)
        if previous == MERGED:
            continue
        if held and previous == SHARED:
            problems.add(f"{display(root)}: {legacy}")
        elif held and not os.path.lexists(root):
            # Linking the root now could close a loop through a held source.
            problems.add(f"{display(root)}: creation deferred until held skills are repaired.")
        elif previous == SHARED or not os.path.lexists(root):
            changes.append(Change("link", root, MERGED, previous))
        elif is_link(root) or not root.is_dir():
            problems.add(f"{display(root)}: custom skill directory preserved.")
        else:
            populate(root, mirrors)
    return changes, problems


if __name__ == "__main__":
    for source in sys.argv[1:]:
        if uses_install(Path(source)):
            sys.exit(f"{source} depends on an installed link.  Check the source.")
