"""Inspect agent skills, repair managed links, or configure council and acceleration."""

import argparse
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import sys

# Use the checkout containing this script, even when invoked via a skill link
# with Python's isolated mode.  Never import modules from a scanned skill.
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import audit
import links
import settings


def selection(name, *, save=False):
    if save:
        source, data = settings.save(name, sys.stdin.buffer.read())
    else:
        source, data = settings.read(name)
    return {"source": source, **data}


def report(details=False, *, show=False):
    status = audit.audit(details)
    changes, problems = links.plan()
    if changes:
        print(f"Run 'setup skills' to apply {len(changes)} pending link changes.")
        if details:
            for change in changes:
                print(f"  Would {change.action} {audit.display(change.path)}")
    for message in sorted(problems):
        print(message)
    for name in settings.PARSERS:
        try:
            current = selection(name)
        except (OSError, ValueError) as exc:
            print(f"{name}: {exc}.  Check the settings before configuring this machine.")
            status = 1
        else:
            if show:
                print(f"\n{name.capitalize()} preferences")
                print(json.dumps(current, indent=2))
            else:
                local = str(settings.DIRECTORY / f"{name}.json") == current["source"]
                if not local:
                    print(f"{name}: unconfigured (auto; run 'setup skills' or 'configure {name}')")
                elif (name == "council" and current.get("mode") == "auto") or (
                    name == "accelerate" and not current.get("swarm") and not current.get("zerg")
                ):
                    print(f"{name}: auto")
                else:
                    print(f"{name}: machine preferences")
    return status or int(bool(problems)), changes


def setup(details):
    # Start with the same inventory as audit.  Missing links are expected on
    # bootstrap.  The final report determines which issues still need attention.
    with redirect_stdout(StringIO()):
        initial, changes = report()
    print("Initial audit:", "attention needed" if initial or changes else "clean")
    count, failed = 0, False
    for change in changes:
        try:
            change.apply()
        except OSError as exc:
            print(f"Cannot {change.action} {audit.display(change.path)}: {exc}")
            failed = True
        else:
            print(f"  {change.action} {audit.display(change.path)}")
            count += 1
    print(f"Setup: {count} changes.  Final audit:")
    status, pending = report(details)
    return int(bool(status or pending or failed))


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    commands = parser.add_subparsers(dest="action", required=True)
    for action in ("audit", "show", "setup"):
        command = commands.add_parser(action)
        command.add_argument("--details", action="store_true", help="include paths and descriptions")
        if action == "show":
            command.add_argument("section", nargs="?", choices=settings.PARSERS)
    configure = commands.add_parser("configure", help="validate and save JSON on stdin")
    configure.add_argument("section", choices=settings.PARSERS)
    args = parser.parse_args()
    try:
        if getattr(args, "section", None):
            print(json.dumps(selection(args.section, save=args.action == "configure"), indent=2))
            return 0
        if args.action == "setup":
            return setup(args.details)
        status, _ = report(args.details, show=args.action == "show")
        return status
    except (OSError, ValueError, RuntimeError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    sys.exit(main())
