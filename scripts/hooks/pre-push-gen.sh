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

marker=$(mktemp)
trap 'rm -f "$marker"' EXIT
missing_before=$(git ls-files --deleted)

mise run cue:gen

# Paths can hold glob characters; match them as they are.
export GIT_LITERAL_PATHSPECS=1

# gen rewrites every output, so an uncommitted file is its output when it was
# written after the marker. This also catches output from an earlier run that
# was never committed.
paths=()
while IFS= read -r -d '' path; do
	if [[ -e "$path" || -L "$path" ]]; then
		[[ -n "$(find "$path" -prune -newer "$marker")" ]] || continue
		git add -- "$path"
	else
		# gen wipes src/compose/out, so a file missing there is always its
		# doing. Elsewhere, skip files that were already missing.
		if [[ "$path" != src/compose/out/* ]] && grep -qxF -- "$path" <<<"$missing_before"; then
			continue
		fi
		git rm -q --cached --ignore-unmatch -- "$path"
	fi
	paths+=("$path")
done < <(
	git diff --name-only --no-renames -z HEAD
	git ls-files --others --exclude-standard -z
)

if [[ ${#paths[@]} -eq 0 ]]; then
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
