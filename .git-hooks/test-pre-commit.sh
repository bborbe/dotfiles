#!/usr/bin/env bash
#
# Table-driven test for the Windows-safe filename block in .git-hooks/pre-commit.
#
# Every case gets its own throwaway git repo with core.hooksPath pointed at this
# repo's .git-hooks, so the real hook decides ALLOW/BLOCK and nothing touches a
# live vault. Wired into `make check`, so CI runs it on every pull request.
#
# The scratch dir is deliberately NOT under /tmp or /var/folders: the hook skips
# itself in those paths (test fixtures elsewhere legitimately commit marker-laden
# files), so a scratch repo there would skip the very block under test and every
# case would report ALLOW. The suite cannot pass vacuously for the same reason —
# 21 of the cases below assert BLOCK, so a self-skipping hook fails loudly.
#
# Cases are grouped by the rule they pin, and several exist because a review
# round found the rule broken:
#   - reserved-device names are matched on the STEM, so NUL.txt.md is caught
#     (Windows treats NUL.txt and NUL.tar.gz as NUL)
#   - reserved-device names are matched in EVERY component, so NUL/notes.md is
#     caught too — Windows rejects a directory named NUL as readily as a file
#   - a rename AWAY from an unsafe name must commit, because that is the
#     remediation this hook itself prescribes

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
hooks_dir="$repo_root/.git-hooks"

# ~/.cache does not exist on a stock macOS, and it did not exist on the GitHub
# runner either — mktemp -d needs the parent to be there.
scratch_root="${XDG_CACHE_HOME:-$HOME/.cache}"
mkdir -p "$scratch_root"
scratch="$(mktemp -d "$scratch_root/dotfiles-pre-commit-test.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

pass=0
fail=0
n=0

ok() {
	pass=$((pass + 1))
	printf '  ok   %s\n' "$1"
}

no() {
	fail=$((fail + 1))
	printf '  FAIL %s\n' "$1"
}

# A throwaway repo with the real hook wired in. Echoes nothing; the caller runs
# its body with $dir as cwd via `init_repo`.
init_repo() {
	dir="$scratch/r$((n + 1))"
	mkdir -p "$dir"
	cd "$dir" || exit 99
	git init -q -b master
	git config user.email "pre-commit-test@example.com"
	git config user.name "pre-commit test"
	git config core.hooksPath "$hooks_dir"
}

# check <path> <ALLOW|BLOCK> [vault]
check() {
	local path="$1" want="$2" vault="${3:-yes}"
	n=$((n + 1))
	local dir got
	got="$(
		init_repo
		if [ "$vault" = yes ]; then mkdir -p .obsidian; fi
		mkdir -p "$(dirname "$path")"
		printf 'x\n' >"$path"
		git add -A >/dev/null 2>&1
		if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
	)"
	if [ "$got" = "$want" ]; then
		ok "$(printf '%-36s %s' "[$path]" "$got")"
	else
		no "$(printf '%-36s got=%s want=%s' "[$path]" "$got" "$want")"
	fi
}

echo "forbidden characters"
check '25 Tasks/Plain Valid Name.md' ALLOW
check '25 Tasks/Colon: Here.md' BLOCK
check '25 Tasks/Question?.md' BLOCK
check '25 Tasks/Star*.md' BLOCK
check '25 Tasks/Quote".md' BLOCK
check '25 Tasks/Less<.md' BLOCK
check '25 Tasks/Greater>.md' BLOCK
check '25 Tasks/Pipe|.md' BLOCK
check '25 Tasks/emdash — ok.md' ALLOW

echo "conflict markers — prose is refused, a fenced example is not"
n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	printf 'prose\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> origin/main\n' >"25 Tasks/Real Conflict.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = BLOCK ]; then
	ok "a real conflict marker in prose is blocked"
else
	no "prose conflict marker got=$got want=BLOCK"
fi

n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	printf 'prose\n\n```\n<<<<<<< HEAD\nstatus: completed\n=======\nstatus: aborted\n>>>>>>> origin/main\n```\n' >"25 Tasks/Fenced Example.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "a marker example inside a fenced block commits"
else
	no "fenced marker example got=$got want=ALLOW — the hook blocks documented examples"
fi

n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "_conflicts/tasks"
	printf 'prose\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> origin/main\n' >"_conflicts/tasks/Real Conflict.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "a marker under _conflicts/ commits (git-ai-sync quarantine)"
else
	no "_conflicts/ marker got=$got want=ALLOW — the hook wedges git-ai-sync quarantine commits"
fi

n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "_conflicts/tasks" "25 Tasks"
	printf 'prose\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> origin/main\n' >"25 Tasks/Real Conflict.md"
	printf 'prose\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> origin/main\n' >"_conflicts/tasks/Quarantine.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = BLOCK ]; then
	ok "a marker outside _conflicts/ is still blocked when a quarantine file is also staged"
else
	no "mixed marker case got=$got want=BLOCK — the _conflicts/ exemption leaked to live paths"
fi

echo "conflict markers — a fence only hides what it really encloses"
# check_marker <label> <path> <ALLOW|BLOCK> <content as a printf format>
check_marker() {
	local label="$1" path="$2" want="$3" content="$4" got dir
	n=$((n + 1))
	got="$(
		init_repo
		mkdir -p .obsidian "$(dirname "$path")"
		# shellcheck disable=SC2059
		printf "$content" >"$path"
		git add -A >/dev/null 2>&1
		if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
	)"
	if [ "$got" = "$want" ]; then ok "$label"; else no "$label got=$got want=$want"; fi
}
conflict='<<<<<<< HEAD\na\n=======\nb\n>>>>>>> origin/main\n'
check_marker "an unclosed fence does not hide a conflict" '25 Tasks/A.md' BLOCK "text\n\`\`\`\ncode\n$conflict"
check_marker "a tilde line does not close a backtick fence" '25 Tasks/B.md' BLOCK "\`\`\`\ncode\n\`\`\`\n~~~\nx\n\`\`\`\n$conflict"
check_marker "a line with inline triple backticks opens no fence" '25 Tasks/C.md' BLOCK "\`\`\`inline\`\`\` text\n$conflict"
check_marker "a conflict after a longer fence is blocked" '25 Tasks/D.md' BLOCK "\`\`\`\`\n\`\`\`\nx\n\`\`\`\`\n$conflict"
check_marker "an example in a longer fence commits" '25 Tasks/E.md' ALLOW "\`\`\`\`md\n\`\`\`\n$conflict\`\`\`\n\`\`\`\`\n"
check_marker "an example in a tilde fence commits" '25 Tasks/F.md' ALLOW "~~~\n$conflict~~~\n"
check_marker "fences mean nothing outside markdown" 'script.py' BLOCK "\`\`\`\n$conflict\`\`\`\n"

echo "conflict markers — a file larger than the pipe buffer"
n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	{
		printf 'prose\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> origin/main\n'
		awk 'BEGIN { for (i = 0; i < 40000; i++) print "a line of ordinary changelog prose" }'
	} >"25 Tasks/Large Conflict.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = BLOCK ]; then
	ok "a marker near the top of a large file is blocked"
else
	no "large file marker got=$got want=BLOCK — the reader stopped early and pipefail hid the match"
fi

echo "trailing dot or space, including directory components"
check '25 Tasks/Trailing Dot.' BLOCK
check '25 Tasks/Trailing Space ' BLOCK
check 'Bad Dir. /File.md' BLOCK
check 'Trailing Space /File.md' BLOCK
check 'Fine Dir/File.md' ALLOW

echo "reserved device names — matched on the stem"
check '25 Tasks/CON.md' BLOCK
check '25 Tasks/com1.md' BLOCK
check '25 Tasks/LPT9.md' BLOCK
check '25 Tasks/aux.md' BLOCK
check '25 Tasks/con.txt' BLOCK
check '25 Tasks/NUL.txt.md' BLOCK
check '25 Tasks/NUL.tar.gz' BLOCK
check '25 Tasks/LPT1.tar.gz.bak' BLOCK
check '25 Tasks/PRN.txt.md' BLOCK
check '25 Tasks/Console.md' ALLOW
check '25 Tasks/NULx.md' ALLOW
check '25 Tasks/COM0.md' ALLOW
check '25 Tasks/LPT0.md' ALLOW
check '25 Tasks/COM10.md' ALLOW

echo "reserved device names — matched in every component, not just the leaf"
check 'NUL/notes.md' BLOCK
check 'a/NUL/b.md' BLOCK
check 'LPT1.tar.gz/x.md' BLOCK
check '25 Tasks/NUL/notes.md' BLOCK
check 'Console/notes.md' ALLOW

echo "non-vault repo — the block must not fire"
check '25 Tasks/Colon: Here.md' ALLOW no
check 'weird*name?.txt' ALLOW no
check '25 Tasks/NUL.txt.md' ALLOW no

echo "renames"
n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	printf 'x\n' >"25 Tasks/Bad: Name.md"
	git add -A >/dev/null 2>&1
	git commit -q -m seed --no-verify >/dev/null 2>&1
	git mv "25 Tasks/Bad: Name.md" "25 Tasks/Bad - Name.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m rename >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "rename away from an unsafe name commits (the prescribed remediation)"
else
	no "rename away from an unsafe name got=$got want=ALLOW — the hook blocks its own fix"
fi

n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	printf 'x\n' >"25 Tasks/Good Name.md"
	git add -A >/dev/null 2>&1
	git commit -q -m seed --no-verify >/dev/null 2>&1
	git mv "25 Tasks/Good Name.md" "25 Tasks/Bad: Name.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m rename >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = BLOCK ]; then
	ok "rename TO an unsafe name is blocked"
else
	no "rename TO an unsafe name got=$got want=BLOCK"
fi

echo "mixed commit"
n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	printf 'x\n' >"25 Tasks/Good Name.md"
	printf 'x\n' >"25 Tasks/Bad: Name.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = BLOCK ]; then
	ok "one unsafe path blocks the whole commit"
else
	no "mixed commit got=$got want=BLOCK"
fi

echo "message wording (cross-tool contract with git-ai-sync)"
n=$((n + 1))
err="$(
	init_repo
	mkdir -p .obsidian "25 Tasks"
	printf 'x\n' >"25 Tasks/Bad: Name.md"
	git add -A >/dev/null 2>&1
	git commit -m t 2>&1 >/dev/null || true
)"
bad=""
if printf '%s' "$err" | grep -qi 'refusing commit'; then bad="refusing commit"; fi
if printf '%s' "$err" | grep -qi 'conflict markers'; then bad="${bad:+$bad, }conflict markers"; fi
if [ -n "$bad" ]; then
	no "refusal text contains \"$bad\" — git-ai-sync's is_marker_refusal() would misread it as a conflict-marker refusal and kill the sync daemon"
elif ! printf '%s' "$err" | grep -q 'Blocked: staged path is not safe on Windows'; then
	no "refusal text missing its expected headline — did the message move?"
else
	ok "refusal text carries neither git-ai-sync trigger phrase"
fi

echo "nested path under a content root — a flat glob would never see the row"
check '25 Tasks/Plain Name.md' ALLOW
check '25 Tasks/Nested Dir/File.md' BLOCK
check '25 Tasks/Some Dir/Page.md' BLOCK
check '25 Tasks/archive/2026/12/29/Archived.md' ALLOW
check '24 Goals/archive/2026/12/29/Archived Goal.md' ALLOW
check '24 Goals/A B/Goal.md' BLOCK
check '23 Topics/x/y.md' BLOCK
check '65 Runbooks/a/b.md' BLOCK
check 'tasks/nested/File.md' BLOCK
check '25 Tasks/Add make worktree target to sm-octopus base repo + fix missing dev/staging worktrees.md' BLOCK
check '60 Periodic Notes/Daily/2026-10-03.md' ALLOW
check '50 Knowledge Base/Recurring Template Verdicts/x.md' ALLOW
check '30 Analysis/prod/ORB DE40 V25/x.md' ALLOW
check '55 AI Knowledge Sharing/Draft/X/Blog Post - Y.md' ALLOW
check 'tasks/.task-watcher-tests-archive/t.md' ALLOW
check '25 Tasks/Not Markdown/x.txt' ALLOW
check '25 Tasks/Nested Dir/File.md' ALLOW no

n=$((n + 1))
got="$(
	init_repo
	mkdir -p .obsidian "25 Tasks/A B"
	printf 'x\n' >"25 Tasks/A B/c.md"
	git add -A >/dev/null 2>&1
	git commit -q -m seed --no-verify >/dev/null 2>&1
	git mv "25 Tasks/A B/c.md" "25 Tasks/A Bc.md"
	git add -A >/dev/null 2>&1
	if git commit -q -m rename >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "rename away from a nested path commits (the prescribed remediation)"
else
	no "rename away from a nested path got=$got want=ALLOW — the hook blocks its own fix"
fi

echo "nested-path message wording (cross-tool contract with git-ai-sync)"
n=$((n + 1))
err="$(
	init_repo
	mkdir -p .obsidian "25 Tasks/Nested Dir"
	printf 'x\n' >"25 Tasks/Nested Dir/File.md"
	git add -A >/dev/null 2>&1
	git commit -m t 2>&1 >/dev/null || true
)"
bad=""
if printf '%s' "$err" | grep -qi 'refusing commit'; then bad="refusing commit"; fi
if printf '%s' "$err" | grep -qi 'conflict markers'; then bad="${bad:+$bad, }conflict markers"; fi
if [ -n "$bad" ]; then
	no "nested-path refusal contains \"$bad\" — git-ai-sync's is_marker_refusal() would misread it as a conflict-marker refusal and kill the sync daemon"
elif ! printf '%s' "$err" | grep -q 'Blocked: a task or goal file sits in a subdirectory'; then
	no "nested-path refusal missing its expected headline — did the message move?"
else
	ok "nested-path refusal carries neither git-ai-sync trigger phrase"
fi

echo "protected branches (opt-in via hook.protectBranches)"
n=$((n + 1))
got="$(
	init_repo
	git config hook.protectBranches "master main"
	printf 'x\n' >f.txt
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = BLOCK ]; then
	ok "a commit on a protected branch is refused"
else
	no "protected branch got=$got want=BLOCK — the opt-in guard did not fire"
fi

n=$((n + 1))
got="$(
	init_repo
	printf 'x\n' >f.txt
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "with the config unset nothing is protected (the default)"
else
	no "unset config got=$got want=ALLOW — the guard is not opt-in"
fi

n=$((n + 1))
got="$(
	init_repo
	git config hook.protectBranches "main"
	printf 'x\n' >f.txt
	git add -A >/dev/null 2>&1
	if git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "a branch absent from the list is unaffected"
else
	no "unlisted branch got=$got want=ALLOW"
fi

n=$((n + 1))
got="$(
	init_repo
	# A GLOBAL value must be ignored — honouring it would break the vault and
	# trading, which is why the guard reads --local. GIT_CONFIG_GLOBAL points at
	# a scratch file so the real global config is never touched.
	printf '[hook]\n\tprotectBranches = master\n' >"$scratch/globalconfig"
	printf 'x\n' >f.txt
	git add -A >/dev/null 2>&1
	if GIT_CONFIG_GLOBAL="$scratch/globalconfig" git commit -q -m t >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "a GLOBAL hook.protectBranches is ignored (per-repo is enforced, not asserted)"
else
	no "global config got=$got want=ALLOW — the guard is not per-repo"
fi

n=$((n + 1))
got="$(
	init_repo
	# A merge into a protected branch must pass: deploy worktrees receive work by
	# `git merge origin/master`, so a guard that refused merges would break them.
	printf 'x\n' >base.txt
	git add -A >/dev/null 2>&1
	git commit -q --no-verify -m base >/dev/null 2>&1
	git branch feat
	printf 'y\n' >onmaster.txt
	git add -A >/dev/null 2>&1
	git commit -q --no-verify -m onmaster >/dev/null 2>&1
	DOTFILES_ALLOW_UNPIN=1 git checkout -q feat
	printf 'z\n' >onfeat.txt
	git add -A >/dev/null 2>&1
	git commit -q --no-verify -m onfeat >/dev/null 2>&1
	DOTFILES_ALLOW_UNPIN=1 git checkout -q master
	git config hook.protectBranches "master"
	# --no-ff with diverged history: a real merge COMMIT, not a fast-forward.
	if git merge -q --no-ff --no-edit feat >/dev/null 2>&1; then echo ALLOW; else echo BLOCK; fi
)"
if [ "$got" = ALLOW ]; then
	ok "a merge commit into a protected branch passes (only direct commits are refused)"
else
	no "merge into protected branch got=$got want=ALLOW — deploy worktrees could not merge origin/master"
fi

echo "protected-branch message wording (cross-tool contract with git-ai-sync)"
n=$((n + 1))
err="$(
	init_repo
	git config hook.protectBranches "master"
	printf 'x\n' >f.txt
	git add -A >/dev/null 2>&1
	git commit -m t 2>&1 >/dev/null || true
)"
bad=""
if printf '%s' "$err" | grep -qi 'refusing commit'; then bad="refusing commit"; fi
if printf '%s' "$err" | grep -qi 'conflict markers'; then bad="${bad:+$bad, }conflict markers"; fi
if [ -n "$bad" ]; then
	no "protected-branch refusal contains \"$bad\" — git-ai-sync's is_marker_refusal() would misread it and kill the sync daemon"
elif ! printf '%s' "$err" | grep -q 'Blocked: master is a protected branch'; then
	no "protected-branch refusal missing its expected headline — did the message move?"
else
	ok "protected-branch refusal carries neither git-ai-sync trigger phrase"
fi

echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
