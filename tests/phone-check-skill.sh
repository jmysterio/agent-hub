#!/usr/bin/env bash
# Tests for the phone-check skill, named after the scenarios in
# docs/requirements/features/phone-check-skill.feature. They read the skill and tools.md:
# the skill is instructions for Claude, so its words are what can be checked here.
# Usage: bash tests/phone-check-skill.sh
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
skill=devops/claude-global/skills/phone-check/SKILL.md
failures=0
bad=0

# has <file> <words>: the file says these words, wherever its lines break.
has() {
  local text
  text="$(tr '\n' ' ' <"$1" 2>/dev/null | tr -s ' ')"
  grep -qiF -- "$2" <<<"$text" || { echo "    $1 doesn't say: $2"; bad=1; }
}
# lacks <file> <pattern> <what that would be>
lacks() {
  if [ ! -f "$1" ]; then echo "    $1 doesn't exist"; bad=1; return; fi
  if grep -niE -- "$2" "$1"; then echo "    $1 has $3 (above)"; bad=1; fi
}
report() {
  if (( bad )); then echo "FAIL: $1"; failures=$((failures + 1)); else echo "PASS: $1"; fi
  bad=0
}

lacks "$skill" 'kaizen|field ?(book|notes)|songbook|band-' "an app's name"
# A port: a number after a colon or the word port, or any number of four or five digits.
lacks "$skill" '(localhost|>|[0-9]):[0-9]{2,5}|port[ -]+[0-9]|(^|[^0-9.])[0-9]{4,5}([^0-9]|$)' "a port number"
grep -q '^name: phone-check$' "$skill" 2>/dev/null || { echo "    $skill has no name line"; bad=1; }
row="$(grep -F '| **phone-check** |' tools.md)"
grep -qF 'Kept in Agent Hub (`devops/claude-global/skills/phone-check/`)' <<<"$row" || { echo "    tools.md doesn't say it's kept in Agent Hub: $row"; bad=1; }
report "The skill lives in Agent Hub"

has "$skill" "Use the phone check command that app's \`CLAUDE.md\` names, exactly as written"
has "$skill" "If it names none, ask me"
has "$skill" "Never pick a command or a port yourself"
has guides/phone-apps.md "Phone check:"
report "Each app says how it's checked"

has "$skill" "says it runs on my iPhone"
has "$skill" "say why in one line and stop"
grep -qiE "^description:.*only.*iPhone" "$skill" 2>/dev/null || { echo "    the skill's description doesn't keep it to iPhone apps"; bad=1; }
has guides/phone-apps.md "Only for apps whose CLAUDE.md says they run on my iPhone"
report "Apps that aren't for the phone skip it"

has "$skill" "leave it running and tell me"
has "$skill" "whichever app it is"
has "$skill" "Stop only a server you started in this check"
# No line may tell Claude to free up the port.
lacks "$skill" 'clear (the|that) port|free (up )?(the|that) port|(stop|kill|end) (whatever|anything|what|any server)|Stop-Process[^`]*-Name|taskkill' "an order to stop someone else's server"
report "It never stops a server it didn't start"

for words in \
  "which branch the folder is on" "Don't switch branches with uncommitted changes" \
  "Get-NetTCPConnection -State Listen" "Get-CimInstance Win32_Process" "live-reloading server" "shows an old build" \
  "Get-NetIPConfiguration" "not a VPN" "Public" "Never change that setting or a firewall rule" \
  "not \`localhost\`" "background:#fff" "as text too" "Never put a token or password" \
  "three to six things" "one action and what to expect" "runs off the side" "Saving visibly confirms" \
  "Add buttons are at the top" "long lists collapse" "link both ways" "No clutter" \
  "I type passwords on the phone" "throwaway records"; do
  has "$skill" "$words"
done
report "The useful parts are still there"

echo
if (( failures )); then echo "$failures failed"; exit 1; fi
echo "All phone check skill tests passed."
