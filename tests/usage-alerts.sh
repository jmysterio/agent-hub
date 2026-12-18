#!/usr/bin/env bash
# Tests for docs/requirements/features/usage-alerts.feature (warn me before the GitHub minutes run out,
# and count Agent Hub's own minutes until January). A stand-in gh answers from sample files, so nothing
# here touches GitHub. Run from the repo root: bash tests/usage-alerts.sh
set -u
root=$(pwd)
script="$root/.github/scripts/usage-check.sh"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }

# The stand-in gh: "gh api [-X METHOD] PATH [fields] [--jq EXPR]". A GET answers from $FIX/<path with
# / ? & = turned into _>, or fails if there's no such file. Billing paths answer only when GH_TOKEN is
# "billing-ok". Every write is logged to $GH_LOG and answers {"number": 99}.
mkdir -p "$work/bin"
cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
shift # api
method=GET path="" jq="" fields=()
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method=$2; shift 2 ;;
    --jq) jq=$2; shift 2 ;;
    -f|-F) fields+=("$2"); shift 2 ;;
    *) path=$1; shift ;;
  esac
done
if [ "$method" != GET ]; then
  { echo "$method $path"; printf '  %s\n' "${fields[@]}"; } >> "$GH_LOG"
  out='{"number": 99}'
else
  case "$path" in *settings/billing*) [ "${GH_TOKEN:-}" = billing-ok ] || { echo '{"message":"Resource not accessible"}'; exit 1; } ;; esac
  key=$(printf '%s' "$path" | tr '/?&=' '____')
  [ -f "$FIX/$key" ] || { echo '{"message":"Not Found"}'; exit 1; }
  out=$(cat "$FIX/$key")
fi
if [ -n "$jq" ]; then jq -r "$jq" <<<"$out"; else echo "$out"; fi
GH
chmod +x "$work/bin/gh"

# new_case <name>: a fresh case with its own samples, config and log.
new_case() {
  case_dir="$work/$1"; mkdir -p "$case_dir/fix"
  export FIX="$case_dir/fix" GH_LOG="$case_dir/gh.log" USAGE_CONFIG="$case_dir/config.json"
  : > "$GH_LOG"
  cat > "$USAGE_CONFIG" <<CFG
{"owner": "me", "included_minutes": 2000, "thresholds": [50, 75, 90], "log_repo": "me/hub", "log_until": "2026-12-31"}
CFG
  export USAGE_TODAY=2026-12-18 BILLING_TOKEN=billing-ok
  fix 'repos/me/hub/issues?state=all&labels=usage-alert&per_page=100' '[]'
  fix 'repos/me/hub/issues?state=all&labels=minutes-log&per_page=100' '[]'
  fix 'repos/me/hub/actions/runs?created=2026-12-17&per_page=100&page=1' '{"workflow_runs": []}'
}
fix() { printf '%s' "$2" > "$FIX/$(printf '%s' "$1" | tr '/?&=' '____')"; }
used() { fix 'users/me/settings/billing/usage/summary?year=2026&month=12&product=actions' \
  "{\"usageItems\": [{\"product\": \"Actions\", \"unitType\": \"Minutes\", \"grossQuantity\": $1}, {\"product\": \"Actions\", \"unitType\": \"GigabyteHours\", \"grossQuantity\": 5}]}"; }
alerts_open() { fix 'repos/me/hub/issues?state=all&labels=usage-alert&per_page=100' "$1"; }
run_check() { PATH="$work/bin:$PATH" GH_TOKEN=issues bash "$script" "$@" 2>&1; }
opened() { grep -c '^  title=GitHub minutes:' "$GH_LOG"; }

# 1. An alert at each level
t1() {
  new_case level; used 1100
  out=$(run_check run)
  grep -qF 'GitHub minutes this month: 1100 of 2000 used (55%).' <<<"$out" || { echo "    $out"; return 1; }
  [ "$(opened)" = 1 ] || return 1
  grep -qxF '  title=GitHub minutes: 50% used (2026-12)' "$GH_LOG" || return 1
  grep -qF '  body=**Dan (Project Manager)**' "$GH_LOG" || return 1
  grep -qF '1100 of the 2000 free minutes used, 900 left' "$GH_LOG"
}
# 2. Never the same alert twice
t2() {
  new_case twice; used 1200
  alerts_open '[{"title": "GitHub minutes: 50% used (2026-12)"}]'
  run_check run >/dev/null; [ "$(opened)" = 0 ] || return 1
  used 1600; run_check run >/dev/null
  [ "$(opened)" = 1 ] && grep -qxF '  title=GitHub minutes: 75% used (2026-12)' "$GH_LOG"
}
# 3. A new month starts fresh
t3() {
  new_case month; used 1900
  alerts_open '[{"title": "GitHub minutes: 50% used (2026-11)"}, {"title": "GitHub minutes: 75% used (2026-11)"}, {"title": "GitHub minutes: 90% used (2026-11)"}]'
  run_check run >/dev/null
  [ "$(opened)" = 1 ] && grep -qxF '  title=GitHub minutes: 90% used (2026-12)' "$GH_LOG"
}
# 4. It runs often and costs nothing
t4() {
  python3 - "$root/.github/workflows/usage-alerts.yml" <<'PY'
import sys, yaml
w = yaml.safe_load(open(sys.argv[1]))
on = w[True] if True in w else w["on"]
assert on["schedule"][0]["cron"].split()[1] == "*/6", on
assert "workflow_dispatch" in on
assert w["permissions"] == {"contents": "read", "issues": "write", "actions": "read"}, w["permissions"]
PY
  grep -qF 'jmysterio/agent-hub' "$root/.github/usage-alerts.json"
}
# 5. The token can't read billing
t5() {
  new_case notoken; used 1500; export BILLING_TOKEN=no-plan-permission
  out=$(run_check report)
  grep -qF "Usage check: the token can't read billing yet" <<<"$out" && grep -qF '"Plan" (read-only)' <<<"$out" || return 1
  [ "$(opened)" = 0 ] || return 1
  out=$(run_check run); grep -qF "the token can't read billing yet" <<<"$out"
}
# 6. Dan reports usage every day
t6() {
  new_case report; used 640
  out=$(run_check report)
  grep -qxF -- '- **GitHub minutes this month:** 640 of 2000 used (32%).' <<<"$out" || { echo "    $out"; return 1; }
  grep -qF 'usage-check.sh report' "$root/.github/scripts/project-check.sh"
}
# 7. The levels are easy to change
t7() {
  new_case levels; used 300
  jq '.included_minutes = 1000 | .thresholds = [25, 60]' "$USAGE_CONFIG" > "$USAGE_CONFIG.new" && mv "$USAGE_CONFIG.new" "$USAGE_CONFIG"
  out=$(run_check run)
  grep -qF '300 of 1000 used (30%)' <<<"$out" && grep -qxF '  title=GitHub minutes: 25% used (2026-12)' "$GH_LOG"
}
# Two runs on 2026-12-17: one job of 61 seconds (2 minutes) plus a skipped one, one of 30 seconds and one of 4 minutes.
sample_runs() {
  fix 'repos/me/hub/actions/runs?created=2026-12-17&per_page=100&page=1' \
    '{"workflow_runs": [{"id": 1, "status": "completed"}, {"id": 2, "status": "completed"}, {"id": 3, "status": "in_progress"}]}'
  fix 'repos/me/hub/actions/runs?created=2026-12-17&per_page=100&page=2' '{"workflow_runs": []}'
  fix 'repos/me/hub/actions/runs/1/jobs?filter=all&per_page=100' \
    '{"jobs": [{"started_at": "2026-12-17T10:00:00Z", "completed_at": "2026-12-17T10:01:01Z"}, {"started_at": "2026-12-17T10:02:00Z", "completed_at": "2026-12-17T10:02:00Z"}]}'
  fix 'repos/me/hub/actions/runs/2/jobs?filter=all&per_page=100' \
    '{"jobs": [{"started_at": "2026-12-17T11:00:00Z", "completed_at": "2026-12-17T11:00:30Z"}, {"started_at": "2026-12-17T11:00:00Z", "completed_at": "2026-12-17T11:04:00Z"}]}'
}
log_issue_with() { # <comment count> <comments JSON>
  fix 'repos/me/hub/issues?state=all&labels=minutes-log&per_page=100' '[{"number": 7, "title": "Agent Hub minutes log"}]'
  fix 'repos/me/hub/issues/7' "{\"comments\": $1}"
  fix 'repos/me/hub/issues/7/comments?per_page=100&page=1' "$2"
}
# 8. Dan counts Agent Hub's own minutes until January
t8() {
  new_case log; used 100; sample_runs
  log_issue_with 1 '[{"body": "**Dan (Project Manager)**\n\n2026-12-16: 10 minutes. Running total: 10 minutes.\n<!-- minutes-log day: 2026-12-16 total: 10 -->"}]'
  out=$(run_check run)
  grep -qF 'Logged 2026-12-17: 7 minutes (running total 17).' <<<"$out" || { echo "    $out"; return 1; }
  grep -qxF 'POST repos/me/hub/issues/7/comments' "$GH_LOG" || return 1
  grep -qF '2026-12-17: 7 minutes. Running total: 17 minutes.' "$GH_LOG" || return 1
  # Never the same day twice: once 2026-12-17 is logged, a second run adds nothing.
  : > "$GH_LOG"
  log_issue_with 2 '[{"body": "<!-- minutes-log day: 2026-12-16 total: 10 -->"}, {"body": "2026-12-17: 7 minutes. Running total: 17 minutes.\n<!-- minutes-log day: 2026-12-17 total: 17 -->"}]'
  out=$(run_check run)
  grep -qF 'nothing new to log' <<<"$out" && ! grep -q 'comments' "$GH_LOG"
}
t8_first() { # The first run opens the log issue and logs yesterday.
  new_case firstlog; used 100; sample_runs
  out=$(run_check run)
  grep -qxF '  title=Agent Hub minutes log' "$GH_LOG" && grep -qxF 'POST repos/me/hub/issues/99/comments' "$GH_LOG" \
    && grep -qF 'Logged 2026-12-17: 7 minutes (running total 7).' <<<"$out"
}
# 9. Dan's brief has the running total
t9() {
  new_case brief; used 100
  log_issue_with 2 '[{"body": "2026-12-16: 10 minutes. Running total: 10 minutes."}, {"body": "**Dan (Project Manager)**\n\n2026-12-17: 7 minutes. Running total: 17 minutes.\n<!-- minutes-log day: 2026-12-17 total: 17 -->"}]'
  out=$(run_check report)
  grep -qxF -- '- **Agent Hub minutes (if it were private):** 17 so far, 7 yesterday.' <<<"$out" || { echo "    $out"; return 1; }
}
# 10. The log stops after the end date
t10() {
  new_case stop; export USAGE_TODAY=2027-01-02
  fix 'users/me/settings/billing/usage/summary?year=2027&month=1&product=actions' '{"usageItems": []}'
  fix 'users/me/settings/billing/actions' '{"total_minutes_used": 20}'
  log_issue_with 1 '[{"body": "2026-12-31: 3 minutes. Running total: 90 minutes.\n<!-- minutes-log day: 2026-12-31 total: 90 -->"}]'
  out=$(run_check run)
  ! grep -q comments "$GH_LOG" && grep -qF 'nothing new to log' <<<"$out" || { echo "    $out"; return 1; }
  # And with no log issue at all, nothing is opened after the end date.
  fix 'repos/me/hub/issues?state=all&labels=minutes-log&per_page=100' '[]'
  : > "$GH_LOG"; run_check run >/dev/null
  ! grep -q 'minutes log' "$GH_LOG"
}

t1; result "An alert at each level" $?
t2; result "Never the same alert twice" $?
t3; result "A new month starts fresh" $?
t4; result "It runs often and costs nothing" $?
t5; result "The token can't read billing" $?
t6; result "Dan reports usage every day" $?
t7; result "The levels are easy to change" $?
t8; result "Dan counts Agent Hub's own minutes until January" $?
t8_first; result "The first run opens the log and logs yesterday" $?
t9; result "Dan's brief has the running total" $?
t10; result "The log stops after the end date" $?
exit "$failed"
