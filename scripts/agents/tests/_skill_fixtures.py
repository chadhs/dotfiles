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
        subprocess.run(["cmd.exe", "/d", "/c", "mklink", "/J", str(link), str(target)],
                       check=True, stdout=subprocess.DEVNULL)
    else:
        link.symlink_to(target, target_is_directory=True)

def remove_link(link):
    link.rmdir() if WINDOWS else link.unlink()

def symlink(link, target):
    link.parent.mkdir(parents=True, exist_ok=True)
    link.symlink_to(target)

def snapshot(root):
    """Include links and their targets without following dangling or directory links."""
    files, pending = {}, [root]
    while pending:
        for path in pending.pop().iterdir():
            info = path.lstat()
            if path.is_symlink() or (WINDOWS and info.st_reparse_tag == stat.IO_REPARSE_TAG_MOUNT_POINT):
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
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "SKILL.md").write_text(
        f"---\nname: {name}\ndescription: {description}\n---\n\nPrivate skill body.\n", encoding="utf-8")
    return folder

def home_env(home, root, path=None):
    env = dict(HOME=str(home), USERPROFILE=str(home), XDG_CONFIG_HOME=str(Path(home) / ".config"),
               TMPDIR=str(root), PATH=str(path if path is not None else Path(root) / "empty-bin"))
    if WINDOWS:
        env.update(HOME=str(Path(root) / "wrong home"), TEMP=str(root), TMP=str(root),
                   **{k: os.environ[k] for k in ("SystemRoot", "PATHEXT", "WINDIR", "COMSPEC") if k in os.environ})
    return env

def minimal_checkout(checkout, names=("story", "accelerate")):
    shared = Path(checkout) / SHARED
    shutil.copytree(ROOT / SHARED / "manage-skills", shared / "manage-skills",
                    ignore=shutil.ignore_patterns("__pycache__"))
    for rel in ("council/SKILL.md", "council/assets/defaults.json"):
        (shared / rel).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / SHARED / rel, shared / rel)
    for name in names:
        skill(shared, name)
    return shared

def deploy_skills(home, checkout=None, path=os.defpath):
    root = checkout if checkout is not None else Path(home) / "dotfiles"
    return subprocess.run(
        ["sh", "-eu", "-c", 'fail(){ echo "$1" >&2; exit 1; }\nwarn(){ echo "$1" >&2; }\n. "$1"\nlink_agent_skills',
         "sh", ROOT / "scripts/agents/link-skills.sh"], cwd=home, check=True, timeout=15,
        capture_output=True, text=True, env={"HOME": str(home), "DOTFILES_ROOT": str(root), "PATH": path})

def run_manage(manager, command, *options, env, cwd, timeout=30):
    return subprocess.run(
        [sys.executable, "-IB", "-X", "utf8", manager, command, *options], env=env, cwd=cwd,
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", timeout=timeout)
