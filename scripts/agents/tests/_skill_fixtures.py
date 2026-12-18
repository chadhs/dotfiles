"""Shared fixtures and subprocess runners for agent skill tests."""

import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
SHARED = Path("utils/agents/skills")
WINDOWS = os.name == "nt"
POWERSHELL = shutil.which("pwsh")


def directory_link(link, target):
    if WINDOWS:
        subprocess.run(
            ["cmd.exe", "/d", "/c", "mklink", "/J", str(link), str(target)],
            check=True, stdout=subprocess.DEVNULL,
        )
    else:
        link.symlink_to(target, target_is_directory=True)


def remove_link(link):
    if WINDOWS:
        link.rmdir()
    else:
        link.unlink()


def dangling_link(links, target):
    """Create one or more directory links to a target, then remove the target."""
    target.mkdir(parents=True)
    for link in (links if isinstance(links, (list, tuple)) else (links,)):
        directory_link(link, target)
    target.rmdir()


def symlink(link, target):
    link.parent.mkdir(parents=True, exist_ok=True)
    link.symlink_to(target)


def write_file(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def snapshot(root):
    """Include links and their targets without following dangling or directory links."""
    files, pending = {}, [root]
    while pending:
        for path in pending.pop().iterdir():
            info = path.lstat()
            reparse = WINDOWS and info.st_reparse_tag == stat.IO_REPARSE_TAG_MOUNT_POINT
            if path.is_symlink() or reparse:
                content = os.readlink(path)
            elif path.is_dir():
                pending.append(path)
                content = None
            else:
                content = path.read_bytes()
            files[path.relative_to(root)] = info.st_mode, info.st_mtime_ns, content
    return files


def skill(root, name, description="Test skill"):
    folder = Path(root) / name
    folder.mkdir(parents=True)
    body = f"---\nname: {name}\ndescription: {description}\n---\n\nPrivate skill body.\n"
    (folder / "SKILL.md").write_text(body, encoding="utf-8")
    return folder


def home_env(home, root, path=None):
    env = dict(
        HOME=str(home), USERPROFILE=str(home),
        XDG_CONFIG_HOME=str(Path(home) / ".config"), TMPDIR=str(root),
        PATH=str(path if path is not None else Path(root) / "empty-bin"),
    )
    if WINDOWS:
        env.update(HOME=str(Path(root) / "wrong home"), TEMP=str(root), TMP=str(root))
        for key in ("SystemRoot", "PATHEXT", "WINDIR", "COMSPEC"):
            if key in os.environ:
                env[key] = os.environ[key]
    return env


def minimal_checkout(checkout, names=("story", "accelerate")):
    shared = Path(checkout) / SHARED
    shutil.copytree(
        ROOT / SHARED / "manage-skills", shared / "manage-skills",
        ignore=shutil.ignore_patterns("__pycache__"),
    )
    for rel in ("council/SKILL.md", "council/assets/defaults.json"):
        (shared / rel).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / SHARED / rel, shared / rel)
    for name in names:
        skill(shared, name)
    return shared


def deploy_skills(home, checkout=None, path=os.defpath):
    root = checkout if checkout is not None else Path(home) / "dotfiles"
    script = 'fail(){ echo "$1" >&2; exit 1; }\nwarn(){ echo "$1" >&2; }\n. "$1"\nlink_agent_skills'
    return subprocess.run(
        ["sh", "-eu", "-c", script, "sh", ROOT / "scripts/agents/link-skills.sh"],
        cwd=home, check=True, timeout=15, capture_output=True, text=True,
        env={"HOME": str(home), "DOTFILES_ROOT": str(root), "PATH": path},
    )


def run_manage(target, *args, env, cwd, timeout=30):
    if isinstance(target, (list, tuple)):
        command = [*target, *args]
    else:
        command = [sys.executable, "-IB", "-X", "utf8", target, *args]
    return subprocess.run(
        command, env=env, cwd=cwd, stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", timeout=timeout,
    )
