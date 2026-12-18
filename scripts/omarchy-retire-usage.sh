#!/bin/sh
# Keep this bridge until all machines have run a deploy.sh from 68007ca or later.
set -eu
script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
exec sh "$script_dir/agents/omarchy-retire-usage.sh" "$@"
