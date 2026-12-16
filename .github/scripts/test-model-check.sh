#!/usr/bin/env bash
# Tests for model-check.py: builds small throwaway repos and checks what passes and what fails.
# Run: bash .github/scripts/test-model-check.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
check="$here/model-check.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0
fail=0

# A small good repo: two agents, each on its set model, and the table that sets them.
make_repo() {
  local dir="$tmp/$1"
  mkdir -p "$dir/.github" "$dir/agents"
  cat > "$dir/.github/models.json" <<'JSON'
{
  "families": ["opus", "sonnet", "haiku"],
  "never": ["fable"],
  "agents": {
    "agents/builder.md": { "name": "Builder", "model": "sonnet", "also": ["opus"] },
    "agents/shipper.md": { "name": "Shipper", "model": "haiku", "also": [] }
  }
}
JSON
  printf -- '---\nmodel: sonnet\nmodel_note: '\''Opus only on a story marked "# Hard: yes"'\''\n---\n# Builder\nName: B\n\nNever Fable (cost).\n' > "$dir/agents/builder.md"
  printf -- '---\nmodel: haiku\nmodel_note: Haiku always\n---\n# Shipper\nName: S\n' > "$dir/agents/shipper.md"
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
expect "right models pass" pass "$d"

d="$(make_repo wrong-model)"
sed -i 's/^model: sonnet$/model: haiku/' "$d/agents/builder.md"
expect "a wrong model fails, with file and line" fail "$d" "agents/builder.md:2: model is haiku, but Builder uses sonnet"

d="$(make_repo fable-model)"
sed -i 's/^model: haiku$/model: Fable/' "$d/agents/shipper.md"
expect "Fable as the model fails" fail "$d" "agents/shipper.md:2: names Fable"

d="$(make_repo fable-note)"
sed -i 's/^model_note: Haiku always$/model_note: FABLE for big jobs/' "$d/agents/shipper.md"
expect "Fable anywhere in the front matter fails (any case)" fail "$d" "agents/shipper.md:3: names Fable"

d="$(make_repo affable-note)"
sed -i 's/^model_note: Haiku always$/model_note: Haiku always, affable tone/' "$d/agents/shipper.md"
expect "a word that only contains fable (affable) is fine" pass "$d"

d="$(make_repo fable-body)"
printf 'Never the Fable model.\n' >> "$d/agents/shipper.md"
expect "\"never Fable\" below the front matter is fine" pass "$d"

d="$(make_repo no-front-matter)"
sed -i '1,4d' "$d/agents/builder.md"
expect "missing front matter fails" fail "$d" "agents/builder.md:1: no front matter"

d="$(make_repo not-closed)"
sed -i '4d' "$d/agents/builder.md"
expect "front matter that never closes fails" fail "$d" "agents/builder.md:1: no front matter"

d="$(make_repo no-model)"
sed -i '/^model: haiku$/d' "$d/agents/shipper.md"
expect "front matter without a model line fails" fail "$d" "agents/shipper.md:1: front matter has no 'model:' line"

d="$(make_repo version)"
sed -i 's/^model: sonnet$/model: sonnet-4/' "$d/agents/builder.md"
expect "a version number fails" fail "$d" "use a family name only"

d="$(make_repo note-names-other)"
sed -i 's/^model_note: Haiku always$/model_note: Sonnet for long notes/' "$d/agents/shipper.md"
expect "model_note naming a model the agent never uses fails" fail "$d" "agents/shipper.md:3: model_note names sonnet"

d="$(make_repo extra-agent)"
printf -- '---\nmodel: opus\n---\n# Extra\n' > "$d/agents/extra.md"
expect "an agent file missing from the table fails" fail "$d" "agents/extra.md:1: no model set for this agent"

d="$(make_repo gone-agent)"
rm "$d/agents/shipper.md"
expect "a table entry whose file is gone fails" fail "$d" "lists agents/shipper.md, which doesn't exist"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
