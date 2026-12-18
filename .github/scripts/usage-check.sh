#!/usr/bin/env bash
# Usage check (docs/requirements/features/usage-alerts.feature). Two jobs:
#   1. Warn me when this month's GitHub Actions minutes pass a level in .github/usage-alerts.json
#      (50%, 75%, 90% of the free 2,000): one issue per level per month, so GitHub emails me.
#   2. Until the config's log_until date, count Agent Hub's own minutes. Agent Hub is public, so GitHub
#      bills nothing for it and shows no minutes; this adds up each job's time, rounded up to the
#      minute the way GitHub bills a private repo, and adds one comment a day to the
#      "Agent Hub minutes log" issue with that day's minutes and the running total.
#
# Usage:
#   usage-check.sh run     the workflow (.github/workflows/usage-alerts.yml): alerts and the log
#   usage-check.sh report  prints Dan's report lines, reads only (used by project-check.sh)
#
# Env: GH_TOKEN writes issues here (GITHUB_TOKEN). BILLING_TOKEN reads the owner's billing usage
# (the PROJECT_CHECK_TOKEN secret with the account permission "Plan: Read-only").
# USAGE_TODAY (YYYY-MM-DD) and USAGE_CONFIG only for tests. Days are UTC.
set -uo pipefail

MODE=${1:-run}
CONFIG=${USAGE_CONFIG:-.github/usage-alerts.json}
OWNER=$(jq -r .owner "$CONFIG")
INCLUDED=$(jq -r .included_minutes "$CONFIG")
LOG_REPO=$(jq -r .log_repo "$CONFIG")
LOG_UNTIL=$(jq -r .log_until "$CONFIG")
LOG_TITLE="Agent Hub minutes log"
TODAY=${USAGE_TODAY:-$(date -u +%Y-%m-%d)}
YESTERDAY=$(date -u -d "$TODAY -1 day" +%Y-%m-%d)
YEAR=${TODAY:0:4}; MONTH=${TODAY:5:2}
CANT_READ='Usage check: the token can'"'"'t read billing yet. To fix it, add the account permission "Plan" (read-only) to the "Project Check" token on GitHub (Settings, Developer settings, Fine-grained tokens).'

ghq() { local out; out=$(gh api "$@" 2>/dev/null) || return 1; [ -z "$out" ] || printf '%s\n' "$out"; }

# Minutes used this month on the owner's account. Prints a whole number, or fails.
month_minutes() {
  local n
  [ -n "${BILLING_TOKEN:-}" ] || return 1
  # The billing usage summary (current billing platform), then the older Actions billing call.
  n=$(GH_TOKEN="$BILLING_TOKEN" ghq "users/$OWNER/settings/billing/usage/summary?year=$YEAR&month=$((10#$MONTH))&product=actions" \
    --jq '[.usageItems[]? | select((.product | ascii_downcase) == "actions" and (.unitType | ascii_downcase) == "minutes")
           | .grossQuantity] | if length == 0 then empty else add | floor end') && [ -n "$n" ] && { echo "$n"; return 0; }
  n=$(GH_TOKEN="$BILLING_TOKEN" ghq "users/$OWNER/settings/billing/actions" --jq '.total_minutes_used // empty | floor') \
    && [ -n "$n" ] && { echo "$n"; return 0; }
  return 1
}

# ---- Alerts ----
alert_title() { echo "GitHub minutes: $1% used ($YEAR-$MONTH)"; }
existing_alerts() { ghq "repos/$LOG_REPO/issues?state=all&labels=usage-alert&per_page=100" --jq '.[].title'; }

alerts() {
  local used pct level="" t titles h
  if ! used=$(month_minutes); then echo "$CANT_READ"; return 0; fi
  pct=$(( used * 100 / INCLUDED ))
  echo "GitHub minutes this month: $used of $INCLUDED used ($pct%)."
  for t in $(jq -r '.thresholds[]' "$CONFIG" | sort -n); do [ "$pct" -ge "$t" ] && level=$t; done
  [ -n "$level" ] || return 0
  if ! titles=$(existing_alerts); then echo "Couldn't read the usage alerts, so no new one."; return 0; fi
  # The highest level reached, once a month. A level already passed (or a higher one) means no new issue.
  for h in $(jq -r '.thresholds[]' "$CONFIG"); do
    [ "$h" -ge "$level" ] && grep -qxF "$(alert_title "$h")" <<<"$titles" && return 0
  done
  local left=$(( INCLUDED - used )); [ "$left" -ge 0 ] || left=0
  gh api -X POST "repos/$LOG_REPO/issues" -f title="$(alert_title "$level")" -f 'labels[]=usage-alert' \
    -f body="**Dan (Project Manager)**"$'\n\n'"This month's GitHub Actions minutes passed $level%: $used of the $INCLUDED free minutes used, $left left. The free minutes reset on the 1st."$'\n\n'"When they run out, checks in the private repos stop until then. Agent Hub is public, so its checks keep running. Each level opens one issue a month, so GitHub emails you once per level. The levels live in \`.github/usage-alerts.json\`." \
    >/dev/null && echo "Opened the $level% alert." || echo "Couldn't open the $level% alert."
}

# ---- Agent Hub minutes log ----
log_issue() { ghq "repos/$LOG_REPO/issues?state=all&labels=minutes-log&per_page=100" \
  --jq "[.[] | select(.title == \"$LOG_TITLE\")][0].number // empty"; }

# The last logged day and running total, from the newest comment's marker line: "day total".
last_logged() {
  local n=$1 count page
  count=$(ghq "repos/$LOG_REPO/issues/$n" --jq .comments) || return 1
  [ "${count:-0}" -gt 0 ] || { echo "none 0"; return 0; }
  page=$(( (count + 99) / 100 ))
  ghq "repos/$LOG_REPO/issues/$n/comments?per_page=100&page=$page" \
    --jq '[.[].body | capture("<!-- minutes-log day: (?<d>[0-9-]+) total: (?<t>[0-9]+) -->")] | last
          | if . == null then "none 0" else "\(.d) \(.t)" end'
}

# Minutes Agent Hub would have been billed on day $1 (UTC): every job of every run that day,
# reruns included, each rounded up to a whole minute.
day_minutes() {
  local day=$1 page=1 ids all="" id m total=0
  while :; do
    ids=$(ghq "repos/$LOG_REPO/actions/runs?created=$day&per_page=100&page=$page" \
      --jq '.workflow_runs[] | select(.status == "completed") | .id') || return 1
    [ -n "$ids" ] || break
    all+="$ids"$'\n'; page=$((page + 1))
  done
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    m=$(ghq "repos/$LOG_REPO/actions/runs/$id/jobs?filter=all&per_page=100" \
      --jq '[.jobs[] | select(.started_at != null and .completed_at != null)
             | ((.completed_at | fromdate) - (.started_at | fromdate)) | if . > 0 then ((. + 59) / 60 | floor) else 0 end] | add // 0') || return 1
    total=$((total + m))
  done <<<"$all"
  echo "$total"
}

minutes_log() {
  local stop=$YESTERDAY n last day total m week logged=0
  [[ "$LOG_UNTIL" < "$stop" ]] && stop=$LOG_UNTIL
  n=$(log_issue) || { echo "Couldn't read the minutes log issue."; return 0; }
  if [ -z "$n" ]; then
    [[ "$TODAY" > "$LOG_UNTIL" ]] && return 0
    n=$(gh api -X POST "repos/$LOG_REPO/issues" -f title="$LOG_TITLE" -f 'labels[]=minutes-log' \
      -f body="**Dan (Project Manager)**"$'\n\n'"One comment a day until $LOG_UNTIL: the minutes Agent Hub's checks would have cost if the repo were private (each job's time, rounded up to the minute, the way GitHub bills), and the running total. Agent Hub stays public; this only collects numbers for the decision." \
      --jq .number) || { echo "Couldn't open the minutes log issue."; return 0; }
    last=none; total=0 # a new issue has no comments yet
  else
    read -r last total < <(last_logged "$n") || { echo "Couldn't read the minutes log."; return 0; }
    [ -n "$last" ] || { echo "Couldn't read the minutes log."; return 0; }
  fi
  # Start the day after the last one logged (going back at most 7 days), else yesterday.
  if [ "$last" = none ]; then day=$YESTERDAY
  else day=$(date -u -d "$last +1 day" +%Y-%m-%d)
    week=$(date -u -d "$YESTERDAY -6 days" +%Y-%m-%d); [[ "$day" < "$week" ]] && day=$week
  fi
  # At most two days a run: a busy day is hundreds of runs, one read each, and the next run catches up.
  local done_days=0
  while [[ ! "$day" > "$stop" ]] && [ "$done_days" -lt 2 ]; do
    m=$(day_minutes "$day") || { echo "Couldn't read Agent Hub's runs for $day."; return 0; }
    total=$((total + m))
    gh api -X POST "repos/$LOG_REPO/issues/$n/comments" \
      -f body="**Dan (Project Manager)**"$'\n\n'"$day: $m minutes. Running total: $total minutes."$'\n'"<!-- minutes-log day: $day total: $total -->" \
      >/dev/null || { echo "Couldn't add the minutes log comment for $day."; return 0; }
    echo "Logged $day: $m minutes (running total $total)."
    logged=1; done_days=$((done_days + 1))
    day=$(date -u -d "$day +1 day" +%Y-%m-%d)
  done
  [ "$logged" -eq 1 ] || echo "Minutes log: nothing new to log."
}

# ---- Dan's report lines ----
report() {
  local used n line="" count total m day when
  if used=$(month_minutes); then
    echo "- **GitHub minutes this month:** $used of $INCLUDED used ($(( used * 100 / INCLUDED ))%)."
  else
    echo "- $CANT_READ"
  fi
  n=$(log_issue) && [ -n "$n" ] || return 0
  count=$(ghq "repos/$LOG_REPO/issues/$n" --jq .comments) || return 0
  [ "${count:-0}" -gt 0 ] || return 0
  # The newest two markers: the running total, and the newest day's minutes.
  line=$(ghq "repos/$LOG_REPO/issues/$n/comments?per_page=100&page=$(( (count + 99) / 100 ))" \
    --jq '[.[].body | capture("(?<d>[0-9-]+): (?<m>[0-9]+) minutes\\. Running total: (?<t>[0-9]+) minutes")] | last
          | if . == null then empty else "\(.t)\t\(.m)\t\(.d)" end') || return 0
  [ -n "$line" ] || return 0
  IFS=$'\t' read -r total m day <<<"$line"
  if [ "$day" = "$YESTERDAY" ]; then when="yesterday"; else when="on $day"; fi
  echo "- **Agent Hub minutes (if it were private):** $total so far, $m $when."
}

case "$MODE" in
  run) alerts; minutes_log ;;
  report) report ;;
  *) echo "Usage: usage-check.sh run|report" >&2; exit 2 ;;
esac
