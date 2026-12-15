#!/usr/bin/env bash
# pre-push: render CUE and, if the output changed, commit it and push that
# commit instead. Git has already picked the commits for the running push,
# so the new commit is pushed separately (hooks off) and the original push
# is aborted. Expect git to print "failed to push some refs" afterwards.
#
# Args: $1 = remote name. Stdin: git's pre-push ref lines.
set -euo pipefail

remote="$1"
paths=(store ops/services/out)

# Ref lines: <local ref> <local sha> <remote ref> <remote sha>
branch_ref=$(git symbolic-ref -q HEAD || true)
remote_ref=""
while read -r local_ref _ rref _; do
	if [[ -n "$branch_ref" && "$local_ref" == "$branch_ref" ]]; then
		remote_ref="$rref"
	fi
done

mise run cue:render

git add -A -- "${paths[@]}"
if git diff --cached --quiet -- "${paths[@]}"; then
	exit 0
fi

if [[ -z "$remote_ref" ]]; then
	echo "render: rendered files changed but the current branch isn't being pushed; left them staged." >&2
	exit 0
fi

# Commit only the rendered paths; anything else staged stays staged.
LEFTHOOK=0 git commit -q -m "render: regenerate from CUE" -- "${paths[@]}"
LEFTHOOK=0 git push "$remote" "HEAD:$remote_ref"

echo "render: committed rendered files and pushed them with your commits ($(git rev-parse --short HEAD))." >&2
echo "render: aborting the original push, which didn't include that commit. Nothing left to push." >&2
exit 1
