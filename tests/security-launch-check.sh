#!/usr/bin/env bash
# Tests for the story docs/requirements/features/security-launch-check.feature (the launch check).
# Each test fills in a sample check in a temp folder and runs the real scripts/launch-check.py on it,
# against a copy of the real guides/security.md. Run from the repo root: bash tests/security-launch-check.sh
set -u

script="$PWD/scripts/launch-check.py"
failed=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# sample <name>: a finished check for a made-up app, every row a pass with proof, in $tmp/<name>/check.md.
sample() {
  dir="$tmp/$1"; mkdir -p "$dir"
  cp guides/security.md "$dir/security.md"
  python3 "$script" --rules "$dir/security.md" --new "Sample app" "$dir/check.md" >/dev/null || return 1
  sed -i -E 's/^(\| [0-9]+ \| [^|]+ \|)  \|  \|$/\1 pass | tried it, refused |/; s/^Commit checked:.*/Commit checked: 0123456789abcdef0123456789abcdef01234567/' "$dir/check.md"
}
# set_row <Rules|Attacks> <number> <result> <proof>
set_row() {
  awk -v sec="## $1" -v n="$2" -v res="$3" -v proof="$4" -F'|' '
    /^## /{on = ($0 == sec)}
    on && $2 == " " n " " { print "|" $2 "|" $3 "| " res " | " proof " |"; next } { print }' "$dir/check.md" > "$dir/new" && mv "$dir/new" "$dir/check.md"
}
# expect <exit code> <first line> [text the output must hold]...
expect() {
  local code="$1" first="$2" out got p bad=0; shift 2
  out="$(python3 "$script" --rules "$dir/security.md" "$dir/check.md" 2>&1)"; got=$?
  [ "$got" -eq "$code" ] || { echo "    exit $got, not $code"; bad=1; }
  [ "$(head -1 <<<"$out")" = "$first" ] || { echo "    says: $(head -1 <<<"$out")"; bad=1; }
  for p in "$@"; do grep -qF -- "$p" <<<"$out" || { echo "    doesn't say: $p"; bad=1; }; done
  [ "$bad" -eq 0 ] || sed 's/^/      | /' <<<"$out"
  return "$bad"
}

every_rule_and_attack_has_a_result() {
  local bad=0
  sample all || return 1
  [ "$(grep -cE '^\| [0-9]+ \|' "$dir/check.md")" -eq 22 ] || { echo "    a new check doesn't have 8 rules and 14 attacks"; bad=1; }
  set_row Attacks 4 "doesn't apply" "no payments in this app"
  set_row Attacks 5 "Doesn’t apply" "no payments in this app"
  expect 0 "Ready to launch" || bad=1
  return "$bad"
}

a_fail_a_blank_or_a_missing_proof_isnt_ready() {
  local bad=0
  sample fail; set_row Attacks 1 fail "opened the other person's note"
  expect 1 "Not ready" "Attack 1, Change an ID in the URL: fail" || bad=1
  sample blank; set_row Rules 3 "" ""
  expect 1 "Not ready" "Rule 3, Access: no result yet" || bad=1
  sample noproof; set_row Attacks 9 pass ""
  expect 1 "Not ready" "Attack 9, Database injection: no proof" || bad=1
  sample norow; sed -i '/^| 14 | /d' "$dir/check.md"
  expect 1 "Not ready" "Attack 14, Pull keys from the app or Git: no row" || bad=1
  sample odd; set_row Attacks 2 "probably fine" "looked at it"
  expect 1 "Not ready" "Attack 2, Open pages signed out: \"probably fine\" isn't one of the four results" || bad=1
  sample twice; printf '\n## Attacks\n\n| 1 | Change an ID in the URL | pass | x |\n' >> "$dir/check.md"; set_row Attacks 1 fail "got in"
  expect 1 "Not ready" "Attack 1, Change an ID in the URL" "listed twice" || bad=1
  sample renamed; sed -i 's/^| 3 | Make yourself admin |/| 3 | Something else |/' "$dir/check.md"
  expect 1 "Not ready" "Attack 3, Make yourself admin: the row is named \"Something else\"" || bad=1
  sample nocommit; sed -i 's/^Commit checked:.*/Commit checked: the latest/' "$dir/check.md"
  expect 1 "Not ready" "Commit checked" || bad=1
  # A brand new check is a list of blanks, never a pass.
  sample new; rm "$dir/check.md"; python3 "$script" --rules "$dir/security.md" --new "Sample app" "$dir/check.md" >/dev/null
  expect 1 "Not ready" "Rule 1, Data: no result yet" "Attack 14, Pull keys from the app or Git: no result yet" || bad=1
  # Starting a new check never wipes a finished one.
  sample keep; cp "$dir/check.md" "$dir/before"
  python3 "$script" --rules "$dir/security.md" --new "Sample app" "$dir/check.md" >/dev/null 2>&1 && { echo "    --new wrote over a finished check"; bad=1; }
  cmp -s "$dir/before" "$dir/check.md" || { echo "    --new changed a finished check"; bad=1; }
  return "$bad"
}

cant_test_until_theres_a_server_is_never_a_pass() {
  sample server; set_row Attacks 6 "can't test until there's a server" "no payment server yet"
  expect 1 "Not ready" "Attack 6, Forge or replay a payment notice: can't test until there's a server"
}

only_i_accept_a_risk_in_writing() {
  local bad=0
  sample accept; set_row Attacks 7 fail "no limit on tries"
  printf '| 2027-01-04 | Attack 7 | "Only my brother-in-law has the link. Fix it by February." |\n' >> "$dir/check.md"
  expect 0 "Ready to launch" "1 accepted risk" "Attack 7, Guess passwords without limit: fail (no limit on tries), accepted 2027-01-04" || bad=1
  sample nodate; set_row Attacks 7 fail "no limit on tries"
  printf '|  | Attack 7 | "fine by me" |\n' >> "$dir/check.md"
  expect 1 "Not ready" "Attack 7, Guess passwords without limit: fail" "no date" || bad=1
  sample nowords; set_row Attacks 7 fail "no limit on tries"
  printf '| 2027-01-04 | Attack 7 |  |\n' >> "$dir/check.md"
  expect 1 "Not ready" "Attack 7, Guess passwords without limit: fail" "no words" || bad=1
  # The verdict shows today's hole next to my words, so an old yes can't quietly cover a new one.
  sample newhole; set_row Attacks 7 fail "anyone can reset any password"
  printf '| 2027-01-04 | Attack 7 | "slow guessing is fine" |\n' >> "$dir/check.md"
  expect 0 "Ready to launch" 'fail (anyone can reset any password), accepted 2027-01-04: "slow guessing is fine"' || bad=1
  grep -iF "different hole" agents/security.md | grep -qiF "ask" || { echo "    agents/security.md doesn't say to ask me again about a different hole"; bad=1; }
  # Accepting one risk covers that one only, and never a blank.
  sample other; set_row Attacks 7 fail "x"; set_row Attacks 8 fail "x"; set_row Attacks 9 "" ""
  printf '| 2027-01-04 | Attack 7 | "ok" |\n| 2027-01-04 | Attack 9 | "ok" |\n' >> "$dir/check.md"
  expect 1 "Not ready" "Attack 8, Reuse a session after sign-out: fail" "Attack 9, Database injection: no result yet" || bad=1
  # A row nobody can see on GitHub isn't my yes, whether its comment is closed or not.
  sample hidden; set_row Attacks 7 fail "no limit on tries"
  printf '<!-- old, fixed in January:\n| 2027-01-04 | Attack 7 | "ok" |\n-->\n' >> "$dir/check.md"
  expect 1 "Not ready" "Attack 7, Guess passwords without limit: fail" || bad=1
  sample hiddenopen; set_row Attacks 7 fail "no limit on tries"
  printf '<!--\n| 2027-01-04 | Attack 7 | "ok" |\n' >> "$dir/check.md"
  expect 1 "Not ready" "Attack 7, Guess passwords without limit: fail" || bad=1
  # Rule 7 and Attack 7 are different things.
  sample mix; set_row Rules 7 fail "x"
  printf '| 2027-01-04 | Attack 7 | "ok" |\n' >> "$dir/check.md"
  expect 1 "Not ready" "Rule 7, Uploads and AI: fail" || bad=1
  return "$bad"
}

a_new_attack_on_the_page_reopens_old_checks() {
  local bad=0
  sample grow
  expect 0 "Ready to launch" || bad=1
  sed -i '/^| 14 | /a | 15 | Read the backups | Opens a backup file | Always | It is locked | 8 |' "$dir/security.md"
  expect 1 "Not ready" "Attack 15, Read the backups: no row" || bad=1
  # A rule or attack typed so the script can't number it stops it. It's never skipped.
  sample typo; sed -i '/^| 14 | /a | 15. | Read the backups | Opens a backup file | Always | It is locked | 8 |' "$dir/security.md"
  expect 2 "Can't tell: can't read the number on this line of $dir/security.md: | 15. | Read the backups | Opens a backup file | Always | It is locked | 8 |" || bad=1
  # GitHub shows these as rows and headings too, so they stop it as well.
  sample space; sed -i '/^| 14 | /a \ | 15 | Read the backups | Opens a backup file | Always | It is locked | 8 |' "$dir/security.md"
  expect 2 "Can't tell: can't read the number on this line of $dir/security.md:  | 15 | Read the backups | Opens a backup file | Always | It is locked | 8 |" || bad=1
  sample nopipe; sed -i '/^| 14 | /a 15 | Read the backups | Opens a backup file | Always | It is locked | 8 |' "$dir/security.md"
  expect 2 "Can't tell: can't read the number on this line of $dir/security.md: 15 | Read the backups | Opens a backup file | Always | It is locked | 8 |" || bad=1
  sample spacerule; sed -i '/^## The 14 attacks/i \ ### 9. Backups' "$dir/security.md"
  expect 2 "Can't tell: can't read the number on this line of $dir/security.md:  ### 9. Backups" || bad=1
  sample typorule; sed -i '/^## The 14 attacks/i ### 9 Backups' "$dir/security.md"
  expect 2 "Can't tell: can't read the number on this line of $dir/security.md: ### 9 Backups" || bad=1
  return "$bad"
}

it_runs_before_anyone_but_me_gets_in() {
  local bad=0
  # one_line <file> <phrase>...: one single line of the file holds every phrase.
  one_line() {
    local file="$1" lines p; lines="$(cat "$1")"; shift
    for p in "$@"; do lines="$(grep -iF -- "$p" <<<"$lines")"; done
    [ -n "$lines" ] || { echo "    $file has no line with: $*"; return 1; }
  }
  one_line agents/solution-architect.md "# Security: <yes, launch or no" || bad=1
  one_line agents/solution-architect.md "first lets someone else use the app" '`# Security: launch`' || bad=1
  one_line agents/security.md "launch check" "before anyone but me" "Opus" || bad=1
  one_line agents/security.md "scripts/launch-check.py" "docs/security-check.md" || bad=1
  one_line agents/security.md "again" "server" "can't test until there's a server" || bad=1
  one_line guides/security.md '`# Security: launch`' "launch check" || bad=1
  one_line AGILE-PROCESS.md "launch check" "before anyone but me" || bad=1
  return "$bad"
}

for scenario in \
  every_rule_and_attack_has_a_result \
  a_fail_a_blank_or_a_missing_proof_isnt_ready \
  cant_test_until_theres_a_server_is_never_a_pass \
  only_i_accept_a_risk_in_writing \
  a_new_attack_on_the_page_reopens_old_checks \
  it_runs_before_anyone_but_me_gets_in
do
  "$scenario"
  result "$scenario" "$?"
done
exit "$failed"
