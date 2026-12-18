"""Read and validate machine preferences.  Only explicit configuration writes."""

import json
import os
from pathlib import Path
import stat
import tempfile


DIRECTORY = Path.home() / ".agents"
MODES = ("swarm", "zerg")
AUTO_COUNCIL = {"mode": "auto"}


def unique_fields(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate JSON field")
        result[key] = value
    return result


def parse_roster(data):
    if not isinstance(data, dict):
        raise ValueError("expected an object containing only mode or only a reviewers array")
    if set(data) == {"mode"}:
        if data["mode"] != "auto":
            raise ValueError('council mode must be "auto"')
        return data
    if set(data) != {"reviewers"} or not isinstance(data["reviewers"], list):
        raise ValueError("expected an object containing only mode or only a reviewers array")
    models, vendors = set(), set()
    for index, entry in enumerate(data["reviewers"], 1):
        label = f"reviewer {index}"
        if not isinstance(entry, dict) or entry.keys() - {"provider", "vendor", "model", "effort", "optional"}:
            raise ValueError(f"{label} must contain only reviewer settings")
        for field in ("provider", "vendor", "model", "effort"):
            if field == "effort" and field not in entry:
                continue
            value = entry.get(field)
            if not isinstance(value, str) or not value or any(c.isspace() or not c.isprintable() for c in value):
                raise ValueError(f"{label} requires a nonempty {field} ID without whitespace")
        if not isinstance(entry.get("optional", False), bool):
            raise ValueError(f"{label} optional must be true or false")
        model = entry["model"].casefold()
        if model in models:
            raise ValueError(f"{label} repeats a model")
        models.add(model)
        if not entry.get("optional"):
            vendors.add(entry["vendor"].casefold())
    if len(vendors) < 2:
        raise ValueError("choose at least two required models from different vendors")
    return data


def parse_preferences(data):
    if not isinstance(data, dict) or data.keys() - set(MODES):
        raise ValueError("expected only swarm and zerg settings")
    for mode, settings in data.items():
        if not isinstance(settings, dict) or settings.keys() - {
            "provider", "model", "effort", "fast", "max_workers"
        }:
            raise ValueError(f"{mode} must contain only acceleration settings")
        if ("provider" in settings) != ("model" in settings):
            raise ValueError(f"{mode} requires provider and model together")
        for key in ("provider", "model", "effort"):
            value = settings.get(key)
            if key in settings and (not isinstance(value, str) or not value or
                                    any(c.isspace() or not c.isprintable() for c in value)):
                raise ValueError(f"{mode} requires a nonempty {key} ID without whitespace")
        if not isinstance(settings.get("fast", False), bool):
            raise ValueError(f"{mode} fast must be true or false")
        limit = settings.get("max_workers", 1)
        if type(limit) is not int or limit < 1:
            raise ValueError(f"{mode} max_workers must be a positive integer")
    return data


PARSERS = {"council": parse_roster, "accelerate": parse_preferences}


def parse(name, raw, previous=None):
    try:
        data = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=unique_fields)
    except (UnicodeError, json.JSONDecodeError, RecursionError):
        raise ValueError(f"invalid {name} JSON") from None
    parsed = PARSERS[name](data)
    if name == "council":
        return parsed
    # Acceleration changes are per option.  An explicit empty mode resets it.
    result = {mode: {} for mode in MODES}
    result.update(previous or {})
    for mode, changes in parsed.items():
        result[mode] = {**result[mode], **changes} if changes else {}
    return result


def read(name, *, replacing=False):
    path = DIRECTORY / f"{name}.json"
    try:
        for entry, expected in ((DIRECTORY, stat.S_ISDIR), (path, stat.S_ISREG)):
            info = entry.lstat()
            if not expected(info.st_mode) or (
                os.name == "nt" and info.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT
            ):
                raise ValueError("expected an unlinked settings directory and regular file")
    except FileNotFoundError:
        if name == "council":
            return "defaults", dict(AUTO_COUNCIL)
        return "defaults", {mode: {} for mode in MODES}
    try:
        return str(path), parse(name, path.read_bytes())
    except ValueError:
        if replacing:
            return str(path), None
        raise


def save(name, raw):
    """Only write a requested change.  Keep equivalent local files untouched."""
    source, current = read(name, replacing=True)
    data = parse(name, raw, current)
    path = DIRECTORY / f"{name}.json"
    if current == data and source == str(path):
        return source, current
    DIRECTORY.mkdir(parents=True, exist_ok=True)
    stream = tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=DIRECTORY, delete=False)
    try:
        with stream:
            json.dump(data, stream, indent=2)
            stream.write("\n")
        os.replace(stream.name, path)
    finally:
        Path(stream.name).unlink(missing_ok=True)
    return read(name)


def initialize_council():
    source, _ = read("council")
    if source != "defaults":
        raise ValueError("a local council roster already exists")
    DIRECTORY.mkdir(parents=True, exist_ok=True)
    with (DIRECTORY / "council.json").open("xb") as stream:
        stream.write((json.dumps(AUTO_COUNCIL, indent=2) + "\n").encode("utf-8"))
