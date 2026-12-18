"""Run a repository-scoped GitHub CLI operation after matching SSH and API identities."""

import argparse
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile


class ScopeError(Exception):
    """A failed precondition.  Never include process output or credentials."""


def require(condition, message):
    if not condition:
        raise ScopeError(message)


def clean_environment(source):
    for name in ("GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE", "GIT_SSH", "GIT_SSH_COMMAND",
                 "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT", "GIT_CONFIG_GLOBAL",
                 "GIT_CONFIG_SYSTEM", "GIT_SSH_VARIANT"):
        require(not source.get(name), f"Conflicting {name} override.")
    # Retain the machine's direnv configuration and approval store, never its shell diff.
    return {k: v for k, v in source.items()
            if not k.startswith(("GH_", "GITHUB_", "GITLAB_", "GLAB_", "GIT_TRACE"))
            and (not k.startswith("DIRENV_") or k == "DIRENV_CONFIG")
            and k not in {"BASH_ENV", "ENV", "SHELLOPTS", "BASHOPTS", "OAUTH_TOKEN", "CI_JOB_TOKEN"}}


@lru_cache(maxsize=None)
def tool(name):
    # Resolve each tool once from the original PATH.  In particular, avoid
    # Windows' implicit search for executables in the current checkout.
    filename = name + ".exe" if os.name == "nt" else name
    for directory in os.get_exec_path():
        candidate = Path(directory) / filename
        if candidate.is_absolute() and candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)
    raise ScopeError(f"Cannot find {name} on the configured PATH.")


def probe(cmd, env, cwd=None, *, ok=(0,)):
    result = subprocess.run([tool(cmd[0]), *cmd[1:]], env=env, cwd=cwd, stdin=subprocess.DEVNULL,
                            capture_output=True, timeout=30)
    require(result.returncode in ok, f"{cmd[0]} verification failed.  Check the selected profile and access.")
    return result


def git(env, *args, cwd=None):
    return os.fsdecode(probe(["git", *args], env, cwd).stdout).rstrip("\r\n")


def checkout(env, requested):
    root = Path(git(env, "rev-parse", "--show-toplevel")).resolve(strict=True)
    first = git(env, "worktree", "list", "--porcelain", "-z").split("\0", 1)[0]
    require(first.startswith("worktree "), "Cannot identify the primary checkout.")
    primary = Path(first[len("worktree "):]).resolve(strict=True)
    if root != primary:
        require(ssh_options(env, root) == ssh_options(env, primary),
                "The worktree and primary checkout select different Git SSH settings.")
    if requested is None:
        return root, primary, primary
    require(requested, "An explicit credential directory cannot be empty.")
    directory = Path(requested).expanduser().resolve(strict=True)
    require(directory in (primary, *primary.parents)
            and any((directory / name).is_file() for name in (".envrc", ".env")),
            "Select an existing credential directory at or above the primary checkout.")
    return root, primary, directory


def remote_target(url):
    # Use SSH for the independent identity check, even for an HTTPS fetch URL.
    match = re.fullmatch(
        r"(?:(?:ssh://git@|https://)([\w.-]+)(?::([0-9]+))?/|git@([\w.-]+):)"
        r"([\w.-]+/[\w.-]+?)(?:\.git)?/?", url, re.ASCII)
    require(match, "Unsupported or ambiguous remote.  Check the selected GitHub remote.")
    host, port, alias, repo = match.groups()
    require(all(part not in (".", "..") for part in repo.split("/")), "Invalid repository.")
    require(not (url.startswith("https:") and port), "Cannot infer SSH from a custom HTTPS port.")
    return host or alias, port, repo


def checkout_remote(env, remote, host, *, root=None, primary=None):
    # Ask Git for both effective destinations, including pushurl and pushInsteadOf.
    # Parsing each entire --all result as one URL rejects multiple destinations.
    def urls(directory):
        return (git(env, "remote", "get-url", "--all", remote, cwd=directory),
                git(env, "remote", "get-url", "--push", "--all", remote, cwd=directory))

    fetch, push = urls(root)
    if root != primary:
        require((fetch, push) == urls(primary),
                "The worktree and primary checkout select different Git remote URLs.")
    fetch_alias, fetch_port, repo = remote_target(fetch)
    push_alias, push_port, push_repo = remote_target(push)
    require(repo.lower() == push_repo.lower(), "Fetch and push repositories differ.")
    if fetch.startswith("https://"):
        require(fetch_alias.lower() == host, "Unexpected HTTPS fetch host.")
    else:
        require(not push.startswith("https://") and (fetch_alias, fetch_port) == (push_alias, push_port),
                "Fetch and push must use the same SSH alias and port.")
    if push.startswith("https://"):
        require(push_alias.lower() == host, "Unexpected HTTPS push host.")
    return push_alias, push_port, repo


def is_system_ssh(program):
    if program in ("ssh", "ssh.exe"):
        return True
    candidate = Path(program)
    if not candidate.is_absolute():
        return False
    try:
        return os.path.samefile(candidate, tool("ssh"))
    except (OSError, ScopeError):
        return False


def ssh_options(env, cwd=None):
    result = probe(["git", "config", "--show-scope", "-z", "--get", "core.sshCommand"],
                   env, cwd, ok=(0, 1))
    if result.returncode == 1:
        return []  # SSH config must still select one identity below.
    scope, _, command = os.fsdecode(result.stdout).rstrip("\0").partition("\0")
    require(scope in ("system", "global"), "Untrusted SSH command scope.  Check Git configuration.")
    # Never pass a Git command string to the shell.  Support the existing key selection
    # and SSH config files, and stop on wrappers or options we cannot reproduce.
    words = shlex.split(command)
    require(words and is_system_ssh(words[0]), "Unsupported SSH program.")
    options = []
    for i in range(1, len(words), 2):
        flag, value = words[i], words[i + 1] if i + 1 < len(words) else ""
        if flag in ("-i", "-F") and value:
            if os.name == "nt" and value.startswith("~") and env.get("HOME"):
                require(Path(env["HOME"]).resolve() == Path.home().resolve(),
                        "Git and Python may resolve the SSH home differently.")
            value = os.path.expanduser(value)
            require(os.path.isabs(value), "Expected an absolute SSH configuration or key path.")
        else:
            require(flag == "-o" and value.lower() == "identitiesonly=yes",
                    "Unsupported Git SSH option.  Cannot verify key selection.")
        options += [flag, value]
    return options


def ssh_login(env, alias, port, host):
    ssh = ["ssh", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
           "-o", "UpdateHostKeys=no", "-o", "ControlMaster=no", "-o", "ControlPath=none",
           "-o", "ClearAllForwardings=yes", "-o", "ForwardAgent=no",
           "-o", "AddKeysToAgent=no", "-o", "PermitLocalCommand=no",
           "-o", "PreferredAuthentications=publickey",
           *ssh_options(env)]
    if port:
        ssh += ["-p", port]
    destination = "git@" + alias
    config = probe([*ssh, "-G", destination], env).stdout.decode().splitlines()
    fields = dict(line.split(" ", 1) for line in config if " " in line)
    endpoint = fields.get("hostname", "").lower()
    github_443 = (host, endpoint, fields.get("port")) == ("github.com", "ssh.github.com", "443")
    require((endpoint == host or github_443) and fields.get("user") == "git",
            "The resolved SSH host or user doesn't match the intended GitHub host.")
    require(fields.get("identitiesonly") == "yes"
            and sum(line.startswith("identityfile ") for line in config) == 1
            and "certificatefile" not in fields,
            "SSH must select one configured identity with IdentitiesOnly enabled.")
    result = probe([*ssh, "-T", destination], env, ok=(1,))
    greeting = re.fullmatch(
        rb"Hi ([A-Za-z0-9_-]+)! You've successfully authenticated, but GitHub does not provide shell access\.",
        (result.stdout + result.stderr).strip())
    require(greeting, "Cannot verify the GitHub account from the SSH greeting.")
    return greeting[1].decode()


def load_credentials(env, directory, host, *, explicit):
    # Read only the source path and credential variables from direnv's JSON export.
    # The loader cannot redirect gh through a different PATH, host, or repository.
    loader_env = {**env, "HOME": str(Path.home())} if os.name == "nt" and not env.get("HOME") else env
    result = probe(["direnv", "export", "json"], loader_env, cwd=directory)
    raw = result.stdout.strip()
    values = json.loads(raw) if raw else {}
    require(isinstance(values, dict), "Invalid credential loader response.")

    def field(name):
        value = values.get(name)
        require(value is None or isinstance(value, str), "Invalid credential loader response.")
        return value or ""

    loaded_raw = field("DIRENV_FILE")
    require(loaded_raw, "direnv did not load the intended scope.  Check its approval and dotenv settings.")
    loaded = Path(loaded_raw)
    roots = (directory,) if explicit else (directory, *directory.parents)
    require(loaded.is_absolute() and loaded.name in (".envrc", ".env")
            and loaded.parent.resolve(strict=True) in roots,
            "direnv did not load the intended scope.  Check its approval and dotenv settings.")
    public = (field("GH_TOKEN"), field("GITHUB_TOKEN"))
    enterprise = (field("GH_ENTERPRISE_TOKEN"), field("GITHUB_ENTERPRISE_TOKEN"))
    config_dir = field("GH_CONFIG_DIR")
    if host in ("github.com", "github.localhost") or host.endswith(".ghe.com"):
        key, selected, other = "GH_TOKEN", public, enterprise
    else:
        key, selected, other = "GH_ENTERPRISE_TOKEN", enterprise, public
    tokens = set(filter(None, selected))
    if tokens:
        require(len(tokens) == 1 and not any(other) and not config_dir,
                "Conflicting credentials in the selected scope.")
        token = tokens.pop()
        require(not any(c.isspace() for c in token), "Invalid project token.")
        return {key: token}, token
    require(not any(other), "No project token for the intended host.  Check the approved direnv scope.")
    if config_dir:
        path = Path(config_dir)
        require(path.is_absolute() and path.is_dir(),
                "Invalid GH_CONFIG_DIR in the selected scope.")
        return {"GH_CONFIG_DIR": str(path.resolve(strict=True))}, None
    raise ScopeError("No project credentials for the intended host.  Check the approved direnv scope.")


# No aliases, extensions, login/config commands, implicit pushes, or arbitrary hosts.
ACTIONS = {
    "pr": "list view diff checks create edit comment review ready merge close reopen",
    "issue": "list view create edit comment close reopen",
    "run": "list view rerun watch cancel",
    "workflow": "list view run",
}

# The PR workflow needs thread IDs and resolution.  Bind these two GraphQL
# operations here, since a caller-supplied document could select any repository.
THREADS = """query($owner:String!, $name:String!, $number:Int!, $endCursor:String) {
  repository(owner:$owner, name:$name) { pullRequest(number:$number) {
    reviewThreads(first:100, after:$endCursor) {
      nodes { id isResolved isOutdated viewerCanResolve path line comments(first:1) { nodes { databaseId } } }
      pageInfo { hasNextPage endCursor }
    }
  } }
}"""
RESOLVE = """mutation($id:ID!) {
  resolveReviewThread(input:{threadId:$id}) { thread { id isResolved } }
}"""


def require_reviewed_merge(options):
    # Consume value flags explicitly, so a subject or body cannot stand in for the pin.
    pins = []
    args = iter(options)
    for arg in args:
        if arg in ("--squash", "--merge", "--rebase"):
            continue
        flag, equals, value = arg.partition("=")
        require(flag in ("--match-head-commit", "--subject", "--body", "--body-file",
                         "--author-email", "-t", "-b", "-F"),
                "Only normal merge strategies, commit metadata, and a reviewed head are supported.")
        if not equals:
            value = next(args, None)
            require(value is not None and not value.startswith("--"), "Missing merge option value.")
        if flag == "--match-head-commit":
            pins.append(value)
    require(len(pins) == 1 and re.fullmatch(r"(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})", pins[0]),
            "Supply exactly one --match-head-commit with the full reviewed commit SHA.")


# Branch changes belong to Git or guarded pr merge.  Keep REST status reads.
BRANCH_CHANGES = re.compile(
    r"pulls/[0-9]+/(?:merge|update-branch)|merges|merge-upstream|git/refs(?:/.*)?|"
    r"contents(?:/.*)?|branches/.+/rename", re.I)


def require_status_read(options):
    for index, arg in enumerate(options):
        flag, equals, value = arg.partition("=")
        if flag in ("--method", "-X"):
            if not equals:
                value = options[index + 1] if index + 1 < len(options) else ""
            require(value.upper() == "GET", "Use Git or pr merge for authorized branch changes.")
        require(flag not in ("--input", "--field", "--raw-field", "-F", "-f"),
                "Merge and ref status checks must be read-only.")


def bind_command(args, host, repo):
    require(len(args) >= 2, "Provide a repository command after --.")
    group, action, *options = args
    for arg in options:
        require("://" not in arg and arg.split("=", 1)[0] not in {
            "--", "--repo", "--hostname", "--host", "--header", "--verbose", "--web",
            "--editor", "--debug", "--config", "--recover", "--delete-branch",
        }, "Conflicting CLI option or URL.  Use numeric IDs and --body-file for rich text.")
        if arg.startswith("-") and not arg.startswith("--") and arg != "-":
            require(arg in ("-f", "-F", "-X", "-q", "-t", "-b", "-B", "-L"),
                    "Use long option names without repository or host overrides.")
    if group in ("threads", "resolve-thread"):
        require(re.fullmatch("[0-9]+", action) and len(options) == (1 if group == "resolve-thread" else 0),
                "Use threads NUMBER or resolve-thread NUMBER THREAD_ID.")
        owner, name = repo.split("/")
        return ["api", "graphql", "--hostname", host, "--paginate", "--slurp", "-f", "query=" + THREADS,
                "-f", "owner=" + owner, "-f", "name=" + name, "-F", "number=" + action]
    if group == "api":
        prefix = "repos/{owner}/{repo}"
        if action == prefix or action.startswith(prefix + "/"):
            action = "repos/" + repo + action[len(prefix):]
        require((action == "repos/" + repo or action.startswith("repos/" + repo + "/"))
                and re.fullmatch(r"[\w./-]+", action, re.ASCII)
                and not any(p in ("", ".", "..") for p in action.split("/")),
                "Use a repository-relative REST endpoint under repos/{owner}/{repo}.")
        endpoint = action[len("repos/" + repo + "/"):]
        if BRANCH_CHANGES.fullmatch(endpoint):
            require_status_read(options)
        return ["api", action, "--hostname", host, *options]
    require(action in ACTIONS.get(group, "").split(), "Unsupported GitHub operation.")
    if group in ("pr", "issue") and action not in ("list", "create"):
        require(options and re.fullmatch("[0-9]+", options[0]), "Give the numeric PR or issue first.")
    if (group, action) == ("pr", "merge"):
        require_reviewed_merge(options[1:])
    if (group, action) == ("pr", "create"):
        require(all(flag in options and options.index(flag) + 1 < len(options)
                    and not options[options.index(flag) + 1].startswith("-")
                    for flag in ("--head", "--base")), "Specify the published --head and intended --base.")
    return [*args, "--repo", f"{host}/{repo}"]


def resolve_command(pages, thread_id, host):
    try:
        matches = []
        for page in pages:
            require(not page.get("errors"), "Incomplete thread response.")
            pr = page["data"]["repository"]["pullRequest"]
            matches.extend(t for t in pr["reviewThreads"]["nodes"] if t["id"] == thread_id)
        require(len(matches) == 1 and matches[0]["viewerCanResolve"] and not matches[0]["isResolved"],
                "Cannot confirm an open, resolvable thread on the selected PR.")
    except (AttributeError, KeyError, TypeError):
        raise ScopeError("Incomplete thread response.") from None
    return ["api", "graphql", "--hostname", host, "-f", "query=" + RESOLVE, "-f", "id=" + thread_id]


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--remote", default="origin", help="Git remote for the operation")
    parser.add_argument("--host", default="github.com", help="Independently trusted GitHub hostname")
    parser.add_argument("--env-dir", help="Known approved credential root above the primary checkout")
    parser.add_argument("command", nargs=argparse.REMAINDER, help="-- pr view 42, or -- check")
    args = parser.parse_args(argv)
    require(args.command[:1] == ["--"], "Separate helper options and the command with --.")
    host = args.host.lower()
    require(re.fullmatch(r"[a-z0-9][a-z0-9.-]*\.[a-z0-9-]+", host)
            and re.fullmatch(r"[\w.][\w./-]*", args.remote), "Invalid hostname or remote.")
    env = clean_environment(os.environ)
    root, primary, directory = checkout(env, args.env_dir)
    alias, port, repo = checkout_remote(env, args.remote, host, root=root, primary=primary)
    operation = args.command[1:]
    command = None if operation == ["check"] else bind_command(operation, host, repo)
    expected = ssh_login(env, alias, port, host)
    credentials, token = load_credentials(env, directory, host, explicit=args.env_dir is not None)
    with tempfile.TemporaryDirectory(prefix="scoped-gh-") as config:
        env.update(GH_HOST=host, GH_REPO=f"{host}/{repo}", GH_CONFIG_DIR=config,
                   GH_PROMPT_DISABLED="1", GH_NO_UPDATE_NOTIFIER="1", GH_TELEMETRY="0")
        env.update(credentials)
        login = probe(["gh", "api", "--hostname", host, "user", "--jq", ".login"], env, root)
        require(login.stdout.strip().lower() == expected.lower().encode(),
                "The GitHub CLI login does not match the SSH account.  Repository access stopped.")
        if command is None:
            print(f"Verified {expected} for {host}/{repo}.")
            return 0
        if operation[0] == "resolve-thread":
            listing = probe(["gh", *command], env, root)
            command = resolve_command(json.loads(listing.stdout), operation[2], host)
        result = subprocess.run([tool("gh"), *command], env=env, cwd=root, capture_output=True)
        for stream, data in ((sys.stdout, result.stdout), (sys.stderr, result.stderr)):
            if token:
                data = data.replace(token.encode(), b"[redacted]")
            stream.buffer.write(data)
        return result.returncode


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except ScopeError as exc:
        print(f"scoped_gh: {exc}", file=sys.stderr)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        print("scoped_gh: Cannot verify scope or run the command.  Check tools, access, and configuration.",
              file=sys.stderr)
    sys.exit(1)
