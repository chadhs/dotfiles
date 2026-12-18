"""Plan and apply only the user-level skill links owned by this checkout."""

from dataclasses import dataclass
import os
from pathlib import Path
import stat
import tempfile
from typing import Optional

from audit import AGY, CLAUDE, HOME, LOCAL, MERGED, SHARED, display, entries, inspect, is_link


def target(path):
    """Read one hop.  A foreign link through a managed link is still foreign."""
    if not is_link(path):
        return None
    value = os.readlink(path)
    if os.name == "nt":
        value = value.removeprefix("\\\\?\\")
    return Path(os.path.abspath(path.parent / value))


def uses_install(path):
    """Detect sources that would become circular after replacing a managed link."""
    seen = set()
    while True:
        for part in reversed((path, *path.parents)):
            if part in (MERGED, CLAUDE, AGY):
                return True
            dest = target(part)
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
        if target(self.path) != self.previous or (
            self.previous is None and os.path.lexists(self.path)
        ):
            raise OSError("Destination changed during setup.  Run the audit again.")
        if self.source is not None and not self.source.is_dir():
            raise OSError("Source missing during setup.  Run the audit again.")
        if self.source is not None and self.source.parent == MERGED and target(self.source) != LOCAL / self.path.name:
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
    """Validate both catalogs before pruning, then compute a stable link layout."""
    changes, problems, sources = [], set(), {}
    for root in (SHARED, LOCAL):
        if uses_install(root):
            problems.add(f"{display(root)} points back to the installation.")
            continue
        for folder in entries(root, problems):
            skill = inspect(folder)
            if skill.error:
                problems.add(f"{display(folder)}: {skill.error}.  Repair the source first.")
            elif uses_install(folder / "SKILL.md"):
                problems.add(f"{display(folder)} depends on an installed link.  Check the override.")
            sources[folder.name] = folder  # a machine-local directory wins
    if problems or not (SHARED / "manage-skills/SKILL.md").is_file():
        problems.add("Cannot verify skill sources.  No links changed.")
        return [], problems

    retiring, blocked = set(), set()

    def populate(root, expected, owners, *, empty=False):
        for name, source in expected.items():
            path = root / name
            if empty or not os.path.lexists(path):
                changes.append(Change("link", path, source))
                continue
            previous = target(path)
            if previous == source:
                continue
            if previous is None or previous.parent not in owners:
                problems.add(f"{display(path)}: existing file, directory, or third-party link preserved.")
                if root == MERGED:
                    blocked.add(name)
            else:
                changes.append(Change("repair", path, source, previous))
        if empty:
            return
        for path in sorted(root.iterdir()):
            if path.name in sources or path.name.startswith("."):
                continue
            previous = target(path)
            if previous is None or previous.parent not in owners or previous.name != path.name:
                continue
            # Keep mirrors of live app-managed directories in the merge directory.
            if previous.parent == MERGED and previous.name not in retiring and previous.exists():
                continue
            changes.append(Change("remove", path, previous=previous))
            if root == MERGED:
                retiring.add(path.name)

    check_parents(MERGED)
    previous = target(MERGED)
    empty = not os.path.lexists(MERGED) or previous == SHARED
    if empty:
        changes.append(Change("mkdir", MERGED, previous=previous))
    elif previous or not MERGED.is_dir():
        return [], {f"{display(MERGED)}: custom merge directory preserved."}
    populate(MERGED, sources, (SHARED, LOCAL), empty=empty)

    mirrors = {name: (MERGED / name if source.parent == LOCAL else source)
               for name, source in sources.items() if name not in blocked}
    for root in (CLAUDE, AGY):
        try:
            check_parents(root)
        except OSError as exc:
            problems.add(str(exc))
            continue
        previous = target(root)
        if previous == MERGED:
            continue
        if previous == SHARED or not os.path.lexists(root):
            changes.append(Change("link", root, MERGED, previous))
        elif previous or not root.is_dir():
            problems.add(f"{display(root)}: custom skill directory preserved.")
        else:
            populate(root, mirrors, (SHARED, LOCAL, MERGED))
    return changes, problems
