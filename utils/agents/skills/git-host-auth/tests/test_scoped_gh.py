"""Exercise the helper in disposable Git checkouts with no network or real logins."""

import importlib.util
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


HELPER = Path(__file__).resolve().parents[1] / "scripts/scoped_gh.py"
SPEC = importlib.util.spec_from_file_location("scoped_gh", HELPER)
scoped = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(scoped)


class ScopeTests(unittest.TestCase):
    """Platform-independent checks require no external tools."""

    def test_environment_is_private_and_keeps_loader_config(self):
        inherited = dict(DIRENV_CONFIG="profile", PATH="bin", DIRENV_DIFF="stale", GH_DEBUG="api",
                         GH_CONFIG_DIR="foreign", GH_TOKEN="foreign", GITHUB_TOKEN="foreign",
                         GH_HOST="other", GITLAB_TOKEN="other", BASH_ENV="other")
        self.assertEqual(scoped.clean_environment(inherited), {"PATH": "bin", "DIRENV_CONFIG": "profile"})
        self.assertEqual(inherited["GH_TOKEN"], "foreign")
        for key in ("GIT_DIR", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_SSH_COMMAND",
                    "GIT_SSH_VARIANT", "GIT_CONFIG_COUNT", "GIT_WORK_TREE"):
            with self.subTest(key=key), self.assertRaises(scoped.ScopeError):
                scoped.clean_environment({key: "override"})

    def test_remote_formats_and_unusable_destinations(self):
        for url in ("git@alias:org/name.git", "https://alias/org/name", "ssh://git@alias/org/name.git"):
            self.assertEqual(scoped.remote_target(url), ("alias", None, "org/name"))
        for url in ("file:///tmp/project", "https://dummy@host/owner/repo", "git@alias:../name",
                    "git@one:org/name\ngit@two:org/name"):
            with self.subTest(url=url), self.assertRaises(scoped.ScopeError):
                scoped.remote_target(url)

    def test_matching_remotes_and_mixed_transport(self):
        ssh = "git@client:org/project.git"
        https = "https://github.com/org/project.git"
        for fetch, push, alias in ((ssh, "ssh://git@client/org/project", "client"),
                                   (https, ssh, "client"), (https, https, "github.com")):
            with self.subTest(fetch=fetch, push=push), patch.object(scoped, "git", side_effect=[fetch, push]):
                self.assertEqual(scoped.checkout_remote({}, "upstream", "github.com"), (alias, None, "org/project"))
        for fetch, push in ((ssh, https), (https, https.replace("github.com", "unrelated.example.org")),
                            (ssh, ssh + "\n" + ssh), (https, "git@client:other/project.git")):
            with self.subTest(fetch=fetch, push=push), patch.object(scoped, "git", side_effect=[fetch, push]):
                with self.assertRaises(scoped.ScopeError):
                    scoped.checkout_remote({}, "upstream", "github.com")

    def test_host_and_repository_are_bound_for_writes_and_reads(self):
        create = ["pr", "create", "--head", "fix", "--base", "main", "--draft", "--body-file", "-"]
        self.assertEqual(scoped.bind_command(create, "github.com", "one/two"),
                         create + ["--repo", "github.com/one/two"])
        api = ["api", "repos/{owner}/{repo}/pulls/42/comments", "--paginate"]
        self.assertEqual(scoped.bind_command(api, "git.example.org", "one/two"),
                         ["api", "repos/one/two/pulls/42/comments", "--hostname", "git.example.org", "--paginate"])
        for args in ("pr view 42 --repo=someone/else", "pr view 42 -Rother/repo", "pr view 42 --web",
                     "pr view https://github.com/someone/else/pull/42", "api repos/other/repo",
                     "api repos/one/two/../else", "api repos/one/two --hostname elsewhere",
                     "api repos/one/two -H test", "api graphql", "auth token", "auth switch",
                     "pr create --base main", "config set alias"):
            with self.subTest(args=args), self.assertRaises(scoped.ScopeError):
                scoped.bind_command(args.split(), "github.com", "one/two")

    def test_pr_merge_requires_one_full_explicit_head_without_automation(self):
        sha = "0123456789abcdef" * 2 + "01234567"
        merge = ["pr", "merge", "42"]
        pin = ["--match-head-commit", sha]
        for flags in (["--squash", *pin, "--subject", "Title"], [f"--match-head-commit={sha}", "--merge"]):
            args = merge + flags
            self.assertEqual(scoped.bind_command(args, "github.com", "one/two"),
                             args + ["--repo", "github.com/one/two"])
        for flags in ([], ["--match-head-commit"], ["--match-head-commit", sha[:7]],
                      ["--match-head-commit=" + "z" * 40], [*pin, *pin], [*pin, f"--match-head-commit={sha}"],
                      ["--body", f"--match-head-commit={sha}"], [*pin, "--admin"], ["--auto", *pin],
                      [*pin, "--auto=true"], [*pin, "--disable-auto"]):
            with self.subTest(flags=flags), self.assertRaises(scoped.ScopeError):
                scoped.bind_command(merge + flags, "github.com", "one/two")

    def test_rest_pr_merge_endpoint_only_allows_reading_status(self):
        endpoint = ["api", "repos/{owner}/{repo}/pulls/42/merge"]
        for flags in ([], ["--method", "GET"], ["-X", "GET"]):
            self.assertEqual(scoped.bind_command(endpoint + flags, "github.com", "one/two")[1],
                             "repos/one/two/pulls/42/merge")
        for flags in (["-X", "PUT"], ["--method=PUT"], ["--method", "PUT", "--method", "GET"],
                      ["--input", "-"], ["-f", "merge_method=squash"]):
            with self.subTest(flags=flags), self.assertRaises(scoped.ScopeError):
                scoped.bind_command(endpoint + flags, "github.com", "one/two")

    def test_rest_cannot_merge_or_move_branch_refs(self):
        for endpoint, method in (
            ("merges", "POST"), ("merge-upstream", "POST"), ("pulls/42/update-branch", "PUT"),
            ("git/refs", "POST"), ("git/refs/heads/fix", "PATCH"), ("git/refs/heads/topic", "DELETE"),
            ("contents/README.md", "PUT"), ("branches/main/rename", "POST"),
        ):
            args = ["api", "repos/{owner}/{repo}/" + endpoint]
            with self.subTest(endpoint=endpoint, method=method):
                self.assertEqual(scoped.bind_command(args, "github.com", "one/two")[1],
                                 "repos/one/two/" + endpoint)
                with self.assertRaises(scoped.ScopeError):
                    scoped.bind_command(args + ["--method", method], "github.com", "one/two")
                with self.assertRaises(scoped.ScopeError):
                    scoped.bind_command(args + ["-f", "dummy=field"], "github.com", "one/two")

    def test_enterprise_and_public_token_scopes_are_separate(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(scoped, "probe") as probe:
            scope = Path(tmp).resolve()
            payload = {"DIRENV_FILE": str(scope / ".envrc"), "GITHUB_ENTERPRISE_TOKEN": "enterprise"}
            probe.return_value.stdout = json.dumps(payload).encode()
            self.assertEqual(scoped.load_credentials({}, scope, "git.example.org", explicit=True),
                             ({"GH_ENTERPRISE_TOKEN": "enterprise"}, "enterprise"))
            with self.assertRaises(scoped.ScopeError):
                scoped.load_credentials({}, scope, "github.com", explicit=True)

    def test_gh_config_dir_scope_and_credential_conflicts(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(scoped, "probe") as probe:
            scope = Path(tmp).resolve()
            cfg = scope / "gh-work"
            cfg.mkdir()
            envrc = str(scope / ".envrc")
            probe.return_value.stdout = json.dumps({"DIRENV_FILE": envrc, "GH_CONFIG_DIR": str(cfg)}).encode()
            self.assertEqual(scoped.load_credentials({}, scope, "github.com", explicit=True),
                             ({"GH_CONFIG_DIR": str(cfg)}, None))
            for bad in (
                {},
                {"DIRENV_FILE": envrc},
                {"DIRENV_FILE": envrc, "GH_CONFIG_DIR": "relative/path"},
                {"DIRENV_FILE": envrc, "GH_CONFIG_DIR": str(scope / "missing")},
                {"DIRENV_FILE": envrc, "GH_CONFIG_DIR": str(cfg), "GH_TOKEN": "dummy"},
                {"DIRENV_FILE": envrc, "GH_CONFIG_DIR": str(cfg), "GH_ENTERPRISE_TOKEN": "dummy"},
            ):
                with self.subTest(bad=bad):
                    probe.return_value.stdout = json.dumps(bad).encode() if bad else b""
                    with self.assertRaises(scoped.ScopeError):
                        scoped.load_credentials({}, scope, "github.com", explicit=True)

    def test_ssh_options_accepts_resolved_system_ssh_and_rejects_other_binaries(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            real_ssh = root / "ssh.exe"
            real_ssh.write_text("")
            other_ssh = root / "other-ssh.exe"
            other_ssh.write_text("")
            key = root / "id_ed25519"
            key.write_text("")
            with patch.object(scoped, "tool", return_value=str(real_ssh)), \
                    patch.object(scoped, "probe") as probe:
                probe.return_value.returncode = 0
                probe.return_value.stdout = (
                    f"global\0{real_ssh.as_posix()} -i {key.as_posix()} -o IdentitiesOnly=yes\0".encode()
                )
                self.assertEqual(scoped.ssh_options({}), ["-i", key.as_posix(), "-o", "IdentitiesOnly=yes"])
                for bad_program in (other_ssh.as_posix(), "bin/ssh", "plink.exe"):
                    with self.subTest(bad_program=bad_program):
                        probe.return_value.stdout = (
                            f"global\0{bad_program} -i {key.as_posix()} -o IdentitiesOnly=yes\0".encode()
                        )
                        with self.assertRaises(scoped.ScopeError):
                            scoped.ssh_options({})

    def test_thread_resolution_requires_a_current_resolvable_thread_on_that_pr(self):
        query = scoped.bind_command(["resolve-thread", "42", "thread-1"], "github.com", "one/two")
        for field in ("owner=one", "name=two", "number=42", "--paginate", "--slurp"):
            self.assertIn(field, query)
        thread = {"id": "thread-1", "viewerCanResolve": True, "isResolved": False}
        pr = {"reviewThreads": {"nodes": [thread]}}
        pages = [{"data": {"repository": {"pullRequest": pr}}}]
        command = scoped.resolve_command(pages, "thread-1", "github.com")
        self.assertIn("id=thread-1", command)
        with self.assertRaises(scoped.ScopeError):
            scoped.resolve_command(pages, "other", "github.com")
        for changes in ({"isResolved": True}, {"isResolved": False, "viewerCanResolve": False}):
            thread.update(changes)
            with self.assertRaises(scoped.ScopeError):
                scoped.resolve_command(pages, "thread-1", "github.com")

    def test_ambiguous_ssh_or_wrong_host_stops_before_login(self):
        for config in (b"hostname other.example.org\nidentityfile one", b"hostname github.com\n"
                       b"identityfile one\nidentityfile two", b"hostname github.com"):
            with self.subTest(config=config), patch.object(scoped, "ssh_options", return_value=[]), \
                    patch.object(scoped, "probe") as probe:
                probe.return_value.stdout = b"user git\nidentitiesonly yes\n" + config
                with self.assertRaises(scoped.ScopeError):
                    scoped.ssh_login({}, "alias", None, "github.com")
                probe.assert_called_once()

# The SSH account depends only on Git's selected key.  GitHub CLI chooses
# its login independently, including a working global login when no token
# is present.  Log even an attempted fallback, without recording tokens.
STUB = r'''#!/usr/bin/env python3
import json
import os
from pathlib import Path
import sys

tool = Path(__file__)
args = sys.argv[1:]
if tool.name == "ssh":
    key = Path(args[args.index("-i") + 1])
    login = {"first": "alice", "second": "bob"}[key.name]
    port = args[args.index("-p") + 1] if "-p" in args else "22"
    with (tool.parent / "ssh-log").open("a") as log:
        print(args[-1], port, file=log)
    if "-G" in args:
        print(f"hostname github.com\nuser git\nport {port}\nidentitiesonly yes")
        print("identityfile", key)
    else:
        assert "-T" in args
        assert all(flag in args for flag in ("BatchMode=yes", "StrictHostKeyChecking=yes",
                                              "ControlPath=none", "ControlMaster=no"))
        print(f"Hi {login}! You've successfully authenticated, but GitHub does not provide shell access.",
              file=sys.stderr)
        sys.exit(1)
elif tool.name == "direnv":
    assert args == ["export", "json"], args
    for name in ("GH_TOKEN", "GITHUB_TOKEN", "GH_ENTERPRISE_TOKEN", "GITHUB_ENTERPRISE_TOKEN",
                 "GH_CONFIG_DIR", "GH_HOST", "GH_REPO", "DIRENV_DIFF"):
        assert name not in os.environ, name
    root = Path.cwd().resolve()
    fixture = next((p / ".envrc" for p in (root, *root.parents) if (p / ".envrc").exists()), None)
    if fixture is not None:
        exported = {"DIRENV_FILE": str(fixture)}
        for line in fixture.read_text().splitlines():
            if not line.strip():
                continue
            name, value = line.removeprefix("export ").split("=", 1)
            exported[name] = value.strip('"')
        print(json.dumps(exported))
else:
    token = os.getenv("GH_TOKEN") or os.getenv("GITHUB_TOKEN")
    config_dir = os.getenv("GH_CONFIG_DIR")
    if token:
        login = {"dummy-personal": "alice", "dummy-client": "bob"}.get(token, "unknown")
    elif config_dir and (Path(config_dir) / "login").is_file():
        login = (Path(config_dir) / "login").read_text().strip()
    else:
        login = "bob"
    with (tool.parent / "calls").open("a") as log:
        print(args[0], login, file=log)
    assert "GH_DEBUG" not in os.environ and "GITHUB_TOKEN" not in os.environ
    assert os.environ.get("GH_PROMPT_DISABLED") == "1"
    assert os.environ.get("GH_CONFIG_DIR") != "other"
    if args[0] == "api" and "user" in args:
        assert "user" in args and ".login" in args
        assert args[args.index("--hostname") + 1] == "github.com"
        print(login)
    elif args[0] == "api":
        assert args[1:] == ["repos/shared/project/pulls/42/comments", "--hostname", "github.com", "--paginate"]
        print("[]")
    else:
        assert args[:3] in (["pr", "view", "42"], ["pr", "comment", "42"])
        repo = args[args.index("--repo") + 1] if "--repo" in args else os.getenv("GH_REPO")
        assert repo == "github.com/shared/project"
        print(Path.cwd())
        if (tool.parent / "fail").exists():
            print(token, file=sys.stderr)
            sys.exit(23)
'''


@unittest.skipUnless(os.name == "posix" and shutil.which("git"), "POSIX executable fixtures and Git")
class ScopedGitHubTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name).resolve()
        self.bin = self.home / "bin"
        self.bin.mkdir()
        self.calls = self.bin / "calls"
        self.env = {"HOME": str(self.home), "GIT_CONFIG_NOSYSTEM": "1", "PATH": str(self.bin)}
        (self.bin / "git").symlink_to(shutil.which("git"))
        (self.bin / "python3").symlink_to(sys.executable)
        for name in ("ssh", "direnv", "gh"):
            stub = self.bin / name
            stub.write_text(STUB)
            stub.chmod(0o700)

    def git(self, cwd, *args):
        subprocess.run(["git", *args], cwd=cwd, env=self.env, check=True,
                       capture_output=True, text=True, timeout=10)

    def checkout(self, key, exports):
        scope = self.home / key
        repo = scope / "project"
        repo.mkdir(parents=True)
        (scope / ".envrc").write_text(exports)
        identity = self.home / ".ssh" / key
        identity.parent.mkdir(exist_ok=True)
        identity.touch(mode=0o600)
        config = scope / "profile"
        self.git(scope, "config", "--file", config, "core.sshCommand",
                 f"ssh -o IdentitiesOnly=yes -i {shlex.quote(str(identity))}")
        self.git(scope, "config", "--global", f"includeIf.gitdir:{scope}/.path", config)
        self.git(repo, "init", "-b", "main")
        self.git(repo, "remote", "add", "origin", "git@github.com:shared/project.git")
        return repo

    def invoke(self, cwd, *options, command=("pr", "view", "42"), **inherited):
        self.calls.write_text("")
        result = subprocess.run(
            [sys.executable, "-IB", HELPER, *options, "--", *command],
            cwd=cwd, env={**self.env, **inherited}, input="", capture_output=True,
            text=True, timeout=15,
        )
        self.assertNotIn("dummy-", result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        return result, self.calls.read_text().splitlines()

    def test_path_selects_identity_even_with_inherited_personal_token(self):
        personal = self.checkout("first", "export GH_TOKEN=dummy-personal")
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        result, calls = self.invoke(personal)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, ["api alice", "pr alice"])
        result, calls = self.invoke(client, GH_TOKEN="dummy-personal", GITHUB_TOKEN="dummy-personal",
                                    GH_ENTERPRISE_TOKEN="dummy-other", GITHUB_ENTERPRISE_TOKEN="dummy-other",
                                    GH_HOST="other.invalid", GH_REPO="other/repo", DIRENV_DIFF="stale",
                                    GH_DEBUG="api", GH_CONFIG_DIR="other")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, ["api bob", "pr bob"])

    def test_missing_or_conflicting_tokens_never_reach_cli(self):
        client = self.checkout("second", "")
        for exports in ("", "export GITHUB_TOKEN=", "export GH_TOKEN=dummy-client\nexport GITHUB_TOKEN=dummy-personal"):
            with self.subTest(exports=exports):
                (client.parent / ".envrc").write_text(exports)
                result, calls = self.invoke(client)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(calls, [])

    def test_https_fetch_uses_effective_ssh_push_alias_and_port(self):
        repo = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        self.git(repo, "remote", "set-url", "origin", "https://github.com/shared/project.git")
        self.git(repo, "config", "url.git@client:.pushInsteadOf", "https://github.com/")
        log = self.bin / "ssh-log"

        def check_endpoint(alias, port):
            log.write_text("")
            result, calls = self.invoke(repo)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(calls, ["api bob", "pr bob"])
            self.assertEqual(log.read_text().splitlines(), [f"git@{alias} {port}"] * 2)

        check_endpoint("client", "22")
        self.git(repo, "config", "remote.origin.pushurl", "ssh://git@override:2222/shared/project")
        check_endpoint("override", "2222")

    def test_unpinned_merge_stops_before_ssh_and_cli(self):
        repo = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        result, calls = self.invoke(repo, command=("pr", "merge", "42", "--squash"))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--match-head-commit", result.stderr)
        self.assertFalse((self.bin / "ssh-log").exists())
        self.assertEqual(calls, [])

    def test_ambiguous_or_disagreeing_remotes_stop_before_ssh_and_cli(self):
        repo = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        url = "git@github.com:shared/project.git"
        for fetch, pushes in (
            ([url], ["git@github.com:other/project.git"]),
            ([url], ["git@different:shared/project.git"]),
            ([url], ["ssh://git@github.com:2222/shared/project.git"]),
            ([url], [url, url]), ([url, url], [url]),
            (["https://elsewhere.invalid/shared/project.git"], [url]),
            ([url], ["https://dummy-host@github.com/shared/project.git"]),
        ):
            with self.subTest(fetch=fetch, pushes=pushes):
                self.git(repo, "config", "--replace-all", "remote.origin.url", fetch[0])
                for additional in fetch[1:]:
                    self.git(repo, "config", "--add", "remote.origin.url", additional)
                self.git(repo, "config", "--replace-all", "remote.origin.pushurl", pushes[0])
                for additional in pushes[1:]:
                    self.git(repo, "config", "--add", "remote.origin.pushurl", additional)
                log = self.bin / "ssh-log"
                log.write_text("")
                result, calls = self.invoke(repo)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(log.read_text(), "")
                self.assertEqual(calls, [])

    def test_wrong_login_stops_before_repository_access(self):
        client = self.checkout("second", "export GH_TOKEN=dummy-personal")
        result, calls = self.invoke(client)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(calls, ["api alice"])

    def test_read_and_write_each_require_a_fresh_login(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        result, calls = self.invoke(client, command=["api", "repos/{owner}/{repo}/pulls/42/comments", "--paginate"])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "[]")
        self.assertEqual(calls, ["api bob", "api bob"])
        comment = ["pr", "comment", "42", "--body", "Sample"]
        result, calls = self.invoke(client, command=comment)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, ["api bob", "pr bob"])
        (client.parent / ".envrc").write_text("export GH_TOKEN=dummy-personal")
        result, calls = self.invoke(client, command=comment)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(calls, ["api alice"])

    def test_linked_worktree_uses_primary_environment_and_keeps_its_cwd(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        self.git(client, "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                 "commit", "--allow-empty", "-m", "base")
        linked = self.home / "outside" / "review"
        self.git(client, "worktree", "add", "--detach", linked)
        (linked.parent / ".envrc").write_text("export GH_TOKEN=dummy-personal")
        result, calls = self.invoke(linked)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, ["api bob", "pr bob"])
        self.assertIn(str(linked), result.stdout)

    def test_host_command_failure_propagates_without_retry(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        (self.bin / "fail").touch()
        result, calls = self.invoke(client, "--env-dir", client.parent)
        self.assertEqual(result.returncode, 23, result.stderr)
        self.assertEqual(calls, ["api bob", "pr bob"])
        self.assertIn("[redacted]", result.stderr)

    def test_linked_worktree_rejects_a_different_push_rewrite_before_ssh(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        self.git(client, "remote", "set-url", "origin", "https://github.com/shared/project.git")
        self.git(client, "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                 "commit", "--allow-empty", "-m", "base")
        linked = self.home / "outside" / "review"
        self.git(client, "worktree", "add", "--detach", linked)
        rewrite = self.home / "primary-rewrite"
        self.git(client, "config", "--file", rewrite, "url.git@client:.pushInsteadOf", "https://github.com/")
        self.git(client, "config", "--global", f"includeIf.gitdir:{client}/.git.path", rewrite)
        result, calls = self.invoke(linked)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(calls, [])
        self.assertFalse((self.bin / "ssh-log").exists())

    def test_check_only_and_untrusted_local_override(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        result, calls = self.invoke(client, command=["check"])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("bob", result.stdout)
        self.assertEqual(calls, ["api bob"])
        self.git(client, "config", "--local", "core.sshCommand", "ssh -i /another/key")
        result, calls = self.invoke(client)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(calls, [])

    def test_explicit_scope_never_falls_back_to_a_parent(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        (client / ".env").write_text("OTHER=value")
        result, calls = self.invoke(client, "--env-dir", client)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(calls, [])

    def test_gh_config_dir_scope_works_without_tokens(self):
        cfg = self.home / "gh-client"
        cfg.mkdir()
        (cfg / "login").write_text("bob\n")
        client = self.checkout("second", f'export GH_CONFIG_DIR="{cfg}"')
        result, calls = self.invoke(client, GH_TOKEN="dummy-personal", GH_CONFIG_DIR="other")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, ["api bob", "pr bob"])
        (cfg / "login").write_text("alice\n")
        result, calls = self.invoke(client)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(calls, ["api alice"])

    @unittest.skipUnless(shutil.which("direnv"), "requires direnv")
    def test_real_direnv_with_isolated_approvals_and_ssh_and_gh_stubs(self):
        client = self.checkout("second", "export GITHUB_TOKEN=dummy-client")
        loader = self.bin / "direnv"
        loader.unlink()
        loader.symlink_to(shutil.which("direnv"))
        self.env["PATH"] += os.pathsep + os.defpath
        self.env["DIRENV_CONFIG"] = str(self.home)
        for name in (".envrc", ".env"):
            with self.subTest(name=name):
                target = client.parent / name
                if name == ".env":
                    (client.parent / ".envrc").rename(target)
                (self.home / "direnv.toml").write_text(
                    "[global]\nload_dotenv = true\n[whitelist]\nexact = " + json.dumps([str(target)]) + "\n")
                result, calls = self.invoke(client, GH_TOKEN="dummy-personal", DIRENV_DIFF="stale")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(calls, ["api bob", "pr bob"])


if __name__ == "__main__":
    unittest.main()
