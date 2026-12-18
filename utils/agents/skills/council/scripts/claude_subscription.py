"""Report only whether the current Claude CLI uses a paid Claude subscription."""

from datetime import datetime, timezone
import json
import subprocess


def available():
    try:
        status = subprocess.run(
            ["claude", "auth", "status", "--json"],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=5, check=True,
        )
        data = json.loads(status.stdout)
        if not isinstance(data, dict):
            return False
        expiry = data.get("loginExpiresAt")
        if expiry is not None:
            expires = datetime.fromisoformat(expiry.replace("Z", "+00:00"))
            if expires <= datetime.now(timezone.utc):
                return False
        return (
            data.get("loggedIn") is True
            and data.get("authMethod") == "claude.ai"
            and data.get("apiProvider") == "firstParty"
            and data.get("subscriptionType") in ("pro", "max", "ultra", "team", "enterprise")
        )
    except (OSError, subprocess.SubprocessError, ValueError, TypeError, AttributeError):
        return False


if __name__ == "__main__":
    print("available" if available() else "skip")
