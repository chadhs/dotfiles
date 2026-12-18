"""Exercise council's optional access check without using a real account."""

from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import runpy
import subprocess
import unittest
from unittest.mock import patch


CHECK = Path(__file__).resolve().parents[3] / "utils/agents/skills/council/scripts/claude_subscription.py"
SUBSCRIBED = dict(loggedIn=True, authMethod="claude.ai", apiProvider="firstParty",
                  subscriptionType="max", email="private@example.invalid")


class SubscriptionTests(unittest.TestCase):
    def check(self, response, expected="skip"):
        output = io.StringIO()
        with patch("subprocess.run") as run, redirect_stdout(output):
            if isinstance(response, Exception):
                run.side_effect = response
            else:
                run.return_value.stdout = json.dumps(response) if isinstance(response, dict) else response
            runpy.run_path(str(CHECK), run_name="__main__")
        run.assert_called_once()
        self.assertEqual(run.call_args.args[0], ["claude", "auth", "status", "--json"])
        self.assertEqual(output.getvalue(), expected + "\n")

    def test_subscription(self):
        self.check(SUBSCRIBED, "available")

    def test_no_confirmed_subscription(self):
        for change in (dict(loggedIn=False), dict(authMethod="api_key"),
                       dict(apiProvider="thirdParty"), dict(subscriptionType="free"),
                       dict(subscriptionType=None), dict(loginExpiresAt="2000-01-01T00:00:00Z")):
            with self.subTest(change=change):
                self.check({**SUBSCRIBED, **change})

    def test_unavailable_cli_or_status(self):
        for response in (FileNotFoundError(), subprocess.CalledProcessError(1, "claude"),
                         subprocess.TimeoutExpired("claude", 5), b"invalid", b"null"):
            with self.subTest(response=response):
                self.check(response)


if __name__ == "__main__":
    unittest.main()
