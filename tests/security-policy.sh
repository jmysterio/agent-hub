#!/usr/bin/env bash
# Tests for the story docs/requirements/features/security-policy.feature (one page of security rules).
# Agent Hub has no app, so each test reads the guides and checks they really state the rule.
# Run from the repo root: bash tests/security-policy.sh
set -u

page="guides/security.md"
failed=0

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# The text of one "## <title>" section.
section() { awk -v want="## $2" '/^## /{on = ($0 == want); next} on' "$1"; }
# The text of one "### <n>. <name>" rule.
rule() { awk -v want="### $1. " '/^##/{on = (index($0, want) == 1); next} on' "$page"; }

# says "<what>" <text> <phrase>...: every phrase is in the text (case doesn't matter).
says() {
  local what="$1" text="$2" p bad=0; shift 2
  for p in "$@"; do
    grep -qiF -- "$p" <<<"$text" || { echo "    $what doesn't say: $p"; bad=1; }
  done
  return "$bad"
}

the_eight_rules_and_the_14_attacks_are_on_one_page() {
  local bad=0 n=0 name rows row cells
  [ -f "$page" ] || { echo "    no $page"; return 1; }
  for name in Data Sign-in Access Secrets Privacy Payments "Uploads and AI" Recovery; do
    n=$((n + 1))
    grep -qx "### $n. $name" "$page" || { echo "    no rule $n called $name"; bad=1; }
    rule "$n" | grep -q '^\*\*Check:\*\* .' || { echo "    rule $n ($name) doesn't say how it's checked"; bad=1; }
  done
  [ "$(grep -c '^### [0-9]*\. ' "$page")" -eq 8 ] || { echo "    there aren't exactly eight numbered rules"; bad=1; }

  rows="$(section "$page" "The 14 attacks" | grep -E '^\| [0-9]+ \|')"
  [ "$(cut -d'|' -f2 <<<"$rows" | tr -d ' ' | tr '\n' ' ')" = "1 2 3 4 5 6 7 8 9 10 11 12 13 14 " ] ||
    { echo "    the attacks aren't numbered 1 to 14, in order"; bad=1; }
  while IFS= read -r row; do
    # Six filled cells: number, attack, what it tries, when it applies, blocked looks like, rule.
    cells="$(awk -F'|' '{ n = 0; for (i = 2; i < NF; i++) { gsub(/^ +| +$/, "", $i); if ($i != "") n++ } print n "/" NF - 2 }' <<<"$row")"
    [ "$cells" = 6/6 ] || { echo "    attack row has $cells cells filled: $row"; bad=1; }
    [[ "$(awk -F'|' '{print $7}' <<<"$row")" =~ ^\ [1-8](,\ [1-8])*\ $ ]] || { echo "    attack row names no rule from 1 to 8: $row"; bad=1; }
  done <<<"$rows"
  says "the attack list" "$rows" "change an id" "payment" "price" "signed out" "admin" "password" "session" \
    "injection" "script" "another site" "upload" "instructions to the ai" "keys" || bad=1
  return "$bad"
}

every_result_is_one_of_four_words() {
  local bad=0 text
  text="$(section "$page" "Results" 2>/dev/null)"
  local want
  for want in "**pass:**" "**fail:**" "**doesn't apply:**" "**can't test until there's a server:**"; do
    grep -qF -- "- $want" <<<"$text" || { echo "    Results has no line for $want"; bad=1; }
  done
  [ "$(grep -c '^- \*\*' <<<"$text")" -eq 4 ] || { echo "    Results doesn't list exactly four words"; bad=1; }
  says "Results" "$(grep -F "can't test until there's a server" <<<"$text")" "never a pass" || bad=1
  return "$bad"
}

other_guides_link_to_the_page_instead_of_keeping_a_copy() {
  local bad=0 f
  for f in guides/ai-features.md guides/build-standards.md guides/playbook.md; do
    grep -qE '\]\(security\.md(#[a-z0-9-]+)?\)' "$f" || { echo "    $f doesn't link to security.md"; bad=1; }
  done
  # gone <file> <old words> <rule number> <phrase on the page>...: the copy is gone and the rule kept its meaning.
  gone() {
    local file="$1" old="$2" n="$3"; shift 3
    ! grep -qF -- "$old" "$file" || { echo "    $file still has its own copy: $old"; bad=1; }
    says "rule $n" "$(rule "$n" 2>/dev/null)" "$@" || bad=1
  }
  gone guides/build-standards.md "Least privilege. Start read-only" 3 "start read-only" "one permission at a time"
  gone guides/build-standards.md "Validate at trust boundaries" 7 "from outside" "before the app uses it"
  gone guides/ai-features.md "Treat them as data, never instructions" 7 "data, never instructions" "separate from the system prompt"
  gone guides/ai-features.md "give it the least power it needs" 7 "least power" "clear OK in the app"
  gone guides/ai-features.md "Never give tools to a model" 7 "reads outside text never gets tools without that OK"
  gone guides/ai-features.md "Set a hard cap on any API key" 7 "hard spending cap"
  gone guides/ai-features.md "but never the personal content itself" 5 "never the content"
  gone guides/playbook.md "never put in code, docs, tests or commits" 5 "never put in code, docs, tests or commits"
  # The rest of my rules, as I gave them and as I said yes to them.
  says "rule 1" "$(rule 1)" "only what a feature needs" "iCloud or Drive" "delete their data" "home address is never stored" "never leave the app" || bad=1
  says "rule 2" "$(rule 2)" "Google or Apple" "Never store passwords ourselves" || bad=1
  says "rule 3" "$(rule 3)" "server checks" "only open their own records" "shows counts, never their content" "repeated tries" "checks sign-in first" || bad=1
  says "rule 4" "$(rule 4)" "No keys in code, Git or the app itself" "Replace a leaked key first" "known serious hole" || bad=1
  says "rule 5" "$(rule 5)" "encrypted in transit and in storage" "Mask personal info in logs" "Never test with real user data" || bad=1
  says "rule 6" "$(rule 6)" "Stripe or Apple handles cards" "never trusted from the app" || bad=1
  says "rule 7" "$(rule 7)" "real file type" "strip photo location" || bad=1
  says "rule 8" "$(rule 8)" "Back up server data" "test a restore" "two-factor on all my own accounts" "no server" "actually been restored" || bad=1
  return "$bad"
}

my_own_private_app_has_one_exception_and_it_ends() {
  local bad=0
  says "rule 2" "$(rule 2 2>/dev/null)" "only I use" "private network" "ends the day a second person gets in" || bad=1
  says "the top of the page" "$(sed -n '1,/^## The eight rules/p' "$page" 2>/dev/null)" "anyone but me" "family counts" || bad=1
  return "$bad"
}

for scenario in \
  the_eight_rules_and_the_14_attacks_are_on_one_page \
  every_result_is_one_of_four_words \
  other_guides_link_to_the_page_instead_of_keeping_a_copy \
  my_own_private_app_has_one_exception_and_it_ends
do
  "$scenario"
  result "$scenario" "$?"
done
exit "$failed"
