#!/usr/bin/env bash
# Tests for git-guard.sh. Run in Git Bash:
#   bash test-git-guard.sh                                  # tests the copy next to this file
#   bash test-git-guard.sh ~/.claude/hooks/git-guard.sh     # tests the installed copy
# Prints one line per rule it checked (PASS) and one per failure (FAIL), and exits 1 if any fail.

guard="${1:-$(cd "$(dirname "$0")" && pwd)/git-guard.sh}"
fails=0

# begin "<rule>": says how the rule before it went, then starts this one.
scenario="The basics"; checked=0; fails_before=0; not_checked=""
begin() { report; scenario="$1"; checked=0; fails_before=$fails; not_checked=""; }
report() {
  if [ -n "$not_checked" ]; then echo "NOT CHECKED: $scenario: $not_checked"
  elif [ "$fails" = "$fails_before" ]; then echo "PASS: $scenario ($checked checks)"; fi
}

# A repo that adopted the baseline (DEVOPS.md at the root), on main, for the main-branch rules.
repo="$(mktemp -d)"
git -C "$repo" init -q -b main
touch "$repo/DEVOPS.md"; git -C "$repo" add DEVOPS.md
git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
# The same on a feature branch, and a repo without DEVOPS.md, on main.
work="$(mktemp -d)"
git -C "$work" init -q -b main
touch "$work/DEVOPS.md"
git -C "$work" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$work" checkout -q -b feature/x
plain="$(mktemp -d)"
git -C "$plain" init -q -b main
cd "$(mktemp -d)" || exit 1   # run from a folder that is not a repo

# expect <block|ask|allow> <command, JSON-escaped as Claude Code sends it> [cwd] [words the answer must have]
expect() {
  out="$(printf '{"cwd":"%s","tool_name":"%s","tool_input":{"command":"%s"}}' "${3:-}" "${tool:-Bash}" "$2" | bash "$guard" 2>&1)"
  code=$?; checked=$((checked + 1))
  if [ "$code" = 2 ]; then got=block
  elif [ "$code" != 0 ]; then got="crash (exit $code)" # Claude Code stops the command, or lets it through on an older setup
  elif printf '%s' "$out" | grep -q '"permissionDecision":"ask"'; then got=ask
  else got=allow; fi
  if [ "$got" != "$1" ]; then echo "FAIL: $scenario: expected $1, got $got: $2"; fails=$((fails + 1))
  elif [[ "$out" != *"${4:-}"* ]]; then echo "FAIL: $scenario: the answer doesn't say '$4': $2"; fails=$((fails + 1)); fi
}

expect block 'git push --force'
expect block 'git push -f origin release/2026-12-12'
expect block 'git push origin +release/2026-12-12'
expect block 'git commit --no-verify -m wip'
expect block 'Set-Location C:\\repo\ngit push --force'
expect block 'git -C C:/repo push --force-with-lease'
expect block 'git -C \"C:\\My Repos\\app\" push --force'
expect block '& \"C:\\Program Files\\Git\\cmd\\git.exe\" push --force'
expect block 'git branch -D main'
expect block 'git push origin main' "$repo"
expect block 'git push origin HEAD:main' "$repo"
expect block 'git push' "$repo"
expect ask   'gh pr merge 3'
expect ask   '& \"C:\\Program Files\\GitHub CLI\\gh.exe\" pr merge 3'
expect ask   'git reset --hard HEAD~1'
expect ask   'git branch -D old-feature'
expect allow 'git push -u origin release/2026-12-12' "$repo"
expect allow 'git push origin main'
expect allow 'git status'
expect allow 'ls -la'

# --- The push guard reads commands the way git does (push-guard-reads-commands.feature)
begin "A push to main is blocked however it's written"
main_only="Main only changes through an approved pull request"
for command in 'git push origin \"main\"' "git push origin 'main'" 'git push origin \"HEAD:main\"' 'git push --all origin' \
  'git push origin main 2>&1 | tail -3' 'git push origin main>log.txt' 'git push -u origin refs/heads/main' 'git push origin feature/x main' \
  'git push origin feature/x:main' 'git push origin --delete main' 'git push origin :main' 'git push origin :' 'git push --branches origin' \
  "git push origin 'refs/heads/*'" 'git push -o ci.skip origin main' 'git --no-pager push origin main' 'git push \\\n  origin main' \
  'git status\ngit push origin main' 'GIT_TRACE=1 git push origin main' '(git push origin main)' 'if git push origin main; then echo ok; fi' \
  'echo \"$(git push origin main)\"' 'echo `git push origin main`' 'bash -c \"git push origin main\"' 'bash <<EOF\ngit push origin main\nEOF' \
  'echo \"git push origin main\" | bash' 'timeout 60 git push origin main' 'git checkout main && git push' 'git switch main; git push origin HEAD' 'echo $((1<<2))\ngit push origin main' \
  'git push origin feature/x \u0026\u0026 git push origin main' "echo it\\\\'s; git push origin main"; do
  expect block "$command" "$work" "$main_only"
done
expect block "cd $work && git push origin main" "" "$main_only"
expect block "git -C $work push origin main" "" "$main_only"
expect block 'git push origin \"$(git branch --show-current)\"' "$repo" "$main_only"
expect block 'git push origin HEAD' "$repo" "$main_only"

begin "Force pushes and skipped hooks are blocked however they're written"
for command in 'git push origin \"+feature/x\"' 'git push \"--force\" origin feature/x' "git push origin '+main'" 'git push -uf origin feature/x' \
  'git push --mirror' 'git push --force-with-lease=feature/x origin feature/x'; do
  expect block "$command" "$work" "force push is not allowed"
  expect block "$command" "$plain" "force push is not allowed"
done
for command in 'git commit -n -m \"wip\"' 'git commit -nm \"wip\"' 'git commit -anm wip' 'git commit -m wip -n' 'git commit \"--no-verify\" -m wip' \
  'git push --no-verify origin feature/x' 'git merge --no-verify x'; do
  expect block "$command" "$plain" "skips the safety hooks"
done
expect block 'git branch -D \"main\"' "$plain" "deleting main"
expect block 'git branch --delete --force main' "$plain" "deleting main"

begin "Merging through the GitHub API asks me first"
for command in 'gh api -X PUT repos/me/app/pulls/5/merge' 'gh api repos/me/app/pulls/5/merge --method PUT -f merge_method=merge' \
  'gh api -XPUT \"repos/me/app/pulls/5/merge\"' 'gh api --method=put /repos/me/app/pulls/$n/merge' 'gh api repos/me/app/merges -f base=main -f head=x' \
  "gh api graphql -f query='mutation { mergePullRequest(input: {pullRequestId: 1}) { clientMutationId } }'" \
  'gh api -X PATCH repos/me/app/git/refs/heads/main -f sha=abc' 'gh -R me/app pr merge 5' 'gh pr merge 5'; do
  expect ask "$command" "$plain"
done

begin "Harmless commands go through"
for command in 'git push -u origin feature/x && git checkout main' 'git fetch origin main && git push -u origin feature/x' \
  'git commit -m \"docs: never use --no-verify\"' 'git commit -m \"docs: git push --force and git push origin main are blocked\"' \
  "git commit -m \\\"\$(cat <<'EOF'\\ndocs: it's true (git push origin main :) is blocked\\n\\ngit push --force too\\nEOF\\n)\\\"" \
  "git commit -m @'\\ndocs: it's true\\ngit push origin main\\n'@" 'git commit -m -n' 'git commit -am \"no news\"' 'git commit -F notes.txt' 'git commit -mnew' \
  'git push origin feature/x # not main' 'git push origin main:feature/y' 'git push origin feature/main' 'git push origin fix-main' 'git push origin feature/x > main' \
  'git push -n origin feature/x' 'git push -o fast origin feature/x' 'git push origin feature/x; git log main' 'git merge -n origin/main' \
  'grep -rn \"git push origin main\" docs' 'gh api repos/me/app/pulls/5/merge' 'gh api repos/me/app/pulls/5' 'gh pr view 5 && echo merge' \
  'gh pr create --title \"gh pr merge asks\" --body x' 'git restore --staged .' 'cat <<EOF >notes.md\ngit push origin main\nEOF'; do
  expect allow "$command" "$work"
done
expect allow "cd $work && git push" "$repo"
expect allow "git -C $plain push origin main" "$work"

begin "A bad command after a good one is still blocked"
for command in 'git push origin feature/x && git push origin main' 'git push origin feature/x; git push origin main' 'git push origin feature/x || git push origin main' \
  'git push origin feature/x & git push origin main' 'gh pr merge 5 && git push origin main'; do
  expect block "$command" "$work" "$main_only"
done
expect ask 'git status && gh pr merge 5' "$work"
expect ask 'git checkout -- .' "$work"
expect ask 'git clean -fd' "$work"
expect ask 'git stash drop' "$work"

# --- From Hyma's notes on that story: PowerShell reads \ and ` its own way, and a "cd" can end.
begin "PowerShell"
tool=PowerShell
for command in 'git add .\\src\\; git push origin main' 'git add docs\\\ngit push origin main' 'cd C:\\nothing\\; git push origin main' \
  'Get-ChildItem \"C:\\tmp\\\"; git push origin \"main\"' 'git push `\n  origin main' 'iex \"git push origin main\"' '<# publish #> git push origin main' \
  '& \"C:\\Program Files\\Git\\cmd\\git.exe\" push origin main'; do
  expect block "$command" "$work" "$main_only"
done
expect block 'git add docs\\; git push --force' "$work"
expect allow 'git commit -m \"a `\"quoted`\" git push origin main word\"; git push -u origin feature/x' "$work"
tool=Bash
begin "A cd that ends"
for command in "(cd $plain && git log -1) && git push origin" "pushd $plain; git status; popd; git push" "cd $plain && git status; cd - ; git push" \
  "echo \$(cd $plain && git rev-parse HEAD); git push" "cd $plain | cat; git push" "cd $plain & git push"; do
  expect block "$command" "$repo" "$main_only"
done
expect block "(cd $work && git push origin main)" "$plain" "$main_only"
expect allow 'git worktree add ../wt -b feature/w && cd ../wt && git push -u origin HEAD' "$repo"

# --- From the code review: what a line does before the push decides which branch and repo it's in.
git -C "$repo" branch feature/x
mkdir "$repo/sub" "$work/sub"
begin "A checkout that can fail doesn't count until && says it worked"
for command in 'git checkout -b feature/x; git push -u origin HEAD' 'git checkout feature/x; git push' 'git checkout feature/x\ngit push' \
  'git checkout feature/x || git push' 'git status || git checkout feature/x && git push' 'true || (git checkout feature/x) && git push' 'true || (git status && git checkout feature/x) && git push' \
  'git checkout HEAD || git checkout feature/x && git push' 'git checkout DEVOPS.md || git checkout feature/x && git push' 'true || { git checkout feature/x; } && git push' \
  'git checkout main || git checkout feature/x && git push' 'git checkout main || git checkout feature/n || git checkout feature/x && git push' 'git checkout feature/x | cat; git push' 'echo $(git checkout feature/x) && git push' 'git checkout feature/x && git status; git push' '! git checkout feature/x && git push'; do
  expect block "$command" "$repo" "$main_only"
done
for command in 'git checkout feature/x && git push' 'git checkout -b feature/y && git add . && git commit -m \"x\" && git push -u origin HEAD' \
  'git checkout feature/x &&\n  git push' 'git fetch; git checkout feature/x && git push' 'git checkout feature/n || git checkout -b feature/n && git push' \
  '(git checkout feature/x && git pull) && git push' 'git checkout feature/x && cd sub && git push'; do
  expect allow "$command" "$repo"
done
begin "The branch belongs to its repo, not to the folder or the brackets"
for command in "git checkout feature/x && git -C $repo push" 'git checkout main && cd sub && git push' '(git checkout main && git pull) && git push' \
  'echo $(git checkout main); git push' "cd $repo && git checkout feature/x && cd $repo/sub && git checkout main && cd .. && git push" "git -C $work checkout main && git push"; do
  expect block "$command" "$work" "$main_only"
done
expect allow "git -C $repo checkout main && git push" "$work"
begin "Every way back to main counts"
back="$(mktemp -d)"; git clone -q "$repo" "$back/r" 2>/dev/null; git -C "$back/r" checkout -q -b feature/x; touch "$back/r/DEVOPS.md"
for command in 'git checkout - && git push' 'git switch - && git push' 'git checkout @{-1} && git push' 'git checkout main -- && git push' \
  'git checkout -t origin/main && git push' 'git checkout -Bmain && git push' 'git branch -M feature/r && git checkout - && git push'; do
  expect block "$command" "$back/r" "$main_only"
done
expect block 'git checkout -b feature/z && git checkout main && git checkout feature/z && git checkout - && git push' "$back/r" "$main_only"
expect allow 'git checkout main -- notes.md && git push' "$back/r"
expect allow 'git checkout main notes.md && git push' "$back/r"
begin "A new worktree is on the branch it was given"
for command in 'git worktree add ../wt main && cd ../wt && git push' 'git worktree add -B main ../wt && cd ../wt && git push origin HEAD' \
  'git worktree add ../wt main && git -C ../wt push' 'git worktree add ../main && cd ../main && git push'; do
  expect block "$command" "$work" "$main_only"
done
expect allow 'git worktree add ../wt feature/x && cd ../wt && git push' "$repo"
expect allow 'git worktree add -b feature/w ../wt origin/main && git -C ../wt push -u origin HEAD' "$repo"
begin "A variable that holds main is main"
for command in 'for b in main; do git push origin $b; done' 'B=main; git push origin $B' 'export B=main && git push origin \"HEAD:${B}\"' \
  'for b in feature/x main; do git push origin \"$b\"; done' 'B=refs/heads/main; git push origin $B' 'git push origin ${B:-main}'; do
  expect block "$command" "$work" "$main_only"
done
expect allow 'base=main; b=feature/x; git fetch origin $base; git push origin $b' "$work"
expect allow 'BASE=main; git push origin \"$(git branch --show-current)\"' "$work"
tool=PowerShell
expect block '$b = \"main\"; git push origin $b' "$work" "$main_only"
expect block 'foreach ($b in \"main\") { git push origin $b }' "$work" "$main_only"
begin "Every way to change folder counts"
expect block "Set-Location -Path $work; git push origin main" "$plain" "$main_only"
tool=Bash
for command in "cd -- $work && git push origin main" "cd -P $work && git push origin main" "{ cd $work && git push origin main; }" \
  "if cd $work; then git push origin main; fi" "if true; then cd $work; git push origin main; fi" "X=1 cd $work; git push origin main" "! cd $work || git push origin main"; do
  expect block "$command" "$plain" "$main_only"
done
begin "Merging through the GitHub API asks me first, more ways"
expect ask 'gh api --cache 1h -X PUT repos/me/app/pulls/5/merge' "$plain"
expect ask 'gh api -p corsair -X PUT repos/me/app/pulls/5/merge' "$plain"

# --- From Vera's review: other commands that leave the repo on main, and a cd that never ran.
begin "Every command that leaves the repo on main counts"
for command in 'git branch -M main && git push -u origin HEAD' 'git branch -m main && git push origin HEAD' 'git branch --move feature/x main && git push' \
  'git rebase feature/x main && git push' 'git rebase --onto feature/x HEAD~1 main; git push' 'git checkout -qB main HEAD && git push origin HEAD' \
  'git checkout -fB main HEAD && git push' 'git switch -qC main HEAD && git push origin HEAD' 'git switch --force-create=main HEAD && git push origin HEAD' \
  'git switch --create=main origin/main && git push' 'git symbolic-ref HEAD refs/heads/main && git push' 'git stash branch main && git push' 'git checkout -qt origin/main && git push' \
  'git branch -mf main && git push -u origin HEAD' 'git branch -fm main && git push origin HEAD' 'git branch -qM main && git push' 'git branch -Mq main && git push' \
  'git rebase --root main; git push'; do
  expect block "$command" "$work" "$main_only"
done
for command in 'git switch -qc feature/z && git push -u origin HEAD' 'git checkout -qb feature/z && git push -u origin HEAD' \
  'git branch feature/z && git checkout feature/z && git push -u origin HEAD' 'git branch -m feature/z && git push -u origin HEAD'; do
  expect allow "$command" "$repo"
done
for command in 'git rebase main && git push' 'git rebase -i origin/main && git push' 'git fetch origin main:main; git merge main; git push' 'git diff main; git log main..HEAD; git push' \
  'git reset main; git push' 'git branch -f main origin/main; git push'; do
  expect allow "$command" "$work"
done
begin "A cd that may not have run"
for command in "[ -d /nonexistent ] && cd $plain; git push origin main" "if false; then cd $plain; fi; git push origin main" "false && cd $plain; git push" \
  "f() { cd $plain; }; git push origin main" "case x in y) cd $plain ;; esac; git push origin main" "bash -c 'cd $plain'; git push origin main" \
  "true || cd $plain; git push" "false && cd $plain && (git status); git push" "[ -d x ] && cd $plain\ngit status\ngit push" "false && cd $plain; cd sub; git push"; do
  expect block "$command" "$repo" "$main_only"
done
for command in "cd $plain; git push origin main" "cd $plain\ngit push" "false && cd /; cd $plain; git push origin main" "if true; then echo x; fi; cd $plain; git push" "[ -d x ] && cd $plain && git push"; do
  expect allow "$command" "$repo"
done
for command in "if false; then echo \\\"}\\\"; cd $plain; fi; git push origin main" "echo x | cd $plain; git push origin main" "if false; then echo '{'; fi; false && cd $plain; git push"; do
  expect block "$command" "$repo" "$main_only"
done
tool=PowerShell; expect block "if (Test-Path x) { Set-Location $plain }; git push origin main" "$repo" "$main_only"; tool=Bash
# --- From Vera's third review: brackets inside brackets, and a cd in the background.
begin "A cd in brackets or in the background doesn't move the shell"
for command in "(echo \$((1+1)); cd $plain); git push origin main" "(x=\$( (true) ); cd $plain); git push origin main" "f()\n{ cd $plain; } && git push origin main" \
  "function f\n{ cd $plain; } && git push origin main" "cd $work && sleep 1 & git push" "cd $work && npm start > log 2>&1 &\ngit push" "cd $plain && ls & git push origin main" \
  "echo x |& cd $plain; git push origin main" "cd $work && sleep 1 | cat & git push" "true && { cd $work; } & git push" "(x=\$(case a in a) echo;; esac); cd $plain); git push origin main"; do
  expect block "$command" "$repo" "$main_only"
done
for command in "(cd $work && echo \$((1+1)) && git push)" "cd $work; sleep 1 & git push" "cd $work && (sleep 1 &) && git push" "cd $work\nnpm start &\ngit push" "sleep 1 & cd $work && git push" \
  "x=\$(( (1+2) * 3 )); cd $work && git push"; do
  expect allow "$command" "$repo"
done
# --- From the third code review: every branch of an if, the second time round a loop, and commands git runs itself.
begin "Whichever part of the line ran"
for command in "if ls; then cd $repo; else cd $plain; fi; git push" "case a in a) cd $repo;; b) cd $plain;; esac; git push" "if ls; then cd $repo; elif ls; then cd $plain; fi; git push" \
  "echo y | { cd $repo && git push; }" "ls | while cd $repo; do git push; done" "function f { cd $repo; }; f; git push" "eval cd $repo && git push" \
  "git --git-dir=$repo/.git push" "git --git-dir $repo/.git push" "GIT_DIR=$repo/.git git push" 'b=main; git checkout $b && git push' "for i in 1 2; do git push; cd $repo; done" \
  'for i in 1 2; do git push; git checkout main; done' 'git submodule foreach --recursive \"git push origin main\"' 'git rebase -x \"git push origin main\" HEAD~1' "git rebase --exec='git push origin main' HEAD~1"; do
  expect block "$command" "$work" "$main_only"
done
for command in "cd $work; true || cd $plain; cd -; git push" "pushd $work; pushd $plain; popd; popd; git push" "if false; then time { ls; }; cd $work; fi; git push" "echo y | { cd $work; }; git push"; do
  expect block "$command" "$repo" "$main_only"
done
for command in "for d in a; do pushd $work; done; popd; git push" "pushd $work; (popd; ls); popd; git push" "pushd $work; pushd; git push" "git -C $repo --git-dir=.git push"; do
  expect block "$command" "$repo" "$main_only"
done
expect block "git -C $repo --git-dir=.git push origin HEAD" "$plain" "$main_only"
expect allow "git submodule foreach git checkout main && git push origin HEAD" "$work"
expect allow "pushd $work; pushd $plain; pushd; git push" "$repo"
for command in "for d in a b; do cd $work; git push; cd ..; done" "pushd $work; pushd $plain; popd; git push" "echo y | { cd $work && git push; }"; do
  expect allow "$command" "$repo"
done
tool=PowerShell
for command in 'if ($x) { git push origin \"main\"}' 'if ($x) {git checkout \"main\"}; git push' 'if($x){git push origin main}else{ls}' 'if($x){ls}else{git push origin main}' \
  'if($x){git checkout main}else{ls};git push' 'foreach ($i in 1..2) { git push; git checkout main }' \
  'for ($i=0; $i -lt 2; $i++) { git push origin HEAD; git checkout main }' '1..2|ForEach-Object{git push origin main}' "iex -Command 'cd $repo; git push origin HEAD'"; do
  expect block "$command" "$work" "$main_only"
done
expect block "git commit -m @'\nfix {\n'@ --no-verify" "$work"
expect block "git commit -m @'\nfix }\n'@ --no-verify" "$work"
expect block 'git commit -m a`} --no-verify' "$work"
expect allow "if(\$x){ls}else{cd $work};cd $work;git push" "$repo"
tool=Bash
# --- From the second code review: which folder and branch a block, a ||, eval and "cd -" leave it in.
begin "A folder change counts only where the shell keeps it"
for command in "eval \\\"cd $repo && git status\\\" && git push" "false || eval 'cd $repo'; git push"; do
  expect block "$command" "$work" "$main_only"
done
for command in "true || cd $work && git push" "true || cd $plain && git push origin main" "true ||\ngit checkout feature/x && git push" \
  "true || bash -c 'git checkout feature/x' && git push" "[ -d /nonexistent ] && cd $work; cd /; cd -; git push" "echo a |\ncd $work; git push" \
  "if false; then cd $work; else git push; fi" "true || { cd $work; } && git push" "if false; then cd $work; fi && git push" "f() { cd $work; } && git push" \
  "{ cd $work; } | cat; git push" "eval 'cd $work && git status' | cat; git push" "while false; do cd $work; done; git push" "if false; then\n  if true; then cd $work; fi\nfi\ngit push"; do
  expect block "$command" "$repo" "$main_only"
done
for command in "if [ -d $work ]; then cd $work; git add .; git push -u origin HEAD; fi" "{ cd $work; git push; }" "for i in 1; do cd $work; git push; done" \
  "f() { cd $work; git push; }; f" "case x in x) cd $work; git push ;; esac" "true && { cd $work; } && git push" "eval 'cd $work && git status'; git push"; do
  expect allow "$command" "$repo"
done
tool=PowerShell
expect allow "if (\$true) { Write-Host x }; cd $work; git push -u origin HEAD" "$repo"
expect allow "for (\$i = 0; \$i -lt 1; \$i++) { Write-Host x }\nSet-Location $work\ngit push" "$repo"
expect allow "if (Test-Path x) { Set-Location $work; git push }" "$repo"
expect block "if (Test-Path x) { Set-Location $work }\ngit push" "$repo" "$main_only"
expect block 'if ($true) {git push origin main}' "$work" "$main_only"
expect block "\$x = \$(cd $repo); git push" "$work" "$main_only"
tool=Bash
begin "Words that only look like main, and flags that only look like a rename"
for command in 'git submodule add -b main ../lib lib && git commit -m x && git push' 'git stash push -m main && git push' 'git subtree pull --prefix lib up main && git push' \
  'git init -b main ../new && git push' 'git rebase --empty drop main && git push' 'git rebase --whitespace fix main && git push'; do
  expect allow "$command" "$work"
done
expect block 'git branch -uorigin/main feature/x && git push' "$repo" "$main_only"
expect block 'git checkout --conflict merge main && git push' "$work" "$main_only"
expect ask 'gh api -iH Accept:x -X PUT repos/me/app/pulls/5/merge' "$plain"
expect ask 'gh api -if a=b repos/me/app/pulls/5/merge' "$plain"
expect allow 'gh api -iH Accept:x repos/me/app/pulls/5/merge' "$plain"
begin "The usual commit and push goes through from a session on main"
expect allow "git fetch && cd $work && git commit -m \\\"\$(cat <<'EOF'\\nmsg\\nEOF\\n)\\\" && git push -u origin HEAD" "$repo"
expect allow "git worktree add ../wt -b feature/w && cd ../wt && git commit -m \\\"\$(cat <<'EOF'\\nmsg\\nEOF\\n)\\\" && git push -u origin HEAD" "$repo"
expect allow "git checkout feature/x && git commit -m \\\"\$(cat <<'EOF'\\nmsg\\nEOF\\n)\\\" && git push -u origin HEAD" "$repo"
expect allow "cd $work && git add . && git commit -m \\\"\$(cat <<'EOF'\\nmsg\\nEOF\\n)\\\" && git push -u origin HEAD" "$repo"
expect allow "cd $work && (git status); git push" "$repo"
expect allow "cd $work && git log -1; git push -u origin HEAD" "$repo"
expect block "cd $plain && (git status); cd $repo; git push" "$work" "$main_only"
begin "A long line doesn't stall"
deep="$work/1/2/3/4/5/6/7/8/9/10/11/12/13/14/15/16"; mkdir -p "$deep"
up=""; for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do up+="true \u0026\u0026 cd ..; "; done
made=""; for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do made+="mkdir -p p$n \u0026\u0026 cd $deep/../p$n \u0026\u0026 git init -q; cd ..\\n"; mkdir -p "$deep/../p$n"; done
SECONDS=0
expect block "${up}git push origin main" "$deep"
expect block "${made}git -C $repo push origin main" "$deep"
again=""; for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do again+="true || git checkout feature/x; "; done
expect block "${again}git push origin main" "$repo"
[ "$SECONDS" -le 15 ] || { echo "FAIL: $scenario: three long lines took $SECONDS seconds"; fails=$((fails + 1)); }
begin "Merging through the GitHub API asks me first, still more ways"
expect ask 'gh api -iX PUT repos/me/app/pulls/5/merge' "$plain"
expect ask 'gh api -iXPUT repos/me/app/pulls/5/merge' "$plain"
expect ask 'gh api -X PUT repos/me/app/pulls/5/merge/' "$plain"

# --- The push guard knows Agent Hub repos (push-guard-shim.feature)
hub="$(mktemp -d)/hub"; git init -q -b main "$hub"; touch "$hub/AGENT-HUB.md"
git -C "$hub" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
begin "Push to main is blocked in a repo with only AGENT-HUB.md"
expect block 'git push origin main' "$hub" "$main_only"
expect block 'git push' "$hub" "$main_only"
expect block 'cd hub && git push origin HEAD:main' "$(dirname "$hub")" "$main_only"
expect block 'git -C hub push origin main' "$(dirname "$hub")" "$main_only"
mkdir -p "$hub/src"; expect block 'git push origin main' "$hub/src" "$main_only"
expect allow 'git push -u origin feature/x' "$hub"
begin "Older repos stay protected"
[ ! -e "$repo/AGENT-HUB.md" ] || { echo "FAIL: $scenario: the test repo has AGENT-HUB.md too"; fails=$((fails + 1)); }
expect block 'git push origin main' "$repo" "$main_only"
begin "Other folders are left alone"
expect allow 'git push origin main' "$plain"
begin "Start session works in a repo with only AGENT-HUB.md"
start="$(dirname "$guard")/../commands/start-session.md"
if [ -f "$start" ]; then # the installed copy of the hook has no commands beside it
  says() { checked=$((checked + 1)); grep -qF -- "$1" "$start" || { echo "FAIL: $scenario: start-session.md doesn't say: $1"; fails=$((fails + 1)); }; }
  says 'If the repo has neither `AGENT-HUB.md` nor `DEVOPS.md`, say so, suggest `/adopt-agent-hub`, and stop.'
  says 'Find release branches, local and remote'
  if grep -q '/adopt-devops' "$start"; then echo "FAIL: $scenario: start-session.md still suggests /adopt-devops"; fails=$((fails + 1)); fi
else not_checked="there's no start-session.md beside this guard"
fi

# --- The push guard and the release gate miss less (guard-and-gate-gaps.feature)
begin "Less usual ways to push to main are blocked"
for command in 'git push origin {main,feature/x}' 'git push origin {feature/x,ma{i,o}n}' 'git push origin HEAD:{x,main}' 'git push origin m{a..a}in' \
  'git {push,origin,main}' 'git -c alias.p=push p origin main' "git -c alias.p='push origin main' p" 'git -c alias.p=\"push origin\" -c user.name=x p main' \
  "git config alias.p push \u0026\u0026 git p origin main" "git config --global alias.P 'push origin main'; git p" "git -c alias.p='!git push origin main' p" \
  "git -c alias.p='!f() { git push origin main; }; f' p" 'git send-pack origin main' 'git send-pack --all origin' 'git send-pack ../there HEAD:refs/heads/main' 'git send-pack origin' \
  'git subtree push --prefix=lib origin main' 'git -c alias.a=b -c alias.b=push a origin main'; do
  expect block "$command" "$work"
done
git -C "$work" config alias.pom 'push origin main'; git -C "$work" config alias.st status; git -C "$work" config alias.loop loop
expect block 'git pom' "$work" "$main_only"
expect block 'git -c alias.p=\"push --force\" p' "$plain"
expect block 'git send-pack --force origin feature/x' "$plain"
for command in 'git push -u origin {feature/x,feature/y}' 'git push origin feature/{main,x}' 'git -c alias.p=push p -u origin feature/x' 'git st' 'git loop' 'git send-pack origin feature/x' \
  'git subtree push --prefix=lib origin feature/x' 'git commit -m \"docs: {main,feature} and alias.p\"' 'git show HEAD@{1}' 'git push origin ${branch}' 'git log --format={a,b}'; do
  expect allow "$command" "$work"
done
expect allow 'git send-pack origin main' "$plain"
tool=PowerShell; expect allow 'git push origin feature/{x,main}' "$work"; tool=Bash

# Word orders, shell aliases with their own words, and one bad setting that must not end the check.
for command in 'git subtree -P lib push origin main' 'git subtree --prefix=lib push origin main' 'git subtree push origin main --prefix=lib' 'git subtree -q push -P lib origin main' \
  'git send-pack --receive-pack git-receive-pack ../t' '{git,push,origin,main}' 'git push origin {x,\"a b\",main}' \
  "git -c alias.p='!git push origin HEAD:\${1:-main}' p" "git -c alias.p='!f() { git push origin \\\"\${1:-main}\\\"; }; f' p" "git -c alias.p='!f() { git push origin \$1; }; f' p main" \
  "git -c alias.p='!f() { git push origin \\\"\$@\\\"; }; f' p main" "git -c alias.p='!git fetch \u0026\u0026 git push' p origin main" \
  "git -c alias.p='!git push -- origin main' p" "git -c alias.p='!git push --' p origin main" \
  'git -c alias.=x status; git push origin main' 'git -c alias.=x push origin main' 'git config alias. x; git push origin main' 'git -c alias.@=x status; git push origin main'; do
  expect block "$command" "$work"
done
git -C "$repo" config alias.pf '!f() { git push -u origin "${1:-$(git branch --show-current)}"; }; f'
git -C "$repo" config alias.bclean '!f() { git branch --merged $1 | grep -v $1 | xargs git branch -d; }; f'
git -C "$repo" config alias.up 'push -u origin HEAD'
expect allow 'git pf feature/y' "$repo"
expect block 'git pf' "$repo" "$main_only"
expect allow 'git bclean main' "$repo"
expect allow 'git worktree add ../x -b feature/x \u0026\u0026 git -C ../x up' "$repo"
expect block 'git up' "$repo" "$main_only"
expect allow 'git commit -m \"{fix,-n}\"' "$work"
expect allow "git commit -m '{a,b} {c,d}' -m {x,y}" "$work"
words=""; for n in $(seq 600); do words+=" f$n"; done
expect allow "git add$words {a,b}" "$work"
# An alias that calls itself over and over, and a very long list: it answers in time, and never lets the push through.
again=""; for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do again+="false && git z; "; done
git -C "$work" config alias.z "!${again}true"
SECONDS=0
expect block 'git z; git push origin main' "$work"
expect block "git push origin {$(seq -s, 20000),main}" "$work"
# The mark the guard uses itself, in a command. And aliases that hold thousands of commands.
expect allow 'git log \u0002' "$work"
expect allow 'git commit -m \"a\u0002b\"' "$work"
expect block 'git push origin \u0002{main,x}' "$work"
long=""; for _ in $(seq 3000); do long+="git status;"; done
printf '[alias]\n\thuge = "!%s"\n' "$long" >>"$work/.git/config" # too long for a Windows command line
[ "$(git -C "$work" config --get alias.huge | wc -c)" -gt 30000 ] || { echo "FAIL: $scenario: the huge alias wasn't saved"; fails=$((fails + 1)); }
git -C "$work" config alias.m1 "!${long:0:550}"; git -C "$work" config alias.m2 "!$(printf 'git m1;%.0s' $(seq 50))"
expect block 'git huge; git push origin main' "$work"
expect block 'git m2; git push origin main' "$work"
git -C "$work" config alias.t '!npm test'
expect allow 'git t' "$work"
[[ "$out" != *subscript* ]] || { echo "FAIL: $scenario: an alias with no git in it gives an error"; fails=$((fails + 1)); }
[ "$SECONDS" -le 10 ] || { echo "FAIL: $scenario: the long lines took $SECONDS seconds"; fails=$((fails + 1)); }

begin "A long line asks git each thing once"
# Starting a program is slow on Windows, so this counts them. A stand-in git notes each call, then runs the real one.
real_git="$(command -v git)"; counting="$(mktemp -d)"
printf '#!/usr/bin/env bash\necho x >>"%s/calls"\nexec "%s" "$@"\n' "$counting" "$real_git" >"$counting/git"; chmod +x "$counting/git"
git -C "$repo" branch feature/x 2>/dev/null
again=""; for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do again+="true || git checkout feature/x; "; done
for command in "${again}git push origin main" 'git z; git push origin main' 'git m2; git push origin main'; do
  : >"$counting/calls"; at="$work"; [[ "$command" != *checkout* ]] || at="$repo"
  PATH="$counting:$PATH" expect block "$command" "$at"
  calls="$(wc -l <"$counting/calls")"
  [ "$calls" -gt 0 ] && [ "$calls" -le 15 ] || { echo "FAIL: $scenario: it started git $calls times: ${command:0:40}"; fails=$((fails + 1)); }
done

begin "Turning the safety hooks off is stopped"
for command in 'git -c core.hooksPath=/dev/null push origin feature/x' 'git -c core.hookspath= commit -m x' 'git --config-env=core.hooksPath=NONE commit -m x' \
  'git --config-env core.hooksPath=NONE commit -m x' 'git clone -c core.hooksPath=/dev/null url there' 'git clone --config=core.hooksPath=/dev/null url'; do
  expect block "$command" "$work" "skips the safety hooks"
done
for command in 'git config core.hooksPath /dev/null' 'git config --global core.hooksPath /tmp/none' 'git config set core.hooksPath none' 'git config --unset core.hooksPath' 'git config unset core.hooksPath'; do
  expect ask "$command" "$work" "safety hooks"
done
for command in 'git config core.hooksPath .githooks' 'git config core.hooksPath' 'git config --get core.hooksPath' 'git config get core.hooksPath' 'git -c core.hooksPath=.githooks commit -m x' 'git config core.hooksPath \"$(git rev-parse --show-toplevel)/.githooks\"' 'git clone -c core.autocrlf=true url' 'git -c user.name=x commit -m y'; do
  expect allow "$command" "$work"
done

report
[ "$fails" = 0 ] && echo "All git-guard tests passed." || exit 1
