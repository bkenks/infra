#!/usr/bin/env bash
# pre-push: generate from CUE and, if any output differs from HEAD, commit it
# and push that commit instead. Other uncommitted work is left alone. Git has
# already picked the commits for the running push, so the new commit is pushed
# separately (hooks off) and the original push is aborted. Expect git to print
# "failed to push some refs" afterwards.
#
# Args: $1 = remote name. Stdin: git's pre-push ref lines.
set -euo pipefail

remote="$1"

# Ref lines: <local ref> <local sha> <remote ref> <remote sha>
branch_ref=$(git symbolic-ref -q HEAD || true)
remote_ref=""
while read -r local_ref _ rref _; do
	if [[ -n "$branch_ref" && "$local_ref" == "$branch_ref" ]]; then
		remote_ref="$rref"
	fi
done

# gen prints the paths it writes to, one per line.
gen_out=$(mise run cue:gen)
paths=()
while IFS= read -r path; do
	[[ -n "$path" ]] && paths+=("$path")
done <<<"$gen_out"

# Without paths, `git add -A` would stage the whole repo.
if [[ ${#paths[@]} -eq 0 ]]; then
	echo "gen: cue:gen printed no output paths." >&2
	exit 1
fi

git add -A -- "${paths[@]}"
if git diff --cached --quiet -- "${paths[@]}"; then
	exit 0
fi

if [[ -z "$remote_ref" ]]; then
	echo "gen: generated files changed but the current branch isn't being pushed; left them staged." >&2
	exit 0
fi

# Commit only the generated paths; anything else staged stays staged.
LEFTHOOK=0 git commit -q -m "gen: regenerate from CUE" -- "${paths[@]}"
LEFTHOOK=0 git push "$remote" "HEAD:$remote_ref"

echo "gen: committed generated files and pushed them with your commits ($(git rev-parse --short HEAD))." >&2
echo "gen: aborting the original push, which didn't include that commit. Nothing left to push." >&2
exit 1
