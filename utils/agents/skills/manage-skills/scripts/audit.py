"""Read-only skill inventory for doctor.sh and doctor.ps1. Never run a scanned skill."""

import argparse
from collections import defaultdict
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import shutil
import stat

try:
    import yaml
except ImportError:
    yaml = None

HOME = Path.home()
PHYSICAL_HOME = HOME.resolve()
DEFAULT_SKILL_ROOTS = {home / "dotfiles/utils/agents/skills" for home in (HOME, PHYSICAL_HOME)}
SHARED = Path(__file__).resolve().parents[2]
DRAFTS = SHARED.parent / "drafts"
LOCAL = HOME / ".agents/skills-local"
MERGED = HOME / ".agents/skills"
CLAUDE = HOME / ".claude/skills"
AGY = HOME / ".gemini/config/skills"
T3 = HOME / ".t3/userdata"


def display(path):
    try:
        return "~/" + path.relative_to(HOME).as_posix()
    except ValueError:
        return path.as_posix()


def is_link(path):
    """Include Windows directory junctions, even if the target is gone."""
    if os.name != "nt":
        return path.is_symlink()
    try:
        return path.lstat().st_reparse_tag in (
            stat.IO_REPARSE_TAG_SYMLINK, stat.IO_REPARSE_TAG_MOUNT_POINT)
    except OSError:
        return False


def link_target(path, *, absolute_only=False):
    """Read one hop so a foreign link through another directory stays foreign."""
    if not is_link(path):
        return None
    value = os.readlink(path)
    if os.name == "nt":
        value = value.removeprefix("\\\\?\\")
    if absolute_only and (not Path(value).is_absolute() or ".." in Path(value).parts):
        return None
    dest = Path(os.path.abspath(path.parent / value))
    if not absolute_only:
        return dest
    # Deploy uses the logical HOME, including for checkouts in other folders.
    # Only normalize our sources.  Never resolve an individual skill link.
    if HOME != PHYSICAL_HOME and dest.is_relative_to(HOME):
        physical = PHYSICAL_HOME / dest.relative_to(HOME)
        if physical == SHARED or physical.parent in (SHARED, DRAFTS):
            return physical
    # A symlink at ~/dotfiles can name this checkout too.  Handle both
    # legacy whole-directory links and current per-skill links.
    root = dest if dest in DEFAULT_SKILL_ROOTS else dest.parent
    if root in DEFAULT_SKILL_ROOTS and root != SHARED and os.path.isdir(root) and root.resolve() == SHARED:
        return SHARED / dest.relative_to(root)
    return dest


def valid_skill_name(name):
    return len(name) <= 64 and re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name) is not None


def managed_target(path):
    """Limit repairs to direct skill sources and their managed mirrors."""
    # Both installers create absolute links.  Leave relative aliases to their owner.
    dest = link_target(path, absolute_only=True)
    if dest is None or not valid_skill_name(dest.name) or not valid_skill_name(path.name):
        return None
    # os.path never raises, unlike pathlib before Python 3.13 on EACCES.
    if not os.path.isdir(dest) and dest.name != path.name:
        return None
    if dest.parent in DEFAULT_SKILL_ROOTS and not os.path.lexists(HOME / "dotfiles"):
        return dest
    if dest.parent in (SHARED, LOCAL, DRAFTS):
        if os.path.lexists(dest) and not os.path.isfile(dest / "SKILL.md"):
            return None
        return dest
    if path.parent in (CLAUDE, AGY) and dest.parent == MERGED:
        # Keep mirrors of live app-managed directories and third-party links.
        if not os.path.lexists(dest) or managed_target(dest) is not None:
            return dest
    return None


def stale_target(path):
    """An obsolete name can still point at a live draft or renamed skill."""
    if path.parent not in (MERGED, CLAUDE, AGY):
        return None
    # os.path, unlike pathlib before Python 3.13, reports an unsearchable source as missing.
    if any(os.path.isdir(source / path.name) for source in (SHARED, LOCAL)):
        return None
    return managed_target(path)


def setting(key, default):
    return Path(os.environ.get(key) or default).expanduser()


CLAUDE_HOME = setting("CLAUDE_CONFIG_DIR", CLAUDE.parent)


def metadata(header):
    if yaml:
        try:
            values = yaml.safe_load(header)
        except yaml.YAMLError:
            return {}
        return values if isinstance(values, dict) else {}

    # Basic field checks on machines without PyYAML. Support folded descriptions.
    fields = {}
    for key in ("name", "description"):
        match = re.search(r"^" + key + r":[ \t]*(.*)$", header, re.M)
        if not match:
            continue
        value = match[1].strip()
        if value.startswith((">", "|")) or not value:
            lines = re.match(r"(?:\n[ \t]+[^\n]*)+", header[match.end():])
            value = lines[0].strip() if lines else ""
        fields[key] = value.strip("'\"")
    return fields


@dataclass(frozen=True)
class Skill:
    name: str
    path: Path
    description: str
    error: str = ""


def inspect(folder, bundled=False):
    file = folder / "SKILL.md"
    try:
        if not file.is_file():
            raise ValueError("missing or unreadable SKILL.md")
        file = file.resolve(strict=True)
        with file.open(encoding="utf-8-sig") as stream:
            content = stream.read(65536)
        header = re.match(r"---[ \t]*\n(.*?)^---[ \t]*$(.*)", content, re.M | re.S)
        if not header:
            raise ValueError("missing or unclosed frontmatter")
        fields = metadata(header[1])
        name, purpose = fields.get("name"), fields.get("description")
        if not isinstance(name, str) or not name.strip():
            raise ValueError("invalid frontmatter or missing name")
        if not bundled and not valid_skill_name(name):
            raise ValueError("invalid skill name")
        if not bundled and name != folder.name:
            raise ValueError("declared name differs from directory")
        if not bundled and (not isinstance(purpose, str) or not purpose.strip()):
            raise ValueError("missing description")
        if not header[2].strip():
            raise ValueError("empty instructions")
        return Skill(name, file, " ".join(str(purpose or "(no description)").split()))
    except (OSError, RuntimeError, ValueError) as exc:
        reason = str(exc) if type(exc) is ValueError else "unreadable file or link loop"
        return Skill(folder.name, file, "", reason)


def entries(root, problems, broken=None):
    """List visible directories, including broken links that deploy won't enumerate.

    With a broken dict, report broken child links there by name instead of in problems.
    """
    try:
        if not root.is_dir():
            if is_link(root) or root.exists():
                problems.add(f"{display(root)} is not a usable directory.  Inspect its target.")
            return
        # Without search permission every child looks missing, and its links
        # stale.  Python before 3.13 raises on each child instead.
        if not os.access(root, os.R_OK | os.X_OK):
            raise PermissionError(root)
        children = sorted(root.iterdir())
    except OSError:
        problems.add(f"Cannot list {display(root)}.  Check directory permissions.")
        return
    for child in children:
        if child.name.startswith(".") or child.name == "node_modules":
            continue
        # os.path never raises, unlike pathlib before Python 3.13 on EACCES.
        # A link that cannot be inspected is reported as broken.
        if os.path.isdir(child):
            yield child
        elif is_link(child) and not os.path.exists(child):
            message = f"Broken link {display(child)} -> {os.readlink(child)}.  Check the source before relinking."
            if broken is None:
                problems.add(message)
            else:
                broken[child.name] = message


def scan(root, problems, synced, depth=0):
    for folder in entries(root, problems):
        # Claude may share a physical root with the merged and Antigravity catalogs.
        if synced and root not in (SHARED, LOCAL) and folder.resolve() in synced:
            continue
        linked = is_link(folder)
        if linked and (target := stale_target(folder)) is not None:
            problems.add(f"Stale link {display(folder)} -> {display(target)}.  Check the managed link plan.")
            continue
        if (depth < 5 and root not in (LOCAL, SHARED) and not linked
                and not os.path.lexists(folder / "SKILL.md") and any(entries(folder, problems))):
            yield from scan(folder, problems, synced, depth + 1)
        else:
            yield inspect(folder)


def discovery(problems):
    """Map known search paths, independently of deployment or runtime confirmation."""
    codex = setting("CODEX_HOME", HOME / ".codex") / "skills"
    claude = CLAUDE_HOME / "skills"
    config = setting("XDG_CONFIG_HOME", HOME / ".config")
    opencode = setting("OPENCODE_CONFIG_DIR", config / "opencode") / "skills"
    pi = setting("PI_CODING_AGENT_DIR", HOME / ".pi/agent") / "skills"
    layouts = {
        "Codex": (["codex"], [MERGED, codex]),
        "Claude": (["claude"], [claude]),
        "Antigravity": (["agy", "antigravity"], [AGY]),
        "Cursor": (["cursor", "cursor-agent"], [MERGED, HOME / ".cursor/skills", claude, codex]),
        "OpenCode": (["opencode"], [claude, MERGED, opencode]),
        "Pi": (["pi"], [MERGED, pi]),
        "Copilot": (["copilot"], [MERGED, HOME / ".copilot/skills"]),
        "Grok": (["grok"], [MERGED, HOME / ".grok/skills"]),
        "Gemini": (["gemini"], [HOME / ".gemini/skills"]),
        "Kiro": (["kiro-cli"], [HOME / ".kiro/skills"]),
    }
    # deploy.sh manages three roots.  The Windows installer only deploys editors.
    # Report the common skill directory there without assuming any agent is installed.
    clients = {"~/.agents/skills": [MERGED]} if os.name == "nt" else {}
    executables = []
    for label, (commands, roots) in layouts.items():
        found = any(shutil.which(c) for c in commands)
        if found:
            executables.append(label)
        managed = label in ("Codex", "Claude", "Antigravity")
        specific = roots if managed else [p for p in roots if p not in (claude, codex)]
        if found or (managed and os.name != "nt") or any(p.exists() for p in specific if p != MERGED):
            clients[label] = roots

    bundles = {
        "Codex system": [codex / ".system"],
        "Cursor built-in": [HOME / ".cursor/skills-cursor"],
        "Claude synced": list(entries(claude / "synced", problems)),
    }
    profiles = list(entries(T3 / "providers/antigravity", problems))
    bundles["Antigravity built-in"] = [p / "antigravity-acp/builtin/skills" for p in profiles]
    add_t3_clients(clients, profiles, layouts, problems)
    return clients, executables, bundles


def add_t3_clients(clients, profiles, layouts, problems):
    """Only map a profile to an instance when the relationship is unambiguous."""
    settings = T3 / "settings.json"
    providers = {}
    if settings.is_file():
        try:
            providers = json.loads(settings.read_text(encoding="utf-8-sig")).get("providerInstances", {})
            if not isinstance(providers, dict):
                raise ValueError()
        except (ValueError, OSError, AttributeError):
            providers = {}
            problems.add(f"Cannot read provider metadata from {display(settings)}.  Verify T3 settings.")
    drivers = {key.lower(): key for key in layouts}
    drivers["claudeAgent"] = "Claude"
    antigravity = []
    for instance, data in providers.items():
        key = "T3/" + instance
        clients[key] = []  # Unknown search paths, distinct from an explicitly disabled provider.
        if (not isinstance(data, dict) or not isinstance(data.get("driver", instance), str)
                or not isinstance(data.get("config", {}), dict)):
            problems.add(f"{key}: invalid provider settings.  Check this instance in T3.")
            continue
        if data.get("enabled") is False:
            clients[key] = None
            continue
        client = drivers.get(data.get("driver", instance))
        if client == "Antigravity":
            antigravity.append(key)
        elif client and not data.get("config", {}).get("homePath"):
            clients[key] = layouts[client][1]

    if len(profiles) == len(antigravity) == 1:
        clients[antigravity[0]] = [profiles[0] / "config/skills"]
    elif not providers and len(profiles) == 1:
        clients["T3/antigravity"] = [profiles[0] / "config/skills"]
    elif antigravity or not providers:
        for profile in profiles:
            clients["Antigravity profile " + profile.name[:12]] = [profile / "config/skills"]


def audit(details):
    problems = set()
    clients, executables, bundles = discovery(problems)
    paths = {SHARED, LOCAL, MERGED, CLAUDE, AGY}
    for roots in clients.values():
        paths.update(roots or [])
    # Key by the resolved SKILL.md so finding one definition through multiple
    # paths or whole-directory symlinks doesn't create false conflicts.
    catalogs = {}
    synced = {path.resolve() for path in (CLAUDE / "synced", CLAUDE_HOME / "skills/synced")
              if os.path.isdir(path)}
    for root in paths:
        by_name = defaultdict(set)
        for skill in scan(root, problems, synced):
            by_name[skill.name].add(skill)
            if skill.error:
                problems.add(f"{display(skill.path)}: {skill.error}.  Check the skill definition.")
        catalogs[root] = by_name
    expected = {**catalogs[SHARED], **catalogs[LOCAL]}
    names = sorted(set().union(*catalogs.values()))
    for name in sorted(catalogs[SHARED].keys() & catalogs[LOCAL].keys()):
        print(f"OVERRIDE  {name}: {display(LOCAL / name)} takes precedence over {display(SHARED / name)}.")

    def status(name, roots):
        if roots is None:
            return "off"
        if not roots:
            return "?"
        found = set().union(*(catalogs[root].get(name, ()) for root in roots))
        if not found:
            if name not in expected:
                return "-"
            locations = ", ".join(display(root) for root in roots)
            problems.add(f"{name}: missing.  Check the configured skill paths ({locations}).")
            return "missing"
        if any(s.error for s in found):
            return "invalid"
        if len(found) > 1 or (name in expected and found != expected[name]):
            options = ", ".join(sorted(display(s.path) for s in found))
            want = ""
            if name in expected:
                want = " Expected " + display(next(iter(expected[name])).path) + "."
            problems.add(f"{name}: conflicting source(s) {options}.{want}  Check overrides before replacing files.")
            return "conflict"
        return "path"

    def source(skill):
        if skill in catalogs[LOCAL].get(skill.name, ()):
            return "local"
        if skill in catalogs[SHARED].get(skill.name, ()):
            return "shared"
        if "/omarchy/default/agents/skills/" in skill.path.as_posix():
            return "OS"
        if os.path.isfile(skill.path.parent / ".managed-by-omacal"):
            return "app"
        return "other"

    print("Agent commands on PATH: " + (", ".join(executables) or "none detected"))
    print("File checks only.  Runtime discovery and prerequisites remain unverified.")
    if not yaml:
        print("Basic frontmatter checks only (PyYAML unavailable).")
    print("path = found on disk, - = outside managed scope, off = disabled, ? = unknown")
    columns = defaultdict(list)
    for label, roots in clients.items():
        columns[tuple(status(n, roots) for n in names)].append(label)
    rows = []
    for i, group in enumerate(columns.values(), 1):
        print(f"  {i}: " + ", ".join(group))
    rows.append(["Skill", "Source"] + [str(i) for i in range(1, len(columns) + 1)])
    inventory = []
    for i, name in enumerate(names):
        copies = set().union(*(c.get(name, ()) for c in catalogs.values()))
        origins = {source(s) for s in expected.get(name, copies)}
        rows.append([name, "/".join(sorted(origins))] + [col[i] for col in columns])
        for skill in sorted(copies, key=lambda s: str(s.path)):
            inventory.append((source(skill), skill))

    widths = [max(map(len, col)) for col in zip(*rows)]
    print()
    for row in rows:
        print("  ".join(cell.ljust(w) for cell, w in zip(row, widths)).rstrip())

    print("\nTool-specific inventory (on disk, excluded from shared link checks)")
    origins = defaultdict(set)
    for label, skill in inventory:
        origins[skill.name].add(label)
    for label, roots in bundles.items():
        items = [inspect(d, bundled=True) for root in roots for d in entries(root, problems)]
        if items:
            print(f"  {label}: {len(items)}")
            inventory.extend((label, s) for s in items)
            for item in items:
                origins[item.name].add(label)
    if "git-host-auth" in expected and "Antigravity built-in" in origins.get("permissioned-github", ()):
        print("  Check Antigravity's permissioned-github transport rules against git-host-auth before use.")
    if details:
        for name, labels in sorted(origins.items()):
            if len(labels) > 1:
                print(f"  Name overlap: {name} ({', '.join(sorted(labels))}).  Compare scopes before acting.")
        print("\nSearch paths")
        for label, roots in clients.items():
            if roots:
                print(f"  {label}: " + ", ".join(display(p) for p in roots))
        print("\nDefinitions and purposes")
        for label, skill in inventory:
            print(f"  {skill.name} [{label}] {display(skill.path)}")
            print("    " + (skill.error or skill.description))
    print(f"\n{len(catalogs[SHARED])} shared, {len(catalogs[LOCAL])} local, {len(problems)} inventory issues")
    for msg in sorted(problems):
        print("  " + msg)
    return int(bool(problems))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--details", action="store_true", help="include paths and descriptions")
    raise SystemExit(audit(parser.parse_args().details))
