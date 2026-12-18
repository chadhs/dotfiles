"""Read or explicitly set the current user's council roster.  Never contact providers."""

import argparse
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "manage-skills/scripts"))
import settings


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--init", action="store_true", help="initialize auto council settings without overwriting a roster")
    modes.add_argument("--save", action="store_true", help="validate and save a complete roster from JSON on stdin")
    args = parser.parse_args()
    try:
        if args.init:
            settings.initialize_council()
        if args.save:
            source, data = settings.save("council", sys.stdin.buffer.read())
        else:
            source, data = settings.read("council")
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    print(json.dumps({"source": source, **data}, indent=2))


if __name__ == "__main__":
    main()
