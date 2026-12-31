#!/usr/bin/env bash
# Sends a new Agent Hub version to each repo that uses it, as one update pull request per repo.
# - It goes into the repo's open release branch. No open one: it cuts release/<today> from main first.
# - An update pull request that's still open gets the new version as one more commit. No second one opens.
# - A conflict in AGENT-HUB.md is settled here, with Agent Hub's newest copy. No Claude run.
# - What someone changed in AGENT-HUB.md by hand is kept, and flagged for the owner.
# - The Process section in the repo's CLAUDE.md becomes the new version's, unless someone edited it by hand.
# - Release gate and CI files that differ from Agent Hub's are named in the pull request, never changed.
# It changes only the version line in AGENT-HUB.md (devops/shim/set-version.sh) and that section, and never merges a
# pull request. It never checks out or runs anything from those repos.
# Run by .github/workflows/agent-hub-update.yml. Tests: tests/agent-hub-update.sh.
# Env:
#   GH_TOKEN    the AGENT_HUB_UPDATE_TOKEN secret. Empty: nothing changes, and the summary says so.
#   TAG         the new version, like v2026.12.15b. Empty or not a version: the newest version tag here.
#   REPOS_FILE  the list of repos (default .github/agent-hub-repos.json)
#   AGENT_HUB   this repo's name, for links (default jmysterio/agent-hub)
#   GIT_SERVER  where the repos live (default https://github.com; the tests use a folder)
#   TODAY       the day for a new release branch, like 2026-12-30 (default: today, Eastern time)
#   RETRY_SECONDS  the wait before asking GitHub again (default 10)
#   GITHUB_STEP_SUMMARY  where the run summary goes (set by GitHub)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
set_version="$root/devops/shim/set-version.sh"
# shellcheck source=../../devops/shim/process-section.sh
source "$root/devops/shim/process-section.sh"
repos_file="${REPOS_FILE:-$root/.github/agent-hub-repos.json}"
hub="${AGENT_HUB:-${GITHUB_REPOSITORY:-jmysterio/agent-hub}}"
version_pattern='^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$'

say() {
  echo "$*"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$*" >>"$GITHUB_STEP_SUMMARY"; fi
}

if [ -z "${GH_TOKEN:-}" ]; then
  say "No AGENT_HUB_UPDATE_TOKEN secret is set, so no update pull requests were opened. Nothing changed."
  say "To turn this on, add the secret (devops/README.md, \"Agent Hub versions\")."
  exit 0
fi

tag="${TAG:-}"
if ! [[ "$tag" =~ $version_pattern ]]; then
  tag="$(git -C "$root" tag --list 'v*' | grep -E "$version_pattern" | LC_ALL=C sort | tail -n 1 || true)"
fi
if [ -z "$tag" ]; then
  say "Agent Hub has no version tag yet, so there's nothing to send out."
  exit 1
fi

mapfile -t repos < <(jq -r '.repos[]' "$repos_file")
if [ "${#repos[@]}" -eq 0 ]; then
  say "No repos listed in .github/agent-hub-repos.json yet, so there's nothing to update for $tag."
  exit 0
fi

say "## Agent Hub $tag: update pull requests"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
problems=0
file=AGENT-HUB.md
claude=CLAUDE.md
shim="devops/shim/$file"
git_server="${GIT_SERVER:-${GITHUB_SERVER_URL:-https://github.com}}"
retry="${RETRY_SECONDS:-10}"
today="${TODAY:-$(TZ=America/New_York date +%Y-%m-%d)}"

# git gets the token through its environment, so it's never in a command line, a URL or a file.
export GIT_TERMINAL_PROMPT=0
export GIT_AUTHOR_NAME="github-actions[bot]" GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
login="$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')"
if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::add-mask::$login"; fi
# Every git call has it: the clone leaves file contents out, and git fetches the few it reads later.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.$git_server/.extraheader"
export GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $login"
in_clone() { git -C "$clone" "$@"; }

# version_in <file>: the version its version line names.
version_in() {
  sed -n '/^Agent Hub version: /p' "$1" | grep -oE 'v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?' | head -n 1
}
# at_least <version> <version>: the first is the same or newer.
at_least() { [ "$(printf '%s\n' "$1" "$2" | LC_ALL=C sort | tail -n 1)" = "$1" ]; }

# read_copy <branch or commit> <to> [path]: that repo's AGENT-HUB.md there, or that file. Only a plain file counts.
read_copy() {
  local path="${3:-$file}"
  [[ "$(in_clone ls-tree "$1" -- "$path")" == 100* ]] && in_clone cat-file blob "$1:$path" >"$2"
}

# plain <file>: the file with the version taken out, to compare two copies on everything else.
plain() {
  tr -d '\r' <"$1" >"$work/plain" && bash "$set_version" "$work/plain" v2000.01.01 >/dev/null 2>&1 && cat "$work/plain"
}
# Every copy Agent Hub has ever handed out, so an old one isn't taken for a hand edit.
mkdir "$work/shims"
cp "$root/$shim" "$work/shims/now"
while read -r commit; do
  git -C "$root" show "$commit:$shim" >"$work/shims/$commit" 2>/dev/null || rm -f -- "$work/shims/$commit"
done < <(git -C "$root" log --format=%H -- "$shim" 2>/dev/null)
# edited_by_hand <file>: something besides the version line differs from every one of those copies.
edited_by_hand() {
  local text one
  text="$(plain "$1")" || return 0
  for one in "$work"/shims/*; do
    if [ "$text" = "$(plain "$one")" ]; then return 1; fi
  done
  return 0
}

# Agent Hub's Process section and its release gate and CI files, as they are in the version being sent.
sent="$(git -C "$root" rev-parse -q --verify "refs/tags/$tag^{commit}" || git -C "$root" rev-parse -q --verify HEAD || true)"
mkdir "$work/known"
known_process "$root" "$work/known"
git -C "$root" show "$sent:devops/shim/claude-md-process.md" >"$work/process.md" 2>/dev/null \
  || cp "$root/devops/shim/claude-md-process.md" "$work/process.md"
# checks: lines of "<git's hash of the file> <path in the repo>".
checks="$(git -C "$root" ls-tree -r "$sent" -- devops/template/.github/scripts devops/template/.github/workflows 2>/dev/null \
  | awk '{ sub(/^devops\/template\//, "", $4); print $3, $4 }')" || checks=""

# hands_off <commit>: the Process section there isn't Agent Hub's own text (any version's), so it's left alone.
hands_off() {
  [ -n "$(in_clone ls-tree "$1" -- "$claude")" ] || return 1
  # A link or a folder by that name isn't Agent Hub's either.
  read_copy "$1" "$work/claude.md" "$claude" || return 0
  ! is_agent_hubs "$(process_text "$work/claude.md")" "$work/known"
}
# new_process <commit> <to>: its CLAUDE.md with the new version's Process section, every other byte the same.
# It fails when there's nothing to change.
new_process() {
  local first last end="" own=""
  read_copy "$1" "$work/claude.md" "$claude" || return 1
  read -r first last < <(process_span "$work/claude.md") || return 1
  if [[ "$(sed -n "${first}p" "$work/claude.md")" == *$'\r' ]]; then end=$'\r'; fi
  # shellcheck disable=SC2154 # own_rules_line comes from process-section.sh
  if [ "$(sed -n "${last}p" "$work/claude.md" | tr -d '\r')" = "$own_rules_line" ]; then own="$own_rules_line"; fi
  {
    head -n "$((first - 1))" "$work/claude.md"
    { process_text "$work/process.md"; if [ -n "$own" ]; then printf '%s\n' "$own"; fi; } | sed "s/\$/$end/"
    tail -n "+$((last + 1))" "$work/claude.md"
  } >"$2"
  ! cmp -s "$work/claude.md" "$2"
}
# old_checks <tree>: the release gate and CI files that repo has that aren't the same as Agent Hub's, one per line.
old_checks() {
  local hash path there
  while read -r hash path; do
    [ -n "$path" ] || continue
    there="$(in_clone ls-tree "$1" -- "$path" | awk '{ print $3 }')"
    if [ -n "$there" ] && [ "$there" != "$hash" ]; then echo "$path"; fi
  done <<<"$checks"
}

# with_file <tree> <path> <file>: that tree with that file in it, still runnable if it was.
with_file() {
  local blob mode
  mode="$(in_clone ls-tree "$1" -- "$2" | cut -c1-6)" && blob="$(in_clone hash-object -w -- "$3")" || return 1
  rm -f -- "$work/index"
  GIT_INDEX_FILE="$work/index" in_clone read-tree "$1" &&
    GIT_INDEX_FILE="$work/index" in_clone update-index --add --cacheinfo "${mode:-100644},$blob,$2" &&
    GIT_INDEX_FILE="$work/index" in_clone write-tree
}

# commit_copy <tree> <file> <message> <parent...>: a new commit holding that tree with that AGENT-HUB.md.
commit_copy() {
  local tree message="$3" parents=() p
  tree="$(with_file "$1" "$file" "$2")" || return 1
  shift 3
  for p in "$@"; do parents+=(-p "$p"); done
  in_clone commit-tree "$tree" "${parents[@]}" -m "$message"
}

# shipped <repo> <main> <branch>: did that release already merge into main? Prints yes or no.
shipped() {
  local merged
  merged="$(gh api "repos/$1/pulls?state=closed&base=$2&head=${1%%/*}:$3&per_page=100" \
    --jq '[.[] | select(.merged_at != null)] | length')" || return 1
  if [ "$merged" = 0 ]; then echo no; else echo yes; fi
}
# open_release <repo> <main>: its open release branch, the way the release gate picks it: the newest
# one, unless it already shipped. Prints nothing when none is open.
open_release() {
  local newest is
  newest="$(in_clone for-each-ref --format='%(refname:strip=2)' refs/heads/release/ | LC_ALL=C sort | tail -n 1)"
  [ -n "$newest" ] || return 0
  is="$(shipped "$1" "$2" "$newest")" || return 1
  if [ "$is" = no ]; then echo "$newest"; fi
}
# new_release <repo> <main>: release/<today>, or with the next letter when that name was used, even
# if its branch is gone: the gate would take a new branch with a shipped name for the shipped one.
new_release() {
  local letter name is
  for letter in "" b c d e f g h i j k l m n o p q r s t u v w x y z; do
    name="release/$today$letter"
    if in_clone show-ref -q --verify "refs/heads/$name"; then continue; fi
    is="$(shipped "$1" "$2" "$name")" || return 1
    if [ "$is" = no ]; then echo "$name"; return 0; fi
  done
  return 1
}

# settle <branch commit> <base commit> <merge base> <to>: AGENT-HUB.md with both sides' lines and the
# new version. The version line is made the same on all three first, so it can't conflict. It fails
# when the two sides changed another line in different ways: those are hand edits, so the owner decides.
settle() {
  local one
  read_copy "$1" "$work/ours" && read_copy "$3" "$work/before" && read_copy "$2" "$work/theirs" || return 1
  for one in ours before theirs; do bash "$set_version" "$work/$one" "$tag" >/dev/null 2>&1 || return 1; done
  git merge-file -p "$work/ours" "$work/before" "$work/theirs" >"$4" 2>/dev/null
}

# describe <old version> <flags> <also changed>: the pull request's text. Uses $tag.
describe() {
  printf '%s\n' "Moves this repo from Agent Hub $1 to $tag. It changes only the version line in $file$3, with one commit for each version sent here." "" \
    "What's in it: https://github.com/$hub/tree/$tag" ""
  if [ -n "$2" ]; then printf '**For you to look at:**\n%s\n\n' "$2"; fi
  printf '%s\n' "Review it and merge it with a merge commit. A newer Agent Hub version is added here while this is open."
}

# plain_names <branch...>: branch names from a repo end up in the summary, so only plain ones will do.
odd="a branch name there has characters this script doesn't accept."
plain_names() {
  local name
  for name in "$@"; do [[ "$name" =~ ^[A-Za-z0-9._/-]+$ ]] || return 1; done
}

# The caller runs this inside "if", where a failed command doesn't stop the script,
# so every call checks its own result.
update_repo() {
  local repo="$1" main rows number head base url version best="" best_version="" others="" from flags="" notes="" cut="" left="" is tries
  local start head_sha base_sha before tree="" conflicts names new message settled=yes also="" old path
  fail() { say "- $repo: **$1** Stopped there for this repo."; return 1; }
  clone="$work/clone-${repo//\//_}.git"

  main="$(gh api "repos/$repo" --jq .default_branch)" && [ -n "$main" ] \
    || { fail "couldn't read the repo (does the token have access to it?)."; return 1; }
  plain_names "$main" || { fail "$odd"; return 1; }
  # Its own open update pull requests. A fork can use any branch name, so forks don't count.
  rows="$(gh api --paginate "repos/$repo/pulls?state=open&per_page=100" \
    --jq ".[] | select(.head.repo.full_name == \"$repo\" and (.head.ref | startswith(\"agent-hub/v\"))) | [.number, .head.ref, .base.ref, .html_url] | @tsv")" \
    || { fail "couldn't list its pull requests."; return 1; }
  mkdir "$clone" && in_clone clone -q --bare --filter=blob:none "$git_server/$repo.git" . 2>"$work/err" \
    || { fail "couldn't read its branches."; return 1; }

  # The older way opened one per version, so there can be several: the newest version's carries on.
  while IFS=$'\t' read -r number head base url; do
    [ -n "$number" ] || continue
    if read_copy "refs/heads/$head" "$work/copy"; then version="$(version_in "$work/copy" || true)"; else version=""; fi
    if [ -z "$best" ] || at_least "$version" "$best_version"; then
      if [ -n "$best" ]; then others+=" ${best##*$'\t'}"; fi
      best="$number"$'\t'"$head"$'\t'"$base"$'\t'"$url"; best_version="$version"
    else
      others+=" $url"
    fi
  done <<<"$rows"
  if [ -n "$others" ]; then notes+=" Older update pull requests are open too; close them:$others."; fi

  if [ -n "$best" ]; then
    IFS=$'\t' read -r number head base url <<<"$best"
    plain_names "$head" "$base" || { fail "$odd"; return 1; }
    if [ -n "$best_version" ] && at_least "$best_version" "$tag"; then
      say "- $repo: $url into $base already names $best_version, so it's left as it is.$notes"
      return 0
    fi
    # Not in an open release (opened into main the old way, or its release shipped without it and
    # GitHub may have aimed it at main): it moves to the open one.
    if [[ "$base" != release/* ]]; then
      left="$base"
    else
      is="$(shipped "$repo" "$main" "$base")" || { fail "couldn't tell whether $base is still open."; return 1; }
      if [ "$is" = yes ]; then left="$base"; fi
    fi
  else
    number=""; head="agent-hub/$tag"
  fi
  if [ -z "$number" ] || [ -n "$left" ]; then
    base="$(open_release "$repo" "$main")" || { fail "couldn't tell which release branch is open."; return 1; }
    if [ -z "$base" ]; then
      cut="$(new_release "$repo" "$main")" || { fail "couldn't find a free name for a new release branch."; return 1; }
      base="$cut"
    fi
  fi
  plain_names "$base" "$head" || { fail "$odd"; return 1; }
  # A release branch that isn't there yet starts where main is.
  if [ -n "$cut" ]; then start="$main"; else start="$base"; fi
  base_sha="$(in_clone rev-parse -q --verify "refs/heads/$start")" || { fail "couldn't read its $start branch."; return 1; }

  if ! read_copy "$base_sha" "$work/base.md"; then
    say "- $repo: **no $file it could read on $start**, so it probably isn't on Agent Hub yet. Take it off the list or add the shim (/adopt-agent-hub)."
    return 1
  fi
  from="$(version_in "$work/base.md" || true)"
  if [ -n "$from" ] && at_least "$from" "$tag"; then
    if [ -n "$number" ]; then notes+=" $url is behind it, so you can close it."; fi
    say "- $repo: already on $from, so there's nothing to send.$notes"
    return 0
  fi

  if [ -n "$number" ]; then
    head_sha="$(in_clone rev-parse -q --verify "refs/heads/$head")" || { fail "couldn't read its $head branch."; return 1; }
  else
    if in_clone show-ref -q --verify "refs/heads/$head"; then
      fail "the branch $head is already there with no open pull request. Open one from it, or delete the branch and run this again."; return 1
    fi
    head_sha="$base_sha"
  fi
  if ! read_copy "$head_sha" "$work/new.md" || ! cp "$work/new.md" "$work/head.md" \
    || ! bash "$set_version" "$work/new.md" "$tag" >/dev/null 2>&1; then
    say "- $repo: **$file was edited by hand and has no single version line now**, so nothing was changed. Put the line back first."
    return 1
  fi
  if edited_by_hand "$work/base.md" || edited_by_hand "$work/head.md"; then
    flags+="- $file was edited by hand in this repo. The edit is left as it is. Keep it, or move it into this repo's own CLAUDE.md."
    notes+=" $file was edited by hand there; the edit is left as it is, for you to decide."
  fi

  tree="$(in_clone rev-parse "$head_sha^{tree}")" || { fail "couldn't read its files."; return 1; }
  if hands_off "$base_sha" || hands_off "$head_sha"; then
    flags+="${flags:+$'\n'}- The Process section in $claude was edited by hand, so it's left as it is and needs a look: compare it with [Agent Hub's text](https://github.com/$hub/blob/$tag/devops/shim/claude-md-process.md)."
    notes+=" The Process section in its $claude was edited by hand; it's left as it is, for you to look at."
  elif new_process "$head_sha" "$work/new-claude.md"; then
    tree="$(with_file "$tree" "$claude" "$work/new-claude.md")" || { fail "couldn't put the new Process section in."; return 1; }
  fi

  message="chore: follow Agent Hub $tag (was ${best_version:-$from})"
  new="$(commit_copy "$tree" "$work/new.md" "$message" "$head_sha")" || { fail "couldn't make the commit."; return 1; }
  if [ -n "$number" ]; then
    # Would that conflict? merge-tree says so without touching any branch: the merged tree, then the files.
    if in_clone merge-tree --write-tree -z --name-only --no-messages "$new" "$base_sha" >"$work/merge" 2>"$work/err"; then
      conflicts=()
    elif [ $? = 1 ]; then
      mapfile -d '' -t conflicts <"$work/merge"
      tree="${conflicts[0]}"; conflicts=("${conflicts[@]:1}")
    else
      fail "couldn't check $head for conflicts."; return 1
    fi
    if [ "${#conflicts[@]}" = 1 ] && [ "${conflicts[0]}" = "$file" ]; then
      before="$(in_clone merge-base "$head_sha" "$base_sha")" || before=""
      if [ -n "$before" ] && settle "$head_sha" "$base_sha" "$before" "$work/settled.md"; then
        new="$(commit_copy "$tree" "$work/settled.md" "$message, with $base merged in" "$head_sha" "$base_sha")" \
          || { fail "couldn't make the merge commit."; return 1; }
        notes+=" It had a conflict in $file, settled with Agent Hub's newest copy."
      else
        settled=no
      fi
    elif [ "${#conflicts[@]}" -gt 0 ]; then
      settled=no
    fi
    if [ "$settled" = no ]; then
      # File names come from the repo, so anything but plain letters, digits and ._/- becomes a "?".
      names="$(printf '%s\0' "${conflicts[@]}" | LC_ALL=C tr -c 'A-Za-z0-9._/\0-' '?' | sed 's/\x0/, /g')"
      flags+="${flags:+$'\n'}- It has a merge conflict with \`$base\` that this script won't settle, in: \`${names%, }\`. Ask Claude to solve it."
      notes+=" **It has a merge conflict with $base in \`${names%, }\`; ask Claude to solve it.**"
    fi
  fi

  # What the repo has once this is merged, against Agent Hub's copies and against what it has now.
  tree="$(in_clone rev-parse "$new^{tree}")" || { fail "couldn't read its files."; return 1; }
  if [ -n "$number" ]; then
    tree="$(in_clone merge-tree --write-tree --name-only --no-messages "$new" "$base_sha" 2>/dev/null | head -n 1 || true)"
  fi
  if [ "$(in_clone ls-tree "$tree" -- "$claude")" != "$(in_clone ls-tree "$base_sha" -- "$claude")" ]; then
    also=" and the Process section in $claude"
  fi
  old="$(old_checks "$tree")"
  if [ -n "$old" ]; then
    flags+="${flags:+$'\n'}- These files differ from Agent Hub's copies at $tag. None is changed here. Ask Claude to compare them and bring over what's missing:"
    while read -r path; do
      flags+=$'\n'"  - \`$path\`"
      if [[ "$path" == */ci.yml ]]; then flags+=" (may differ on purpose: each app adds its own steps)"; fi
    done <<<"$old"
    if grep -q 'release-gate' <<<"$old"; then
      flags+=$'\n'"- The release gate needs a few GitHub settings, once per repo, \`RELEASE_GATE_ALERTS_TOKEN\` included: [the gate's settings](https://github.com/$hub/blob/$tag/devops/README.md#release-gate-settings-once-per-repo-on-github)."
    fi
  fi

  # Never forced: if someone pushed in the meantime, GitHub refuses it and nothing is lost.
  set -- "$new:refs/heads/$head"
  if [ -n "$cut" ]; then set -- "$base_sha:refs/heads/$cut" "$@"; fi
  in_clone push -q --atomic "$git_server/$repo.git" "$@" 2>"$work/err" \
    || { fail "couldn't push to $head${cut:+ and $cut}. Run this again."; return 1; }
  if [ -n "$cut" ]; then notes=" There was no open release branch, so it made $cut from $main.$notes"; fi

  if [ -n "$left" ]; then notes=" It wasn't in an open release, so this run moved it there from $left.$notes"; fi

  local title="Agent Hub $tag (from ${from:-an unknown version})" body
  body="$(describe "${from:-an unknown version}" "$flags" "$also")"
  if [ -n "$number" ]; then
    set -- -f title="$title" -f body="$body"
    if [ -n "$left" ]; then set -- "$@" -f base="$base"; fi
    # Tried again on a hiccup: the branch already names the new version, so a later run would skip it.
    for tries in 2 1 0; do
      if gh api -X PATCH "repos/$repo/pulls/$number" "$@" >/dev/null; then break; fi
      [ "$tries" -gt 0 ] || { fail "added $tag to $url but couldn't change its title, description or base. Do that by hand."; return 1; }
      sleep "$retry"
    done
    say "- $repo: added $tag to $url into $base.$notes"
  else
    url="$(gh api -X POST "repos/$repo/pulls" -f title="$title" -f head="$head" -f base="$base" -f body="$body" --jq .html_url)" \
      || { fail "made the branch $head but couldn't open the pull request into $base. Open it by hand.$notes"; return 1; }
    say "- $repo: opened $url into $base.$notes"
  fi
  [ "$settled" = yes ]
}

for repo in "${repos[@]}"; do
  if ! [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
    say "- \"$repo\": **not a repo name** like owner/repo. Skipped."
    problems=$((problems + 1))
    continue
  fi
  if ! update_repo "$repo"; then
    problems=$((problems + 1))
  fi
done

if [ "$problems" -gt 0 ]; then
  say "$problems repo(s) need a look (above)."
  exit 1
fi
