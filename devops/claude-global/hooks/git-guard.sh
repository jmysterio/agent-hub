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
# A line ";" marks a place where the next command runs even if the one before it failed (not &&).
# "maybe" comes before a cd that may never run: after && or ||, or inside an if, a loop, a function or { }.
# "main-in <name>" says a variable or a for loop holds main.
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
    function base(w) { gsub(/.*[\/\\]/, "", w); sub(/^[\002{(]+/, "", w); sub(/\.[eE][xX][eE]$/, "", w); return tolower(w) }
    # open, shut: a ( ), $( ), if, loop, case or { } starts and ends. What the shell keeps of the folder:
    #   "=" all of it. ")" nothing. "}" all of it, if the group ran: && says so. "]" all of it, but it may not have run.
    #   "piped" is a block a pipe feeds: nothing either.
    # A group with no git, gh or cd in it is never printed. A loop is printed twice: the second time round
    # starts where the first one ended.
    function open(k, or, again) { kind[++groups] = k; maybe_not[groups] = or; loop[groups] = again }
    function emit(x) { while (shown < groups) { out[++lines] = "("; start[++shown] = lines + 1 } out[++lines] = x }
    function note(x) { if (shown == groups) out[++lines] = x } # what && or ; says, with nothing before it in the group
    function shut(   k, i, n) {
      k = kind[groups]
      if (shown == groups) {
        if (loop[groups]) {
          emit(";"); n = lines
          if (n - start[groups] > 5000) emit("long"); else { emit("again"); for (i = start[groups]; i <= n; i++) emit(out[i]); emit("once") }
        }
        if (maybe_not[groups] && k != "}") emit("failed") # "a || (b)": b may not have run
        emit(k == "case" ? "]" : k == "piped" ? ")" : k); shown--
      }
      groups--
    }
    function shut_to(n) { while (groups > n) shut() }
    # flush: one command is complete. Print it if it is git, gh or cd; look inside "bash -c <text>".
    function flush(seg,   w, n, i, before, not, fed) {
      if (seg == "") return
      before = last; last = "word"; in_block = 0; fed = (piped != "" && !PS)
      n = split(substr(seg, 2), w, US)
      for (i = 1; i <= n && !PS && w[i] ~ /^([{!]|if|then|else|elif|do|while|until|for|case|select|time)$/; i++) {
        if (w[i] ~ /^(else|elif)$/) note("else")
        if (w[i] == "!") not = 1
        # After ")" the { is the body of a function.
        if (w[i] == "{") { open(fed ? "piped" : (before == "||" || before == ")") ? "]" : "}", 0); before = ""; in_block = 1 }
        else if (w[i] == "case") open("case", 0)
        else if (w[i] ~ /^(if|while|until|for|select)$/) { open(fed ? "piped" : "]", 0, w[i] != "if"); before = ""; in_block = 1 }
      }
      if (w[1] == "function" && w[3] == "{" && !PS) open("]", 0)
      if (PS) loop_next = (w[1] ~ /^(foreach|for|while|do|foreach-object|%)$/ || w[n] ~ /^(foreach-object|%)$/ || loop_next)
      or_else = (before == "||"); and_then = (before == "&&")
      command(seg, and_then || not)
      if (not) emit("failed") # "! x && y": y runs when x failed
      if (w[1] ~ /^(fi|done|esac|[}])$/ && !PS && groups > 0 && kind[groups] != ")") shut()
      if (w[1] == "function" && !PS) last = ")"
    }
    function command(seg, unsure,   w, n, i, j, k, t, b, line, runs, first) {
      if (piped != "" && seg ~ ("^" US "([^" US "]*/)?(ba|z|da)?sh(" US "-[a-z]+)*$")) run_words(piped) # echo "..." | bash
      n = split(substr(seg, 2), w, US); runs = 0
      # What can stand before a command: { if then do !, NAME=value, and "function f {".
      for (first = (w[1] == "function" && w[3] == "{" && n > 3) ? 4 : 1; first < n && (w[first] ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || w[first] ~ /^([{!]|if|then|else|elif|do|while|until|time|command|builtin)$/); first++);
      for (i = 1; i <= n; i++) {
        line = w[i]; j = ""
        if (match(line, /^[$]?[A-Za-z_][A-Za-z0-9_:]*=/)) { j = substr(line, 1, RLENGTH - 1); line = substr(line, RLENGTH + 1) }
        else for (b = 2; b < i; b++) if (w[b] == "in" || w[b] == "=") { j = w[b - 1]; break }
        if (j != "" && line ~ /^([^:]*:)?(refs\/heads\/)?(main|master)$/) { sub(/^[$]/, "", j); emit("main-in" US j) }
      }
      if (tolower(w[first]) ~ /^(eval|iex|invoke-expression)$/ && first < n) { # its words are one command
        if (w[first + 1] ~ /^-[cC]/) first++ # iex -Command
        line = w[first + 1]; for (j = first + 2; j <= n; j++) line = line " " w[j]
        run_text(line, "eval"); return
      }
      for (i = 1; i <= n; i++) {
        b = base(w[i])
        if (i == first && b ~ /^(cd|chdir|pushd|sl|set-location)$/ && (sep == "|" || sep == "&" || (piped != "" && !PS && !in_block))) return # it ends right there
        if ((i == first && b ~ /^(cd|chdir|pushd|popd|sl|set-location|push-location|pop-location)$/) || b == "git" || b == "gh") {
          if (unsure && b != "git" && b != "gh") emit("maybe")
          if (or_else) emit("or")
          line = b
          if (b == "git") for (j = 1; j < i; j++) if (w[j] ~ /^GIT_DIR=/) line = line US "--git-dir=" substr(w[j], 9)
          for (j = i + 1; j <= n; j++) { t = w[j]; gsub(/\n/, " ", t); line = line US t }
          emit(line)
          if (b == "git") for (j = i + 1; j <= n; j++) { # commands git runs itself
            if (w[j] ~ /^(-x|--exec)$/ && w[j + 1] ~ /[ ]/) run_text(w[j + 1], ")")
            else if (w[j] ~ /^(-x.|--exec=)/ && w[j] ~ /[ ]/) run_text(substr(w[j], w[j] ~ /^--/ ? 8 : 3), ")")
            else if (w[j] ~ /^(foreach|run)$/) { t = ""; for (k = j + 1; k <= n; k++) t = t " " w[k]; if (w[i + 1] != "submodule" || t ~ /push|commit/) run_text(t, ")"); break } # a checkout in there changes the submodule only
          }
          return
        }
        if (b ~ /^(bash|sh|zsh|dash|ksh|pwsh|powershell|cmd|eval|iex|invoke-expression|ssh|su|wsl)$/) { runs = (b ~ /^(eval|iex|invoke-expression)$/) ? "eval" : ")"; shell_here = 1 }
        else if (runs && w[i] ~ /[ \t\n]/ && w[i] ~ /[gG]([iI][tT]|[hH])|[cC][dD]|[lL][oO][cC]/) run_text(w[i], runs)
      }
    }
    function run_words(seg,   w, n, i) { piped = ""; n = split(substr(seg, 2), w, US); for (i = 1; i <= n; i++) if (w[i] ~ /[ \t\n]/) run_text(w[i], ")") }
    # run_text: commands inside a word. "bash -c" runs them in a shell of its own; eval in this one.
    function run_text(t, k,   s0, p0, n0, l0, i0, e0, a0, g0) {
      s0 = S; p0 = P; n0 = N; l0 = last; i0 = piped; e0 = sep; a0 = and_then; g0 = groups
      if (k == "eval") k = (sep == "|" || sep == "&" || piped != "") ? ")" : or_else ? "]" : and_then ? "}" : "="
      gsub(/\002/, "", t)
      open(k, or_else); S = t; P = 1; N = length(t); last = "("; piped = ""; parse(""); shut_to(g0)
      S = s0; P = p0; N = n0; last = l0; piped = i0; sep = e0; and_then = a0
    }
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
        if (shell_here) run_text(body, ")")
      }
    }
    # parse: read commands until <stop> (")" or "`" when inside a substitution) or the end.
    function parse(stop,   seg, word, has, c, c2, k, skip, docs, q, saved, deep, in_case) {
      seg = ""; word = ""; has = 0; skip = 0; docs = ""; saved = shell_here; shell_here = 0
      while (P <= N) {
        c = substr(S, P, 1); c2 = substr(S, P + 1, 1)
        in_case = (c == ")" && ((kind[groups] == "case" && seg US word !~ ("^" US "+esac$")) || seg ~ ("^(" US "(then|else|do|[{!]))*" US "case" US))) # the ) in "case x in a)"
        if (c == stop && !in_case && (c != ")" || !deep)) break
        if (PS && c == "<" && c2 == "#" && (k = index(substr(S, P), "#>"))) { P += k + 1; continue } # a PowerShell comment
        # End of a word.
        if (index(" \t\n;|&()<>", c)) {
          if (has && (c == "<" || c == ">") && word ~ /^[0-9]+$/) { word = ""; has = 0 } # the 2 in 2>
          if (has) {
            if (skip == 2) docs = docs US heredash word
            else if (!skip) {
              if (word ~ /^\002[{][gG][iI][tT],[^{}]*[}]$/) { word = substr(word, 3, length(word) - 3); gsub(/,/, US, word) } # {git,push,origin,main}
              seg = seg US word; if (PS && !quoted && word ~ /[{]$/) { flush(seg); seg = ""; open("]", 0, loop_next) } }
            else if (skip == 3 && seg ~ (US "([^" US "]*/)?(ba|z|da)?sh")) run_text(word, ")")
            word = ""; has = 0; skip = 0; quoted = 0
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
          if (c == "\n" && seg == "" && last ~ /^(&&|[|][|]?)$/) { # the command goes on after the new line
            if (docs != "") heredocs(docs)
            docs = ""; continue
          }
          if (c == "(") deep++; else if (c == ")" && deep && !in_case) deep--
          if (c == "|" && c2 == "&") { P++; c2 = "" } # |& is a pipe
          sep = (c2 == c || substr(S, P - 2, 1) == c) ? c c : c # | or ||, & or &&
          flush(seg); piped = (sep == "|") ? seg : ""; seg = ""; skip = 0
          # In PowerShell a cd inside ( ) stays. In "case x in a)" the ) closes nothing.
          if (PS && (c == "(" || c == ")")) { if (last !~ /^(&&|[|][|])$/) last = c }
          else if (c == "(") { open(")", last == "||"); last = c }
          else if (c == ")") { if (kind[groups] != "case") close_paren(); last = c }
          else {
            if (sep != "&&" && last != "&&" && !(sep == "||" && last == sep)) note(sep == "\n" || sep == ";;" ? ";" : sep)
            if (sep == ";;" && kind[groups] == "case") note("else")
            if (sep != "\n" || last != ")") last = sep # "f()", new line, "{"
          }
          sep = ""
          if (c == "\n") { if (docs != "") heredocs(docs); docs = ""; shell_here = 0 }
          continue
        }
        # A PowerShell block. In "main}else{" the braces end the words, in HEAD@{1} they do not.
        if (PS && ((c == "}" && word !~ /[{]/) || (c == "{" && (!has || tolower(word) ~ /^(else|try|finally|do|process|begin|end|catch|%|[?]|where|where-object|foreach-object)$/)))) {
          if (has && !skip) seg = seg US word
          word = ""; has = 0; skip = 0; quoted = 0
          flush(seg); seg = ""; piped = ""; P++
          if (c == "{") { open("]", 0, loop_next); loop_next = 0 } else if (groups > 0 && kind[groups] == "]") shut()
          last = ";"; continue
        }
        if (c == "#" && !has) { while (P <= N && substr(S, P, 1) != "\n") P++; continue }
        has = 1
        if (PS && c == "`") { if (c2 == "\n") { if (word == "") has = 0 } else word = word c2; P += 2; quoted = 1; continue }
        if (c == "\\" && !PS) {
          if (c2 == "\n") { P += 2; if (word == "") has = 0; continue }
          if (c2 ~ /[A-Za-z0-9._-]/) word = word c c2; else word = word c2 # keeps C:\repo\git.exe whole
          P += 2; continue
        }
        if (c == "@" && (c2 == "\047" || c2 == "\"") && substr(S, P + 2, 1) == "\n") { # a PowerShell here-string
          k = index(substr(S, P + 2), "\n" c2 "@")
          if (k) { word = word substr(S, P + 3, k - 2); P += k + 4; quoted = 1; continue }
        }
        if (c == "$" && c2 == "\047") { P++; continue }
        if (c == "\047") {
          k = index(substr(S, P + 1), "\047")
          if (k) { word = word substr(S, P + 1, k - 1); P += k + 1; quoted = 1; continue }
        }
        if (c == "\"" && closes(P + 1)) {
          quoted = 1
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
        # \002 marks the { of a list like {main,x}: the shell writes that out, but not in quotes, and ${ is a variable.
        if (c == "{" && !PS && word !~ /[$]$/ && c2 !~ /^[ \t\n;|&()]?$/) word = word "\002"
        word = word c; P++; quoted = 0
      }
      if (has) { if (skip == 3 && seg ~ (US "([^" US "]*/)?(ba|z|da)?sh")) run_text(word, ")")
        else if (!skip) { if (word ~ /^\002[{][gG][iI][tT],[^{}]*[}]$/) { word = substr(word, 3, length(word) - 3); gsub(/,/, US, word) }; seg = seg US word } }
      flush(seg); shell_here = saved
    }
    function close_paren(   n) { for (n = groups; n > 0 && kind[n] != ")"; n--); if (n > 0) shut_to(n - 1) }
    # inner: read the commands inside $(...) or `...`, and leave "$()" in the word.
    function inner(q,   l0, i0, g0) {
      if (q == "`" && !index(substr(S, P + 1), "`")) { P++; return "`" }
      l0 = last; i0 = piped; g0 = groups; last = "("; piped = ""
      open(PS ? "=" : ")", 1) # the line goes on even if it failed
      if (q == "`") { P++; parse("`") } else { P += 2; parse(")") }
      P++; shut_to(g0); last = l0; piped = i0
      return "$()"
    }
    # closes: this double quote has an end.
    function closes(i) { while (i <= N) { c9 = substr(S, i, 1); if (c9 == (PS ? "`" : "\\")) i++; else if (c9 == "\"") return 1; i++ } return 0 }
    { US = "\037"; S = unjson($0); gsub(/\002/, "", S); P = 1; N = length(S); parse(""); shut_to(0); for (i = 1; i <= lines; i++) print out[i] }'
}

# In PowerShell a \ is just a letter and ` is the escape; in Bash it's the other way round.
powershell=0
if printf '%s' "$input" | tr -d '\n' | grep -Eq '"tool_name"[[:space:]]*:[[:space:]]*"PowerShell"'; then powershell=1; fi

# cwd from the hook JSON; Windows paths arrive as C:\\Users\\..., so turn \\ into /.
dir="$(printf '%s' "$input" | tr -d '\n' | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g')"
dir="${dir:-.}"
in_new_tree=0 # 1 when $dir stands for a worktree this line adds: its folder isn't there yet
# After "x && cd there; ..." it's in either folder. Each entry: $in_new_tree and the folder.
came_from=("0$dir") # where "cd -" goes, with the same entries as also
line_start=("0$dir") # where the shell was at the last ; or new line
also=()      # the other folders it may be in
if_no_cd=()  # the ones to add if the last cd didn't run
ended=()     # per open block: the folders its branches ended in
folders=()   # what popd goes back to
before=()    # all of that, to go back to at the end of each open subshell
main_vars=() # variables that hold main
# Per repo (its top folder): the branches it may be on by now, the ones to add if the last checkout
# failed, the ones if what stands before a || worked, a branch git doesn't know, and the branch before that checkout. Nothing here yet: it's on the branch git says.
declare -A may_be=() if_failed=() if_worked=() unknown=() previous=()
made_here=" " # branches this line makes
# The branches of the worktrees this line adds: their folders aren't there yet, so git can't say.
new_trees=""

# go_to <folder>: puts that folder, seen from the current one, in $there. When it isn't there, $there is
# the current one, and $there_new says it's most likely a worktree this line adds.
go_to() {
  local to="${1//\\//}"
  # shellcheck disable=SC2088 # the ~ is the text Claude typed
  case "$to" in "~" | "~/"*) to="$HOME${to#\~}" ;; '$HOME'*) to="$HOME${to#\$HOME}" ;; esac
  there_new=0
  if ! there="$(cd "$dir" 2>/dev/null && cd "$to" 2>/dev/null && pwd)"; then
    there="$dir"; if [ -n "$new_trees" ]; then there_new=1; fi
  fi
}

# ask_git <folder> <git command...>: what git says, in $answer. Each question is asked once: nothing changes
# while the guard reads a line, and starting programs is slow on Windows. Never call it in $(...), or it forgets.
declare -A answers=()
ask_git() {
  local IFS=$'\037' key; key="$*"
  if [ -z "${answers[$key]+x}" ]; then answer="$(git -C "$1" "${@:2}" 2>/dev/null)"; answers[$key]="$?:$answer"; fi
  answer="${answers[$key]#*:}"
  return "${answers[$key]%%:*}"
}
top_of() { ask_git "$1" rev-parse --show-toplevel; } # the repo's top folder, in $answer

# branches <repo top>: every branch it may be on, with spaces around each, in $on.
branches() {
  if [ -n "${may_be[$1]:-}" ]; then on="${may_be[$1]}"
  else ask_git "$1" rev-parse --abbrev-ref HEAD; on=" $answer "; fi
}
may_be_main() { [[ "$1" == *" main "* || "$1" == *" master "* ]]; }

# merge <branches>: each one once, or a long line would double them at every checkout. Sets merged.
merge() {
  local word; merged=" "
  # shellcheck disable=SC2086,SC2048 # one word per branch
  for word in $*; do if [[ "$merged" != *" $word "* ]]; then merged+="$word "; fi; done
}
# switched <repo top> <branch>: a checkout. Until a ; or a new line comes, && says that it worked.
switched() {
  local was; branches "$1"; was="$on"
  merge "${if_failed[$1]:-}$was"; if_failed[$1]="$merged"; previous[$1]="$was"; may_be[$1]=" $2 "
  if [ "$or" = 1 ]; then merge "${may_be[$1]}${if_worked[$1]:-$was}"; may_be[$1]="$merged"; fi # "a || b": b doesn't run when a worked
}
# add_also, add_if_no_cd <entries>: each folder once, or a long line would double them at every cd.
# join <words>: puts them in $joined, one after the other. No $(...), because starting processes is slow on Windows.
join() { local IFS=$'\036'; joined="$*"; }
add_also() { local e; for e in "$@"; do join "" "$in_new_tree$dir" "${also[@]}" ""; if [ -n "$e" ] && [[ "$joined" != *$'\036'"$e"$'\036'* ]]; then also+=("$e"); fi; done; }
add_if_no_cd() { local e; for e in "$@"; do join "" "${if_no_cd[@]}" ""; if [ -n "$e" ] && [[ "$joined" != *$'\036'"$e"$'\036'* ]]; then if_no_cd+=("$e"); fi; done; }

# may_be_on_main <folder>: something in the line may have left this repo on main.
may_be_on_main() {
  local top; top_of "$1"; top="$answer"
  if [ -n "$top" ]; then branches "$top"; merge "$on main "; may_be[$top]="$merged"; fi
}
# A ; or a new line: whatever was checked out before it may have failed, and a cd may not have run.
unsure() {
  local top
  add_also "${if_no_cd[@]}"; if_no_cd=()
  for top in "${!if_failed[@]}"; do merge "${may_be[$top]}${if_failed[$top]}"; may_be[$top]="$merged"; done
  if_failed=()
}

is_main() { [ "$1" = main ] || [ "$1" = master ]; }

# check_push <folder> <1 in a worktree this line adds> <words after "push">
check_push() {
  local at="$1" new="$2" top now ref to var all=0 remote=0 skip=0 word
  local -a refs=()
  shift 2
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
  # The main-branch rules only apply in repos that adopted the baseline (DEVOPS.md at the root) or follow Agent Hub (AGENT-HUB.md).
  top_of "$at"; top="$answer"
  [ -n "$top" ] && { [ -f "$top/DEVOPS.md" ] || [ -f "$top/AGENT-HUB.md" ]; } || return 0
  local why="pushing to main. Main only changes through an approved pull request on GitHub."
  [ "$all" = 0 ] || block "$why"
  if [ "$new" = 1 ]; then now="$new_trees"; else branches "$top"; now="$on"; fi
  if [ "${#refs[@]}" = 0 ]; then refs=(HEAD); fi
  for ref in "${refs[@]}"; do
    [ "$ref" != : ] || block "$why" # every branch both sides have
    if [[ "$ref" =~ \$\{[^}]*(main|master)\} ]]; then block "$why"; fi
    if holds_main "$ref"; then block "$why"; fi
    to="${ref##*:}"; to="${to//\\/}"
    # HEAD, @, $(...) and a variable most likely mean the branch we are on.
    case "$to" in
      HEAD | @ | *'$'*)
        if may_be_main "$now"; then
          block "you are on main, or still are if a checkout in this line fails. Switch to your own branch first, or join the checkout and the push with &&. Main only changes through an approved pull request on GitHub."
        fi
        continue ;;
    esac
    to="${to#refs/}"; to="${to#heads/}"
    # shellcheck disable=SC2053 # a pattern like refs/heads/* covers main
    if [[ main == $to || master == $to ]]; then block "$why"; fi
  done
}

# holds_main <word>: it uses a variable that holds main.
holds_main() { local var; for var in "${main_vars[@]}"; do if [[ "$1" =~ \$\{?"$var"([^A-Za-z0-9_]|$) ]]; then return 0; fi; done; return 1; }

# check_checkout <folder> <words after "checkout" or "switch">: remember the branch it leaves the repo on.
check_checkout() {
  local at="$1" top word next="" made="" track=0 files=0 old skip=0
  local -a names=()
  top_of "$1"; top="$answer"; shift
  [ -n "$top" ] || return 0
  while [ $# -gt 0 ]; do
    word="$1"; shift
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    if [ -n "$next" ]; then made="$word"; next=""; continue; fi
    case "$word" in
      --) if [ $# -gt 0 ]; then files=1; fi; break ;;
      -) names+=("@{-1}") ;;
      --orphan=* | --create=* | --force-create=*) made="${word#*=}" ;;
      --or* | --cr* | --force-c*) next=1 ;;
      --track | --track=*) track=1 ;;
      --conflict) skip=1 ;;
      --*) ;;
      -*) # Short flags can share a dash: -qB main, -qBmain.
        case "$word" in *t*) track=1 ;; esac
        if [[ "$word" =~ ^-[^bBcC]*[bBcC](.*)$ ]]; then made="${BASH_REMATCH[1]}"; [ -n "$made" ] || next=1; fi ;;
      *) names+=("$word") ;;
    esac
  done
  if [ -n "$made" ]; then switched "$top" "$made"; made_here+=" $made "; return 0; fi
  # "checkout main notes.md" takes a file from main and stays where it is.
  if [ "$files" = 1 ] || [ "${#names[@]}" != 1 ]; then return 0; fi
  word="${names[0]}"
  if [ "$word" = "@{-1}" ]; then
    old="${previous[$top]:-}"; if [ -z "$old" ]; then ask_git "$top" rev-parse --abbrev-ref "@{-1}"; old="$answer"; fi
    if [ -n "${old// /}" ]; then switched "$top" "$old"; fi
  elif [ "$track" = 1 ]; then switched "$top" "${word#*/}"
  elif holds_main "$word"; then switched "$top" main
  elif is_main "$word" || [[ "$made_here" == *" $word "* ]] || ask_git "$top" show-ref --verify --quiet "refs/heads/$word"; then switched "$top" "$word"
  elif ! ask_git "$at" rev-parse --verify --quiet "$word" && ! ask_git "$at" ls-files --error-unmatch -- "$word"; then
    unknown[$top]=" $word "; if [ "$or" = 1 ]; then branches "$top"; unknown[$top]+="${if_worked[$top]:-$on}"; fi # only on GitHub, or nowhere: if the checkout works, it's on that branch
  fi
}

# check_other <folder> <git command> <its words>: the other commands that can change the branch.
check_other() {
  local at="$1" sub="$2" word next="" moves=0 root=0
  local -a names=()
  shift 2
  for word in "$@"; do
    if [ -n "$next" ]; then next=""; continue; fi
    case "$sub:$word" in
      branch:--mo*) moves=1 ;;
      branch:-u | branch:--set-upstream-to | rebase:--onto | rebase:-[xsXC] | rebase:--exec | rebase:--empty | rebase:--whitespace | rebase:--strategy | rebase:--strategy-option) next=1 ;;
      rebase:--root) root=1 ;;
      branch:-[!-]*) case "$word" in *[uU]*[mM]*) ;; *[mM]*) moves=1 ;; esac ;; # -M can share its dash: -qM. After -u it's a name.
      *:-*) ;;
      *) names+=("$word") ;;
    esac
  done
  local n="${#names[@]}" top
  top_of "$at"; top="$answer"
  if [ "$n" = 0 ] || [ -z "$top" ]; then return 0; fi
  word="${names[-1]}"
  case "$sub" in
    branch)
      # A rename of the branch it's on, or a new branch, which stays where it is.
      if [ "$moves" = 1 ] && [ "$n" = 1 ]; then
        next="${previous[$top]:-}"; switched "$top" "$word"; previous[$top]="$next" # "checkout -" doesn't count a rename
      elif [ "$moves" = 1 ] && is_main "$word"; then may_be_on_main "$at"
      elif [ "$moves" = 0 ]; then made_here+=" ${names[0]} "; fi ;;
    rebase) if [ "$((n + root))" -gt 1 ] && is_main "$word"; then switched "$top" "$word"; fi ;; # rebase <onto> <branch>, or --root <branch>, checks it out
    # These name main and stay where they are.
    push | commit | checkout | switch | worktree | fetch | pull | merge | reset | restore | revert | cherry | cherry-pick | log | diff | show | status | add | rm | mv | tag | config | remote | \
      rev-parse | rev-list | merge-base | ls-remote | ls-tree | ls-files | cat-file | archive | blame | grep | shortlog | describe | name-rev | reflog | clone | bundle | \
      for-each-ref | show-ref | show-branch | range-diff | format-patch | submodule | subtree | init | sparse-checkout | notes | am | apply | lfs | \
      diff-tree | diff-index | update-index | branch*) ;;
    stash) if [ "${names[0]}" = branch ] && is_main "${names[1]:-}"; then may_be_on_main "$at"; fi ;;
    # Anything else that names main (symbolic-ref, bisect, an alias) may switch to it.
    *) for word in "${names[@]}"; do if is_main "${word#refs/heads/}"; then may_be_on_main "$at"; fi; done ;;
  esac
}

# check_worktree <words after "worktree add">: remember the new worktree's branch.
check_worktree() {
  local word next="" made=""
  local -a names=()
  for word in "$@"; do
    case "$next" in branch) made="$word"; next=""; continue ;; skip) next=""; continue ;; esac
    case "$word" in
      -b | -B) next=branch ;;
      --reason) next=skip ;;
      -[bB]*) made="${word:2}" ;;
      -*) ;;
      *) names+=("$word") ;;
    esac
  done
  # With no branch named, git names it after the folder.
  word="${names[0]:-}"; word="${word//\\//}"; word="${word%/}"
  new_trees+=" ${made:-${names[1]:-${word##*/}}} "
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

declare -A aliases=() # git aliases this line makes, with -c or "git config"
alias_depth=0; alias_count=0; alias_lines=0
# note_setting <key=value>: a setting given to one git command, with -c or --config-env.
note_setting() {
  local key="${1%%=*}" value=""
  [[ "$1" != *=* ]] || value="${1#*=}"
  case "${key,,}" in
    core.hookspath) own_hooks "$value" || block "pointing git at another hooks folder skips the safety hooks." ;;
    alias.*) new_alias "${key#*.}" "$value" ;;
  esac
}
own_hooks() { local to="${1//\\//}"; to="${to%/}"; [ "${to##*/}" = .githooks ]; } # the folder every repo here uses
new_alias() { local name="${1,,}"; if [[ "$name" =~ ^[a-z0-9-]+$ ]]; then aliases[$name]="$2"; fi; } # git takes no other names

# check_config <words after "config">: a new alias, or a change of the hooks folder.
check_config() {
  local word reads=0 removes=0 skip=0
  local -a names=()
  for word in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$word" in
      --get* | --list | -l) reads=1 ;;
      --unset* | --remove-section | --rename-section) removes=1 ;;
      -f | --file | --blob | --type | --default | --comment) skip=1 ;;
      -*) ;;
      *) names+=("$word") ;;
    esac
  done
  case "${names[0]:-}" in
    get | list) reads=1 ;;
    set) names=("${names[@]:1}") ;;
    unset | remove-section | rename-section) removes=1; names=("${names[@]:1}") ;;
  esac
  word="${names[0]:-}"; word="${word,,}"
  if [ "$reads" = 1 ]; then return 0; fi
  case "$word" in
    core.hookspath | core)
      if [ "$removes" = 1 ] || { [ "${#names[@]}" -gt 1 ] && ! own_hooks "${names[1]}"; }; then ask="this turns off the safety hooks, or points git at other ones."; fi ;;
    alias.*) if [ "$removes" = 0 ] && [ "${#names[@]}" -gt 1 ]; then new_alias "${word#alias.}" "${names[1]}"; fi ;;
  esac
}

# plain_words <word...>: the ones that aren't options or an option's value, in $plain_words.
plain_words() {
  local word skip=0
  plain_words=()
  for word in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$word" in
      --receive-pack | --exec | -P | --prefix | -m | --message | -b | --branch | --onto | --annotate) skip=1 ;;
      -*) ;;
      *) plain_words+=("$word") ;;
    esac
  done
}

# check_alias <folder> <1 in a worktree this line adds> <git command> <its words>: when that command is an alias,
# check what it stands for.
check_alias() {
  local at="$1" new="$2" name="${3,,}" text line last="" was="$dir" was_new="$in_new_tree"
  local -a parts=()
  shift 3
  [[ "$name" =~ ^[a-z0-9-]+$ ]] && [ "$alias_depth" -lt 5 ] || return 0
  text="${aliases[$name]:-}"; if [ -z "$text" ]; then ask_git "$at" config --get "alias.$name"; text="$answer"; fi
  [ -n "$text" ] || return 0
  alias_count=$((alias_count + 1))
  if [ "$alias_count" -gt 40 ] || [ "${#text}" -gt 5000 ]; then block "this line takes too long to check. Split it into shorter ones."; fi
  alias_depth=$((alias_depth + 1)); dir="$at"; in_new_tree="$new"
  if [[ "$text" != '!'* ]]; then
    read -r -d '' -a parts <<<"${text//[\"\'\\]/}"
    check_git "${parts[@]}" "$@"
  else
    # A shell command, always read as Bash. Git puts what the alias was given after it; a function in it uses $1 or $@.
    local powershell=0 cmd="${text#!}"
    cmd="${cmd//\\/\\\\}"; cmd="${cmd//$'\n'/\\n}"
    local -a lines=()
    mapfile -t lines < <(commands)
    if [[ "$text" != *"()"* ]] && [ "${#lines[@]}" -gt 0 ]; then last="${lines[-1]}"; fi
    alias_lines=$((alias_lines + ${#lines[@]}))
    if [ "$alias_lines" -gt 200 ]; then block "this line takes too long to check. Split it into shorter ones."; fi
    for line in "${lines[@]}"; do
      [[ "$line" == git$'\037'* ]] || continue
      split_words "$line"
      given_words "$((${#words[@]} - 1))" "${words[@]:1}" "$@"
      if [ "$line" = "$last" ]; then given+=("$@"); fi
      check_git "${given[@]}"
    done
  fi
  dir="$was"; in_new_tree="$was_new"
  alias_depth=$((alias_depth - 1))
}

# given_words <how many words> <the words> <what the alias was given>: the words with $1, ${1:-x}, $@ and $* filled in, in $given.
given_words() {
  local word n rest value
  local -a raw=("${@:2:$1}") args=("${@:$(($1 + 2))}")
  given=()
  for word in "${raw[@]}"; do
    case "$word" in '$@' | '$*' | '${@}' | '${*}') given+=("${args[@]}"); continue ;; esac
    if [[ "$word" =~ ^(.*)\$([1-9])(.*)$ ]]; then
      n="${BASH_REMATCH[2]}"; word="${BASH_REMATCH[1]}${args[n - 1]:-}${BASH_REMATCH[3]}"
    elif [[ "$word" =~ ^(.*)\$\{([1-9])(:?-([^}]*))?(.*)\}(.*)$ ]]; then
      n="${BASH_REMATCH[2]}"; value="${args[n - 1]:-${BASH_REMATCH[4]}}"; rest="${BASH_REMATCH[6]}"
      word="${BASH_REMATCH[1]}$value$rest"
    fi
    if [ -n "$word" ]; then given+=("$word"); fi
  done
}

# spread <word...>: the words after the shell has written out a list like {main,x}, in $spread_out.
# \002 stands before the { of each one. A range like {a..c} becomes *, which check_push reads as "any of these".
spread() {
  local word before after list commas
  local limit=$(($# + 500)) mark=$'\002'
  local -a todo=() each=()
  spread_out=()
  for word in "$@"; do
    if [[ "$word" != *"$mark"* ]]; then spread_out+=("$word"); continue; fi
    if [ "${#word}" -gt 5000 ]; then block "this line takes too long to check. Split it into shorter ones."; fi
    todo=("$word")
    while [ "${#todo[@]}" -gt 0 ]; do
      word="${todo[0]}"; todo=("${todo[@]:1}")
      if [[ "$word" != *"$mark"* ]]; then if [ -n "$word" ]; then spread_out+=("$word"); fi; continue; fi
      before="${word%"$mark"*}"; after="${word##*"$mark{"}" # the last one has no other inside it
      list="${after%%\}*}"
      if [[ "$after" != *\}* ]] || [[ "$list" != *,* && "$list" != *..* ]]; then todo=("$before{$after" "${todo[@]}"); continue; fi # no list after all
      after="${after#*\}}"
      if [[ "$list" != *,* ]]; then todo=("$before*$after" "${todo[@]}"); continue; fi
      commas="${list//[^,]/}"
      if [ "$((${#commas} + ${#todo[@]} + ${#spread_out[@]}))" -gt "$limit" ]; then block "this line takes too long to check. Split it into shorter ones."; fi
      each=(); list+=","
      while [ -n "$list" ]; do each+=("$before${list%%,*}$after"); list="${list#*,}"; done
      todo=("${each[@]}" "${todo[@]}")
    done
  done
}
# split_words <line from commands>: its words, in $words. By hand: read would drop empty ones.
split_words() {
  local line="$1"
  words=()
  while [[ "$line" == *$'\037'* ]]; do words+=("${line%%$'\037'*}"); line="${line#*$'\037'}"; done
  words+=("$line")
  if [[ "$1" == *$'\002'* ]]; then
    if [ "${words[0]}" = git ]; then spread "${words[@]}"; words=("${spread_out[@]}"); else words=("${words[@]//$'\002'/}"); fi
  fi
}

check_git() {
  local at="$dir" from="$dir" new="$in_new_tree" sub word flags=" " plain=" "
  # Options that come before the git command, like -C <folder> and -c <key=value>.
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) dir="$at"; go_to "${2:-.}"; dir="$from"; at="$there"; new="$there_new"; shift ;;
      --git-dir | --git-dir=*)
        word="${1#--git-dir}"; word="${word#=}"; if [ -z "$word" ]; then word="${2:-.}"; shift; fi
        word="${word//\\//}"; word="${word%/}"; if [ "${word##*/}" = .git ]; then word="$word/.."; fi
        dir="$at"; go_to "$word"; dir="$from"; at="$there"; new="$there_new" ;;
      -c | --config-env) note_setting "${2:-}"; shift ;;
      --config-env=*) note_setting "${1#--config-env=}" ;;
      --work-tree | --namespace) shift ;;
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
  if [ "$new" = 0 ]; then check_other "$at" "$sub" "$@"; fi
  case "$sub" in
    push) check_push "$at" "$new" "$@" ;;
    # What "git push" runs underneath. With no branch named it sends every one both sides have.
    send-pack | http-push)
      plain_words "$@"
      if [ "${#plain_words[@]}" -gt 1 ]; then check_push "$at" "$new" "$@"; else check_push "$at" "$new" "$@" origin :; fi ;;
    subtree) plain_words "$@" # options can stand anywhere
      if [ "${plain_words[0]:-}" = push ]; then check_push "$at" "$new" origin "${plain_words[-1]}"; fi ;;
    clone)
      while [ $# -gt 0 ]; do
        case "$1" in -c | --config) note_setting "${2:-}" ;; --config=*) note_setting "${1#--config=}" ;; esac
        shift
      done ;;
    config) check_config "$@" ;;
    checkout | switch)
      if [[ "$plain" == *" . "* ]]; then ask="this can throw away uncommitted work or a branch."; fi
      if [ "$new" = 0 ]; then check_checkout "$at" "$@"; fi ;;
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
    worktree) if [ "${1:-}" = add ]; then check_worktree "${@:2}"; fi ;;
    stash) if [[ "$plain" == " drop "* || "$plain" == " clear "* ]]; then ask="this can throw away uncommitted work or a branch."; fi ;;
    # Common commands, which git never takes for an alias. Anything else may be one.
    "" | status | log | diff | show | add | fetch | pull | merge | rebase | remote | tag | rev-parse | rev-list | merge-base | ls-files | ls-remote | ls-tree | mv | rm | \
      init | cherry-pick | revert | grep | blame | show-ref | for-each-ref | symbolic-ref | cat-file | describe | reflog | apply | am | submodule | bisect | gc) ;;
    *) check_alias "$at" "$new" "$sub" "$@" ;;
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
    while [[ "$word" == -i?* ]]; do word="-${word#-i}"; done # -i can share its dash: -iX PUT
    case "$word" in
      -X | --method) next=method ;;
      -X*)
        method="${word#*X}"; method="${method#=}"; [ -n "$method" ] || next=method ;;
      --method=*) method="${word#--method=}" ;;
      -R | --repo | -H | --header | -q | --jq | -t | --template | --hostname | --cache | -p | --preview) next=skip ;;
      -f | -F | --field | --raw-field | --input) next=field ;;
      -f* | -F* | --field=* | --raw-field=* | --input=*) text+="$word "; sends=1 ;;
      -*) ;;
      *) plain+=("$word") ;;
    esac
  done
  local merging="merging a PR. Release PRs into main are merged by the user on GitHub, not by Claude."
  if [ "${plain[0]:-} ${plain[1]:-}" = "pr merge" ]; then ask="$merging"; fi
  [ "${plain[0]:-}" = api ] || return 0
  word="${plain[1]:-}"; word="${word%%\?*}"; word="${word%/}"
  if [ "$word" = graphql ]; then
    if [[ "$text" =~ (mergePullRequest|enablePullRequestAutoMerge|enqueuePullRequest|mergeBranch) ]]; then ask="$merging"; fi
    return 0
  fi
  # Reading (GET) changes nothing. gh sends a POST by itself when there are fields.
  method="$(printf '%s' "$method" | tr '[:lower:]' '[:upper:]')"
  if [ "$method" = GET ] || { [ -z "$method" ] && [ "$sends" = 0 ]; }; then return 0; fi
  if [[ "$word" =~ pulls/[^/]+/(merge|ccr/auto_merge)$ || "$word" =~ repos/[^/]+/[^/]+/merges$ || "$word" =~ git/refs/heads/(main|master)$ ]]; then ask="$merging"; fi
}

# run_git <words after "git">: checked in every folder it may be in.
run_git() {
  local place was="$dir" was_new="$in_new_tree" done_in
  check_git "$@"
  top_of "$dir"; done_in=" $answer$in_new_tree "
  for place in "${also[@]}"; do
    dir="${place:1}"; in_new_tree="${place:0:1}"
    # The same repo gives the same answer, unless -C starts from the folder.
    top_of "$dir"
    if [ "${1:-}" != -C ] && [[ "$done_in" == *" $answer$in_new_tree "* ]]; then continue; fi
    done_in+=" $answer$in_new_tree "
    check_git "$@"
  done
  dir="$was"; in_new_tree="$was_new"
}

# run_cd <1 if it may not run> <cd, pushd, popd...> <its words>
run_cd() {
  local maybe="$1" word to="" last="$dir" place back="$2"
  local -a others=() was=("$in_new_tree$dir" "${also[@]}")
  shift 2
  for word in "$@"; do
    case "$word" in -) to=-; break ;; -Path:* | -LiteralPath:*) to="${word#*:}"; break ;; -*) ;; *) to="$word"; break ;; esac
  done
  if [ "$maybe" = 1 ]; then add_if_no_cd "${was[@]}"; fi
  if [ "$to" = - ] || [[ "$back" == pop* ]] || [ "$back$to" = pushd ]; then
    if [ "$to" != - ]; then # "pushd" with no folder swaps the last two
      if [ "${#folders[@]}" = 0 ]; then return 0; fi
      IFS=$'\036' read -r -a others <<<"${folders[-1]}"; unset 'folders[-1]'
    else others=("${came_from[@]}"); fi
    in_new_tree="${others[0]:0:1}"; dir="${others[0]:1}"; also=(); add_also "${others[@]:1}"
  else
    for place in "${also[@]}"; do
      dir="${place:1}"; go_to "${to:-$HOME}"
      others+=("$there_new$there")
    done
    dir="$last"; go_to "${to:-$HOME}"; dir="$there"; in_new_tree="$there_new"
    also=()
    add_also "${others[@]}"
  fi
  if [ "$or" = 1 ]; then add_also "${was[@]}"; fi # "a || cd there": when a worked it's still here
  if [[ "$back" == push* ]]; then join "${was[@]}"; folders+=("$joined"); fi
  others=(); if [ "$maybe$or" != 00 ]; then others=("${came_from[@]}"); fi # it may not have run
  came_from=("${was[@]}")
  for place in "${others[@]}"; do join "" "${came_from[@]}" ""; if [[ "$joined" != *$'\036'"$place"$'\036'* ]]; then came_from+=("$place"); fi; done
}

# enter, leave: a ( ), $( ), block or { } starts and ends. Inside it, whatever && joined before it did work.
# The line up to here, for "a && b &": the shell runs all of that in the background, so a cd in it doesn't count.
# leave ")" goes back to the folders from before, "]" may still be in them, and so may "}" unless && follows.
# "else" stays in the block, but what stood before it didn't run. "=" changes nothing. A branch that was checked out stays checked out.
enter() {
  local all top
  join "$in_new_tree$dir" "${also[@]}"; all="$joined"
  join "${if_no_cd[@]}"; all+=$'\035'"$joined"
  join "${line_start[@]}"; all+=$'\035'"$joined"$'\035'
  for top in "${folders[@]}"; do all+="$top"$'\034'; done
  all+=$'\035'
  for top in "${!if_failed[@]}"; do all+="$top"$'\036'"${if_failed[$top]}"$'\036'; done
  before+=("$all"); ended[${#before[@]}]=""
  if_no_cd=(); if_failed=(); line_start=("$in_new_tree$dir" "${also[@]}")
}
leave() {
  local -a parts places pending failed others
  local i depth="${#before[@]}"
  [ "${#before[@]}" -gt 0 ] || return 0
  IFS=$'\035' read -r -a parts <<<"${before[-1]}"
  IFS=$'\036' read -r -a places <<<"${parts[0]:-}"
  IFS=$'\036' read -r -a pending <<<"${parts[1]:-}"
  IFS=$'\036' read -r -a failed <<<"${parts[4]:-}"
  case "$1" in
    ")") in_new_tree="${places[0]:0:1}"; dir="${places[0]:1}"; also=(); add_also "${places[@]:1}"; if_no_cd=()
      IFS=$'\034' read -r -a folders <<<"${parts[3]:-}" ;;
    "]") unsure; IFS=$'\036' read -r -a others <<<"${ended[$depth]}"; add_also "${places[@]}" "${others[@]}" ;;
    "}") add_if_no_cd "${places[@]}" ;;
    else) unsure; add_also "${places[@]}"; join "$in_new_tree$dir" "${also[@]}"; ended[$depth]+="$joined"$'\036'; line_start=("$in_new_tree$dir" "${also[@]}"); return 0 ;;
  esac
  add_if_no_cd "${pending[@]}"
  IFS=$'\036' read -r -a line_start <<<"${parts[2]:-}"
  for ((i = 0; i + 1 < ${#failed[@]}; i += 2)); do if_failed[${failed[i]}]="${if_failed[${failed[i]}]:-}${failed[i + 1]}"; done
  unset 'before[-1]'
}

ask=""
if ! found="$(commands)"; then ask="it couldn't read this command, so check it yourself."; fi
maybe=0; or=0; rounds=0; one_round=()
while IFS= read -r line; do
  if [ "$SECONDS" -gt 20 ]; then block "this line takes too long to check. Split it into shorter ones."; fi
  split_words "$line"
  case "${words[0]}" in
    git) run_git "${words[@]:1}" ;;
    gh) check_gh "${words[@]:1}" ;;
    "") ;;
    ";") unknown=(); unsure; line_start=("$in_new_tree$dir" "${also[@]}") ;;
    "|" | failed) unknown=(); unsure ;;
    "&") unknown=(); unsure
      in_new_tree="${line_start[0]:0:1}"; dir="${line_start[0]:1}"; also=(); add_also "${line_start[@]:1}" ;;
    "||") if_worked=(); for top in "${!may_be[@]}"; do if_worked[$top]="${may_be[$top]}"; done
      for top in "${!unknown[@]}"; do if_worked[$top]="${unknown[$top]}"; done
      unknown=(); unsure ;;
    or) or=1; continue ;;
    long) block "this line takes too long to check. Split it into shorter ones." ;;
    again) if [ "$rounds" = 0 ]; then one_round=("${folders[@]}"); fi; rounds=$((rounds + 1)) ;; # popd sees one round
    once) rounds=$((rounds - 1)); if [ "$rounds" = 0 ]; then folders=("${one_round[@]}"); fi ;;
    main-in) main_vars+=("${words[1]}") ;;
    maybe) maybe=1; continue ;;
    "(") enter ;;
    ")" | "]" | "}" | "=" | else) leave "${words[0]}" ;;
    *) run_cd "$maybe" "${words[@]}" ;;
  esac
  maybe=0; or=0
done <<<"$found"

# A block anywhere in the line wins, so asking comes last.
if [ -n "$ask" ]; then ask_json "$ask"; fi
exit 0
