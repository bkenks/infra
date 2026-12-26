#!/usr/bin/env bash

repo_root="$(git rev-parse --show-toplevel)"
src_dir="$repo_root/src/ubuntu/"
dest_dir="/Volumes/Ventoy/ventoy/"

mkdir -p "$dest_dir"

rsync -avhP \
  --delete \
  "$src_dir" \
  "$dest_dir"
