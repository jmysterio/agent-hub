#!/usr/bin/env bash
# Tests for rulebook-check.py: builds small throwaway repos and checks what passes and what fails.
# Run: bash .github/scripts/test-rulebook-check.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
check="$here/rulebook-check.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0
fail=0

# A small good repo: one agent file with the common sections, one process file, a link and a named path.
make_repo() {
  local dir="$tmp/$1"
  mkdir -p "$dir/.github" "$dir/agents" "$dir/guides"
  cat > "$dir/.github/rulebook.json" <<'JSON'
{
  "link_check_skip": ["skip/"],
  "path_mention_prefixes": ["agents/", "guides/"],
  "every_agent_file": { "glob": "agents/*.md", "sections": ["Rules", "Lessons", "Changelog"] },
  "files": { "PROCESS.md": ["The team", "Building"] }
}
JSON
  printf '# Tester\n\n## Jobs\nSee `guides/how.md`.\n\n## Rules\n- Be kind.\n\n## Lessons (newest first)\n\n## Changelog\n' > "$dir/agents/tester.md"
  printf '# Process\n\n## 1. The team\nRead [the tester](agents/tester.md#rules).\n\n## 5. Building (Jesse) _(planned)_\nPattern `agents/<name>.md` is fine.\n' > "$dir/PROCESS.md"
  printf '# How\n' > "$dir/guides/how.md"
  git -C "$dir" init -q
  git -C "$dir" add -A
  echo "$dir"
}

expect() { # expect <name> <pass|fail> <dir> [text the output must contain]
  local name="$1" want="$2" dir="$3" text="${4:-}" out code=0
  out="$(python3 "$check" "$dir" 2>&1)" || code=$?
  local got=pass
  [ "$code" -ne 0 ] && got=fail
  if [ "$got" = "$want" ] && { [ -z "$text" ] || grep -qF -- "$text" <<<"$out"; }; then
    echo "ok   $name"
    pass=$((pass + 1))
  else
    echo "FAIL $name (wanted $want${text:+ with \"$text\"}, got $got)"
    echo "$out" | sed 's/^/     /'
    fail=$((fail + 1))
  fi
}

d="$(make_repo good)"
expect "good rulebook passes" pass "$d"

d="$(make_repo broken-link)"
printf 'See [gone](agents/gone.md).\n' >> "$d/PROCESS.md"
expect "link to a missing file fails" fail "$d" "broken link to agents/gone.md"

d="$(make_repo broken-anchor)"
printf 'See [nope](agents/tester.md#no-such-part).\n' >> "$d/PROCESS.md"
expect "link to a missing heading fails" fail "$d" "no heading #no-such-part"

d="$(make_repo same-file-anchor)"
printf 'Back to [the team](#1-the-team).\n' >> "$d/PROCESS.md"
expect "link to a heading in the same file passes" pass "$d"

d="$(make_repo web-link)"
printf 'See [site](https://example.com/missing.md) and [mail](mailto:a@example.com).\n' >> "$d/PROCESS.md"
expect "web links are not checked" pass "$d"

d="$(make_repo code-fence)"
printf '```\n[not a link](agents/gone.md)\n## Rules\n```\n' >> "$d/PROCESS.md"
expect "links inside code blocks are ignored" pass "$d"

d="$(make_repo skipped)"
mkdir -p "$d/skip"
printf '[app repo path](docs/x.md)\n' > "$d/skip/README.md"
git -C "$d" add -A
expect "skipped folders aren't link-checked" pass "$d"

d="$(make_repo missing-section)"
sed -i '/^## Changelog/d' "$d/agents/tester.md"
expect "agent file missing Changelog fails" fail "$d" 'agents/tester.md: missing section "Changelog"'

d="$(make_repo missing-process-section)"
sed -i 's/^## 5. Building.*/## 5. Something else/' "$d/PROCESS.md"
expect "process file missing a section fails" fail "$d" 'PROCESS.md: missing section "Building"'

d="$(make_repo new-agent)"
printf '# New agent\n\n## Rules\n' > "$d/agents/new.md"
git -C "$d" add -A
expect "a new agent file needs the common sections too" fail "$d" 'agents/new.md: missing section "Lessons"'

d="$(make_repo missing-file)"
git -C "$d" rm -qf PROCESS.md
expect "a rulebook file that's gone fails" fail "$d" "PROCESS.md: missing file"

d="$(make_repo no-title)"
sed -i '1d' "$d/agents/tester.md"
expect "a file without a title line fails" fail "$d" "must start with a '# Title' line"

d="$(make_repo front-matter)"
sed -i '1i ---\nmodel: sonnet\n---' "$d/agents/tester.md"
expect "front matter before the title passes" pass "$d"

d="$(make_repo front-matter-no-title)"
sed -i '1s/.*/---\nmodel: sonnet\n---/' "$d/agents/tester.md"
expect "front matter with no title after it fails" fail "$d" "must start with a '# Title' line"

d="$(make_repo bad-path)"
printf 'Read `guides/renamed.md` first.\n' >> "$d/agents/tester.md"
expect "a named path that doesn't exist fails" fail "$d" 'names `guides/renamed.md`'

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
