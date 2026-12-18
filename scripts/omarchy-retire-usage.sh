#!/bin/sh
# Temporary bridge for a deploy.sh that loaded the old path before git pull.
set -eu
script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
exec sh "$script_dir/agents/omarchy-retire-usage.sh" "$@"
