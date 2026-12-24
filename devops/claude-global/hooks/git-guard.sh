#!/usr/bin/env bash
# git-guard: Claude Code PreToolUse hook.
# Free stand-in for GitHub branch protection (paid on private repos). A seat belt, not a lock.
#   Hard block (exit 2): push to main/master, force push, skipped hooks (--no-verify), deleting main.
#   Ask first:           commands that throw away work, or merge a PR (gh pr merge, or the GitHub API).
# Everything else passes through untouched.
# It looks at each command in the line on its own, with the quotes around a word dropped, the way the
# shell and git read it. So text inside a commit message is never mistaken for a command.
set -f # a word like * is never swapped for file names

input="$(cat)"

# Pull the "command" field out of the hook JSON without needing jq.
cmd="$(printf '%s' "$input" | tr -d '\n' \
  | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\(\([^"\\]\|\\.\)*\)".*/\1/p')"
[ -z "$cmd" ] && exit 0

# Only care about git and gh commands.
printf '%s' "$cmd" | grep -Eiq '(git|gh)' || exit 0

block() {
  echo "BLOCKED by git-guard: $1" >&2
  echo "This rule comes from DEVOPS.md. Do not retry another way. Stop and tell the user what you were trying to do." >&2
  exit 2
}

ask_json() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"git-guard: %s"}}\n' "$1"
}

# commands: every git, gh and cd command in the line, one per line, its words split by \037.
# It undoes the JSON escapes, then reads the text like a shell: quotes, ; | & and new lines,
# $(...) and `...`, comments, redirects and heredocs. "bash -c '...'" is read as commands too.
# A line "(" or ")" marks where a subshell starts and ends, because a cd in it ends with it.
commands() {
  printf '%s\n' "$cmd" | LC_ALL=C awk -v PS="$powershell" '
    function hex(h,   i, n) { n = 0; for (i = 1; i <= length(h); i++) n = n * 16 + index("0123456789abcdef", tolower(substr(h, i, 1))) - 1; return n }
    function unjson(s,   out, i, c, n) {
      out = ""
      while ((i = index(s, "\\")) > 0) {
        out = out substr(s, 1, i - 1); c = substr(s, i + 1, 1); s = substr(s, i + 2)
        if (c == "n") out = out "\n"
        else if (c == "t") out = out "\t"
        else if (c == "r" || c == "b" || c == "f") out = out " "
        else if (c == "u") { n = hex(substr(s, 1, 4)); s = substr(s, 5); out = out (n > 0 && n < 128 ? sprintf("%c", n) : "?") }
        else out = out c
      }
      return out s
    }
    # base: a command word without its folder or .exe: "C:\Program Files\Git\cmd\git.exe" is git.
    function base(w) { gsub(/.*[\/\\]/, "", w); sub(/^[{(]+/, "", w); sub(/\.[eE][xX][eE]$/, "", w); return tolower(w) }
    # flush: one command is complete. Print it if it is git, gh or cd; look inside "bash -c <text>".
    function flush(seg,   w, n, i, j, b, line, runs) {
      if (seg == "") return
      if (piped != "" && seg ~ ("^" US "([^" US "]*/)?(ba|z|da)?sh(" US "-[a-z]+)*$")) run_words(piped) # echo "..." | bash
      n = split(substr(seg, 2), w, US); runs = 0
      for (i = 1; i <= n; i++) {
        b = base(w[i])
        if (i == 1 && b ~ /^(cd|chdir|pushd|sl|set-location)$/ && (sep == "|" || sep == "&")) return # it ends right there
        if ((i == 1 && b ~ /^(cd|chdir|pushd|popd|sl|set-location|push-location|pop-location)$/) || b == "git" || b == "gh") {
          line = b
          for (j = i + 1; j <= n; j++) { gsub(/\n/, " ", w[j]); line = line US w[j] }
          print line
          return
        }
        if (b ~ /^(bash|sh|zsh|dash|ksh|pwsh|powershell|cmd|eval|iex|invoke-expression|ssh|su|wsl)$/) { runs = 1; shell_here = 1 }
        else if (runs && w[i] ~ /[ \t\n]/ && w[i] ~ /[gG]([iI][tT]|[hH])/) run_text(w[i])
      }
    }
    function run_words(seg,   w, n, i) { piped = ""; n = split(substr(seg, 2), w, US); for (i = 1; i <= n; i++) if (w[i] ~ /[ \t\n]/) run_text(w[i]) }
    function run_text(t,   s0, p0, n0) { s0 = S; p0 = P; n0 = N; S = t; P = 1; N = length(t); parse(""); S = s0; P = p0; N = n0 }
    # heredocs: the text after a line with <<EOF is data, not commands, unless a shell reads it.
    # With no closing word it was not a heredoc, so it is read as commands.
    function heredocs(list,   d, n, i, rest, body, line, k, found, tabs) {
      n = split(substr(list, 2), d, US)
      for (i = 1; i <= n; i++) {
        tabs = (substr(d[i], 1, 1) == "-"); rest = substr(S, P); body = ""; found = 0
        while (rest != "") {
          k = index(rest, "\n"); line = k ? substr(rest, 1, k - 1) : rest
          rest = k ? substr(rest, k + 1) : ""
          if (tabs) sub(/^\t+/, "", line)
          if (line == substr(d[i], 2)) { found = 1; break }
          body = body line "\n"
        }
        if (!found) return
        P = N - length(rest) + 1
        if (shell_here) run_text(body)
      }
    }
    # parse: read commands until <stop> (")" or "`" when inside a substitution) or the end.
    function parse(stop,   seg, word, has, c, c2, k, skip, docs, q, saved) {
      seg = ""; word = ""; has = 0; skip = 0; docs = ""; saved = shell_here; shell_here = 0
      while (P <= N) {
        c = substr(S, P, 1); c2 = substr(S, P + 1, 1)
        if (c == stop) break
        if (PS && c == "<" && c2 == "#" && (k = index(substr(S, P), "#>"))) { P += k + 1; continue } # a PowerShell comment
        # End of a word.
        if (index(" \t\n;|&()<>", c)) {
          if (has && (c == "<" || c == ">") && word ~ /^[0-9]+$/) { word = ""; has = 0 } # the 2 in 2>
          if (has) {
            if (skip == 2) docs = docs US heredash word
            else if (!skip) seg = seg US word
            else if (skip == 3 && seg ~ (US "([^" US "]*/)?(ba|z|da)?sh")) run_text(word)
            word = ""; has = 0; skip = 0
          }
          if (c == "<" || c == ">") {
            skip = 1
            if (c == "<" && substr(S, P, 3) == "<<<") { skip = 3; P += 3 }
            else if (c == "<" && c2 == "<") { skip = 2; P += 2; heredash = "+"; if (substr(S, P, 1) == "-") { heredash = "-"; P++ } }
            else { P++; while (P <= N && index(">&|", substr(S, P, 1))) P++ }
            if (substr(S, P, 1) == "(") skip = 0
            continue
          }
          if (c == "&" && c2 == ">") { P++; continue } # &> file
          P++
          if (c == " " || c == "\t") continue
          sep = (c2 == c || substr(S, P - 2, 1) == c) ? c c : c # | or ||, & or &&
          flush(seg); piped = (sep == "|") ? seg : ""; seg = ""; skip = 0; sep = ""
          if (c == "(" || c == ")") print c
          if (c == "\n") { if (docs != "") heredocs(docs); docs = ""; shell_here = 0 }
          continue
        }
        if (c == "#" && !has) { while (P <= N && substr(S, P, 1) != "\n") P++; continue }
        has = 1
        if (PS && c == "`") { if (c2 == "\n") { if (word == "") has = 0 } else word = word c2; P += 2; continue }
        if (c == "\\" && !PS) {
          if (c2 == "\n") { P += 2; if (word == "") has = 0; continue }
          if (c2 ~ /[A-Za-z0-9._-]/) word = word c c2; else word = word c2 # keeps C:\repo\git.exe whole
          P += 2; continue
        }
        if (c == "@" && (c2 == "\047" || c2 == "\"") && substr(S, P + 2, 1) == "\n") { # a PowerShell here-string
          k = index(substr(S, P + 2), "\n" c2 "@")
          if (k) { word = word substr(S, P + 3, k - 2); P += k + 4; continue }
        }
        if (c == "$" && c2 == "\047") { P++; continue }
        if (c == "\047") {
          k = index(substr(S, P + 1), "\047")
          if (k) { word = word substr(S, P + 1, k - 1); P += k + 1; continue }
        }
        if (c == "\"" && closes(P + 1)) {
          P++
          while (P <= N && (q = substr(S, P, 1)) != "\"") {
            c2 = substr(S, P + 1, 1)
            if (PS && q == "`") { word = word c2; P += 2 }
            else if (!PS && q == "\\" && c2 != "" && index("$`\"\\\n", c2)) { if (c2 != "\n") word = word c2; P += 2 }
            else if ((q == "$" && c2 == "(") || q == "`") word = word inner(q)
            else { word = word q; P++ }
          }
          P++; continue
        }
        if ((c == "$" && c2 == "(") || c == "`") { word = word inner(c); continue }
        word = word c; P++
      }
      if (has) { if (skip == 3 && seg ~ (US "([^" US "]*/)?(ba|z|da)?sh")) run_text(word); else if (!skip) seg = seg US word }
      flush(seg); shell_here = saved
    }
    # inner: read the commands inside $(...) or `...`, and leave "$()" in the word.
    function inner(q) {
      print "("
      if (q == "`") { if (!index(substr(S, P + 1), "`")) { P++; print ")"; return "`" } P++; parse("`") }
      else { P += 2; parse(")") }
      P++; print ")"
      return "$()"
    }
    # closes: this double quote has an end.
    function closes(i) { while (i <= N) { c9 = substr(S, i, 1); if (c9 == (PS ? "`" : "\\")) i++; else if (c9 == "\"") return 1; i++ } return 0 }
    { US = "\037"; S = unjson($0); P = 1; N = length(S); parse("") }'
}

# In PowerShell a \ is just a letter and ` is the escape; in Bash it's the other way round.
powershell=0
if printf '%s' "$input" | tr -d '\n' | grep -Eq '"tool_name"[[:space:]]*:[[:space:]]*"PowerShell"'; then powershell=1; fi

# cwd from the hook JSON; Windows paths arrive as C:\\Users\\..., so turn \\ into /.
dir="$(printf '%s' "$input" | tr -d '\n' | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g')"
dir="${dir:-.}"
branch="" # the branch a "git checkout" earlier in the same line switched to
before=() # the folder and branch to go back to, for each open subshell
came_from="$dir"
new_tree=0 # a "git worktree add" earlier in the line: its folder isn't there yet

# go_to <folder>: prints that folder, seen from the current one, or the current one if it isn't there.
go_to() {
  local to="${1//\\//}"
  # shellcheck disable=SC2088 # the ~ is the text Claude typed
  case "$to" in "~" | "~/"*) to="$HOME${to#\~}" ;; '$HOME'*) to="$HOME${to#\$HOME}" ;; esac
  (cd "$dir" 2>/dev/null && cd "$to" 2>/dev/null && pwd) || printf '%s\n' "$dir"
}

is_main() { [ "$1" = main ] || [ "$1" = master ]; }

# check_push <folder> <words after "push">
check_push() {
  local at="$1" top now ref to all=0 remote=0 skip=0 word
  local -a refs=()
  shift
  for word in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$word" in
      --forc* | --mir*) block "force push is not allowed." ;;
      --all | --al | --branches | --br*) all=1 ;;
      --push-option | --repo | --receive-pack | --exec) skip=1 ;;
      --*) ;;
      -?*)
        # Short flags can share a dash (-uf). -o takes the rest, or the next word.
        case "${word%%o*}" in *f*) block "force push is not allowed." ;; esac
        [[ "$word" != *o ]] || skip=1 ;;
      +*) block "force push is not allowed." ;;
      *) if [ "$remote" = 0 ]; then remote=1; else refs+=("$word"); fi ;;
    esac
  done
  # The main-branch rules only apply in repos that adopted the baseline (DEVOPS.md at the root).
  top="$(git -C "$at" rev-parse --show-toplevel 2>/dev/null)"
  [ -n "$top" ] && [ -f "$top/DEVOPS.md" ] || return 0
  local why="pushing to main. Main only changes through an approved pull request on GitHub."
  [ "$all" = 0 ] || block "$why"
  now="${branch:-$(git -C "$top" rev-parse --abbrev-ref HEAD 2>/dev/null)}"
  if [ "${#refs[@]}" = 0 ] && is_main "$now"; then
    block "you are on $now. Switch to the session's release branch before pushing. Main only changes through an approved pull request on GitHub."
  fi
  for ref in "${refs[@]}"; do
    to="${ref##*:}"; to="${to//\\/}"
    [ "$ref" != : ] || block "$why" # every branch both sides have
    # HEAD, @ and $(...) most likely mean the branch we are on.
    case "$to" in HEAD | @ | *'$'*) to="$now" ;; esac
    to="${to#refs/}"; to="${to#heads/}"
    # shellcheck disable=SC2053 # a pattern like refs/heads/* covers main
    if [[ main == $to || master == $to ]]; then block "$why"; fi
  done
}

# check_commit <words after "commit">: -n skips the hooks. Words after -m and friends are text.
check_commit() {
  local word i c skip=0
  for word in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$word" in
      --) return 0 ;;
      --no-veri*) block "--no-verify skips the safety hooks." ;;
      --message | --file | --author | --date | --template | --reuse-message | --reedit-message | --fixup | --squash | --cleanup | --trailer | --pathspec-from-file) skip=1 ;;
      --*) ;;
      -?*)
        for ((i = 1; i < ${#word}; i++)); do
          c="${word:i:1}"
          case "$c" in
            n) block "git commit -n is --no-verify, which skips the safety hooks." ;;
            m | F | c | C | t) [ "$((i + 1))" -lt "${#word}" ] || skip=1; break ;;
            S | u) break ;;
          esac
        done ;;
    esac
  done
}

check_git() {
  local at="$dir" sub word flags=" " plain=" "
  # Options that come before the git command, like -C <folder> and -c <key=value>.
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) at="$(go_to "${2:-.}")"; shift ;;
      -c | --git-dir | --work-tree | --namespace | --config-env) shift ;;
      -*) ;;
      *) break ;;
    esac
    [ $# = 0 ] || shift
  done
  sub="${1:-}"; [ $# = 0 ] || shift
  if [ "$sub" = commit ]; then check_commit "$@"; return 0; fi
  for word in "$@"; do
    case "$word" in
      --no-veri*) block "--no-verify skips the safety hooks." ;;
      -*) flags+="$word " ;;
      *) plain+="$word " ;;
    esac
  done
  case "$sub" in
    push) check_push "$at" "$@" ;;
    checkout | switch)
      if [[ "$plain" == *" . "* ]]; then ask="this can throw away uncommitted work or a branch."; fi
      # Remember the branch it leaves us on: a new one, main, or one that exists.
      word="${plain# }"; word="${word%% *}"
      if [ "$at" = "$dir" ] && [ -n "$word" ] && { is_main "$word" || [[ "$flags" =~ \ -[bBcC]\  ]] ||
        git -C "$at" show-ref --verify --quiet "refs/heads/$word"; } && [[ "$flags" != *" -- "* ]]; then branch="$word"; fi ;;
    branch)
      if [[ "$flags" =~ \ (-[a-zA-Z]*[dD][a-zA-Z]*|--delete)\  ]]; then
        if [[ "$plain" == *" main "* || "$plain" == *" master "* ]]; then block "deleting main."; fi
        if [[ "$flags" =~ \ (-[a-zA-Z]*[Df][a-zA-Z]*|--force)\  ]]; then ask="this can throw away uncommitted work or a branch."; fi
      fi ;;
    reset) if [[ "$flags" == *" --hard "* ]]; then ask="this can throw away uncommitted work or a branch."; fi ;;
    clean) if [[ "$flags" =~ \ (-[a-zA-Z]*f[a-zA-Z]*|--force)\  ]]; then ask="this can throw away uncommitted work or a branch."; fi ;;
    restore)
      if [[ "$plain" == " ."* ]] && { [[ "$flags" != *" --staged "* && "$flags" != *" -S "* ]] || [[ "$flags" == *" --worktree "* || "$flags" == *" -W "* ]]; }; then
        ask="this can throw away uncommitted work or a branch."; fi ;;
    worktree) if [[ "$plain" == " add "* ]]; then new_tree=1; fi ;;
    stash) if [[ "$plain" == " drop "* || "$plain" == " clear "* ]]; then ask="this can throw away uncommitted work or a branch."; fi ;;
  esac
}

check_gh() {
  local word next="" method="" sends=0 text=" "
  local -a plain=()
  for word in "$@"; do
    case "$next" in
      method) method="$word"; next=""; continue ;;
      skip) next=""; continue ;;
      field) text+="$word "; sends=1; next=""; continue ;;
    esac
    case "$word" in
      -X | --method) next=method ;;
      -X*) method="${word#-X}"; method="${method#=}" ;;
      --method=*) method="${word#--method=}" ;;
      -R | --repo | -H | --header | -q | --jq | -t | --template | --hostname) next=skip ;;
      -f | -F | --field | --raw-field | --input) next=field ;;
      -f* | -F* | --field=* | --raw-field=* | --input=*) text+="$word "; sends=1 ;;
      -*) ;;
      *) plain+=("$word") ;;
    esac
  done
  local merging="merging a PR. Release PRs into main are merged by the user on GitHub, not by Claude."
  if [ "${plain[0]:-} ${plain[1]:-}" = "pr merge" ]; then ask="$merging"; fi
  [ "${plain[0]:-}" = api ] || return 0
  word="${plain[1]:-}"; word="${word%%\?*}"
  if [ "$word" = graphql ]; then
    if [[ "$text" =~ (mergePullRequest|enablePullRequestAutoMerge|enqueuePullRequest|mergeBranch) ]]; then ask="$merging"; fi
    return 0
  fi
  # Reading (GET) changes nothing. gh sends a POST by itself when there are fields.
  method="$(printf '%s' "$method" | tr '[:lower:]' '[:upper:]')"
  if [ "$method" = GET ] || { [ -z "$method" ] && [ "$sends" = 0 ]; }; then return 0; fi
  if [[ "$word" =~ pulls/[^/]+/(merge|ccr/auto_merge)$ || "$word" =~ repos/[^/]+/[^/]+/merges$ || "$word" =~ git/refs/heads/(main|master)$ ]]; then ask="$merging"; fi
}

ask=""
if ! found="$(commands)"; then ask="it couldn't read this command, so check it yourself."; fi
while IFS= read -r line; do
  # Split on \037 by hand: read would drop empty words.
  words=()
  while [[ "$line" == *$'\037'* ]]; do words+=("${line%%$'\037'*}"); line="${line#*$'\037'}"; done
  words+=("$line")
  case "${words[0]}" in
    git) check_git "${words[@]:1}" ;;
    gh) check_gh "${words[@]:1}" ;;
    "") ;;
    "(") before+=("$dir"$'\037'"$branch") ;;
    ")")
      if [ "${#before[@]}" -gt 0 ]; then
        dir="${before[-1]%%$'\037'*}"; branch="${before[-1]#*$'\037'}"; unset 'before[-1]'
      fi ;;
    *)
      last="$dir"
      if [ "${words[1]:-}" = - ] || [[ "${words[0]}" == pop* ]]; then dir="$came_from"; else dir="$(go_to "${words[1]:-$HOME}")"; fi
      came_from="$last"; branch=""
      if [ "$new_tree" = 1 ] && [ "$dir" = "$last" ]; then branch="(a new worktree's)"; fi ;;
  esac
done <<<"$found"

# A block anywhere in the line wins, so asking comes last.
if [ -n "$ask" ]; then ask_json "$ask"; fi
exit 0
