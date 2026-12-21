#!/usr/bin/env bash
#MISE description="Atomically write a command's stdout to a file (only replaced on success)"
#USAGE arg "<file>" help="Destination file"
#USAGE arg "<command>" var=#true double_dash="required" help="Command whose stdout becomes the file contents"
#USAGE flag "-m --mode <mode>" default="644" help="File mode for the result"
set -euo pipefail

cmd=()
eval "cmd=(${usage_command?})"
dest="${usage_file?}"
tmp="$(mktemp "$(dirname "$dest")/.$(basename "$dest").XXXXXX")"
trap 'rm -f "$tmp"' EXIT

"${cmd[@]}" > "$tmp"
chmod "${usage_mode?}" "$tmp"
mv -f "$tmp" "$dest"
