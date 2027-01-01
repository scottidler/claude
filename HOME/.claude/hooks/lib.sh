#!/bin/bash
# lib.sh: shared, quote-aware command parsing for the PreToolUse Bash guards.
#
# Sourced, never run:
#   . "$(dirname "$0")/lib.sh" 2>/dev/null || { echo '{}'; exit 0; }
# It defines functions and one variable and does nothing else, so a guard can
# source it before it has read its payload.
#
# The contract, and the reason every function below is one awk program: a guard
# MATCHES on a masked copy and EXTRACTS values from the original, and no offset
# ever crosses into bash. `grep -b -o` reports BYTE offsets while ${v:off:len}
# counts CHARACTERS, and the two diverge on the first multibyte character in a
# command. awk's index/substr share one index space, so the mask, the match and
# the slice all happen in here. LC_ALL=C is pinned so the answer does not depend
# on the machine's awk or locale (system awk is mawk 1.3.4).
#
# Every masker replaces the spans it neutralizes with a run of \x01 of the SAME
# BYTE LENGTH, so an offset taken on a mask is valid in the original. A newline
# is never masked: line structure is load-bearing for line-oriented callers and
# a newline carries nothing matchable.
#
# The rule the maskers obey, and the one that took three rounds to find: a
# masker may only erase a span the shell will never execute. Heredoc bodies,
# single-quoted data, and comments are inert. Subshell bodies, backtick bodies,
# process-substitution bodies, and the arguments of `bash -c` and `eval` are
# NOT: they are nested statements, so `stmts` yields them as statements of their
# own instead of any masker erasing them.
#
# Two functions are outside the offset-preserving contract on purpose, and both
# say so at their definition:
#   unquote           deletes the quote CHARACTERS and keeps their contents, so
#                     an option gate reads `--ta""gs` as `--tags`. Shorter than
#                     its input, so it is for MATCHING only, never extraction.
#   heredoc_expanded  emits only the heredoc bodies bash EXPANDS (an unquoted
#                     delimiter), for the one guard whose concern is expansion.
#                     Every other caller keeps seeing both kinds masked.
#
# Two more answer a question about position rather than mask anything:
#   cd_path <n>       every `cd` in effect at statement n, in order, because
#                     cd_at returns only the last one and `cd a; cd ..` is not
#                     `cd ..`. A subshell's cd stops at its paren, and a
#                     substitution starts where its own statement does.
#   heredoc_uses      each heredoc's body with what reads it: data, code or
#                     shell. The one reader that must not treat a file being
#                     written the same as a script being run.
#
# Run directly, or via: lib.sh --self-test

IFS= read -r -d '' _LIB_AWK <<'LIBAWK'
BEGIN {
  RS = "\034"
  ORS = ""
  MK = sprintf("%c", 1)
  HDRE = "^<<-?[ \t]*(\"[^\"]*\"|'[^']*'|[A-Za-z_][A-Za-z0-9_-]*)"
  SEPCH = ";&|()<>"
  BCH = " \t\n;&|()"
  # THE WRAPPER TABLES. Words the shell steps over on the way to the verb, so
  # `sudo git push` and `timeout 5 git push` are git commands. To teach every
  # guard a new one, add the word to WRAPPERS here and nowhere else; if it takes
  # an option whose VALUE is a separate token, add that option to OPTVALFLAGS.
  # RESERVED is bash's own grammar rather than a policy choice, so it grows only
  # when bash does. Both are space-delimited for `index(TABLE, " " w " ")`.
  RESERVED = " if then elif else fi do done while until for select case esac time coproc ! "
  WRAPPERS = " command builtin exec sudo env nohup time nice stdbuf timeout xargs "
  OPTVALFLAGS = " -u -n -I -k -s "
  # heredoc_uses: who reads a heredoc body. A verb on none of these lists is a
  # shell, the fail-closed answer.
  HDDATA = " git gh marquee slack jq "
  HDCODE = " node deno bun ruby perl php uv pypy "
}

{ if (NR > 1) buf = buf RS; buf = buf $0 }

# cls[i] is the class of byte i of the scanned text:
#   .  plain, unquoted code          q  a quote character itself
#   S  single-quoted content         c  single-quoted content that is a -c argument
#   D  double-quoted content         E  a backslash-escaped $ (both bytes)
#   H  INERT heredoc span: a quoted-delimiter body, or any terminator line
#   h  EXPANDED heredoc body: an unquoted delimiter, so bash substitutes $VAR
#   #  comment
#   P  command substitution body ($( ), backticks, <( ), >( )), which no masker
#      may erase, because the shell runs it
#
# H and h are one class to every command-position gate (a heredoc body is never
# a command, which is the measured false positive) and two classes to the secret
# guard (an unquoted body IS expanded, so a secret name in it leaks). nd[i] marks
# the delimiter bytes of a nested span, `$(`/`<(`/`>(` and their closing `)`, so
# split_one does not read them as compound-command parens.
function scan(s,   n, i, ch, nx, rest, tok, w, j) {
  n = length(s)
  delete cls
  delete esc
  delete qrm
  delete nd
  delete nsb
  delete nse
  nsn = 0
  npend = 0
  delete hop
  delete hbody
  delete hquo
  hdn = 0
  q = 0
  sqcls = "S"
  i = 1
  while (i <= n) {
    ch = substr(s, i, 1)
    if (q == 1) {
      if (ch == "'") { cls[i] = "q"; q = 0 } else cls[i] = sqcls
      i++
      continue
    }
    if (q == 2) {
      if (ch == "\\") {
        nx = substr(s, i + 1, 1)
        if (nx == "$") { cls[i] = "E"; cls[i + 1] = "E" }
        else { cls[i] = "D"; if (i < n) cls[i + 1] = "D" }
        if (nx == "$" || nx == "`" || nx == "\"" || nx == "\\") qrm[i] = 1
        if (nx == "\n") { qrm[i] = 1; qrm[i + 1] = 1 }
        i += 2
        continue
      }
      if (ch == "\"") { cls[i] = "q"; q = 0; i++; continue }
      if (ch == "`") { i = subspan(s, i, n, "`"); continue }
      if (ch == "$" && substr(s, i + 1, 1) == "(") { i = subspan(s, i, n, ")"); continue }
      cls[i] = "D"
      i++
      continue
    }
    if (ch == "\\") {
      if (substr(s, i + 1, 1) == "$") { cls[i] = "E"; cls[i + 1] = "E" }
      else { cls[i] = "."; if (i < n) cls[i + 1] = "." }
      if (i < n) {
        qrm[i] = 1
        esc[i + 1] = 1
        if (substr(s, i + 1, 1) == "\n") qrm[i + 1] = 1
      }
      i += 2
      continue
    }
    if (ch == "'") { cls[i] = "q"; sqcls = dashc_before(s, i) ? "c" : "S"; q = 1; i++; continue }
    if (ch == "\"") { cls[i] = "q"; q = 2; i++; continue }
    if (ch == "`") { i = subspan(s, i, n, "`"); continue }
    if (ch == "$" && substr(s, i + 1, 1) == "(") { i = subspan(s, i, n, ")"); continue }
    # Process substitution runs its body in a child shell, so it is a nested
    # statement exactly like `$( )`, not a redirection target (audit MF2).
    if ((ch == "<" || ch == ">") && substr(s, i + 1, 1) == "(") { i = subspan(s, i, n, ")"); continue }
    if (ch == "#" && wordstart(s, i)) {
      while (i <= n && substr(s, i, 1) != "\n") { cls[i] = "#"; i++ }
      continue
    }
    if (ch == "<" && substr(s, i, 3) == "<<<") { cls[i] = "."; cls[i+1] = "."; cls[i+2] = "."; i += 3; continue }
    if (ch == "<" && substr(s, i, 2) == "<<") {
      rest = substr(s, i)
      if (match(rest, HDRE)) {
        tok = substr(rest, 1, RLENGTH)
        npend++
        pdash[npend] = (substr(tok, 3, 1) == "-") ? 1 : 0
        w = tok
        sub(/^<<-?[ \t]*/, "", w)
        pquo[npend] = (substr(w, 1, 1) == "\"" || substr(w, 1, 1) == "'") ? 1 : 0
        gsub(/"/, "", w)
        gsub(/'/, "", w)
        pdelim[npend] = w
        hdn++
        pid[npend] = hdn
        hop[hdn] = i
        hquo[hdn] = pquo[npend]
        for (j = i; j < i + RLENGTH; j++) cls[j] = "."
        i += RLENGTH
        continue
      }
      cls[i] = "."
      cls[i + 1] = "."
      i += 2
      continue
    }
    cls[i] = "."
    i++
    if (ch == "\n" && npend > 0) i = eatbodies(s, i, n)
  }
}

# A heredoc body and its terminator line are never statements (otto b428680,
# 2026-09-01: a wrapped commit-message line starting with "bump" was read as a
# command). The newline that ENDS the last terminator is plain, so the command
# on the next line stays a statement of its own.
#
# A body whose delimiter was UNQUOTED gets class h instead of H: bash expands
# $VAR in it, so `cat <<EOF` / `$GH_TOKEN` / `EOF` prints the secret while
# `cat <<'EOF'` prints the six literal characters (audit MF4). A terminator line
# is never expanded, so it is H whichever kind of body it closes.
function eatbodies(s, i, n,   j, line, t, k, isterm, bc) {
  while (npend > 0 && i <= n) {
    j = i
    while (j <= n && substr(s, j, 1) != "\n") j++
    line = substr(s, i, j - i)
    t = line
    if (pdash[1]) sub(/^[ \t]+/, "", t)
    sub(/[ \t]+$/, "", t)
    isterm = (t == pdelim[1])
    bc = (isterm || pquo[1]) ? "H" : "h"
    for (k = i; k < j; k++) cls[k] = bc
    if (!isterm) hbody[pid[1]] = hbody[pid[1]] line "\n"
    if (isterm) {
      for (k = 1; k < npend; k++) { pid[k] = pid[k + 1]; pdelim[k] = pdelim[k + 1]; pdash[k] = pdash[k + 1]; pquo[k] = pquo[k + 1] }
      npend--
    }
    if (j > n) return j
    cls[j] = (npend == 0) ? "." : (pquo[1] ? "H" : "h")
    i = j + 1
  }
  return i
}

function subspan(s, start, n, kind,   i, depth, ch, qq, bs) {
  if (kind == ")") {
    cls[start] = "."
    cls[start + 1] = "."
    nd[start] = 1
    nd[start + 1] = 1
    i = start + 2
    bs = i
    depth = 1
    qq = 0
    while (i <= n) {
      ch = substr(s, i, 1)
      if (ch == "\\") { cls[i] = "P"; if (i < n) cls[i + 1] = "P"; i += 2; continue }
      if (qq == 1) { if (ch == "'") qq = 0; cls[i] = "P"; i++; continue }
      if (qq == 2) { if (ch == "\"") qq = 0; cls[i] = "P"; i++; continue }
      if (ch == "'") { qq = 1; cls[i] = "P"; i++; continue }
      if (ch == "\"") { qq = 2; cls[i] = "P"; i++; continue }
      if (ch == "(") depth++
      if (ch == ")") {
        depth--
        if (depth == 0) { cls[i] = "."; nd[i] = 1; record_sub(bs, i - 1); return i + 1 }
      }
      cls[i] = "P"
      i++
    }
    record_sub(bs, n)
    return n + 1
  }
  cls[start] = "."
  i = start + 1
  bs = i
  while (i <= n) {
    ch = substr(s, i, 1)
    if (ch == "\\") { cls[i] = "P"; if (i < n) cls[i + 1] = "P"; i += 2; continue }
    if (ch == "`") { cls[i] = "."; record_sub(bs, i - 1); return i + 1 }
    cls[i] = "P"
    i++
  }
  record_sub(bs, n)
  return n + 1
}

function record_sub(a, b) {
  if (b < a) return
  nsn++
  nsb[nsn] = a
  nse[nsn] = b
}

function wordstart(s, i,   p) {
  if (i == 1) return 1
  p = substr(s, i - 1, 1)
  return (p == " " || p == "\t" || p == "\n" || p == ";" || p == "&" || p == "|" || p == "(")
}

# `-c` is also spelled inside a combined short-flag cluster: `bash -lc 'x'`,
# `sh -xc 'x'` (audit MF3). Same test as find_dashc's, so the class map and the
# nested-statement yield agree about what a -c argument is.
function is_dashc(w) { return (w ~ /^-[A-Za-z]*c[A-Za-z]*$/) }

function dashc_before(s, i,   j, e) {
  j = i - 1
  while (j >= 1 && (substr(s, j, 1) == " " || substr(s, j, 1) == "\t")) j--
  e = j
  while (j >= 1 && substr(s, j, 1) != " " && substr(s, j, 1) != "\t") j--
  return is_dashc(substr(s, j + 1, e - j))
}

# A span no gate may read as a command: an inert heredoc, an expanded heredoc
# body, a comment, or a command-substitution body (which arrives as a nested
# statement of its own instead).
function skipcls(c) { return (c == "H" || c == "h" || c == "#" || c == "P") }

function masked(s, set,   n, i, out, c) {
  n = length(s)
  out = ""
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    out = out ((c != "\n" && index(set, cls[i]) > 0) ? MK : c)
  }
  return out
}

# tb[k]/te[k] are the byte bounds of token k; tsep[k] says a metacharacter (not
# just whitespace) came before it, so `-m ;` has no value token.
#
# Two readings of the same bytes. SPLIT (joined=0) cuts at every unquoted
# metacharacter and blank, escaped or not, and at the `$(`/`<(`/`)` delimiters
# of a substitution, so the literal text beside a substitution or an escape is a
# token of its own: `git $(true)checkout -b x` still shows `checkout`. Every
# gate matches on this reading; it over-splits, and over-splitting is the
# fail-closed direction. JOINED (joined=1) keeps an escaped byte (esc) and the
# delimiters (nd) inside the word, as bash does, so `My\ Tools` and `a/$(x)/b`
# are one word each. Only `words` (DELETE-REF's path resolution) and the second
# half of cmdword_ok read it. Joining for every mode was 74913d8's regression:
# `git $(true)checkout -b fix/x`, `gh $(true)api -X DELETE ...`, and
# `rm -v x\>y ~/.local/bin/slack` (whose `x\` a guard's redirect-strip sed left
# escaping the next blank) went from deny to allow. `in nd`, never `nd[i]`,
# which would create the key that boundary_at tests for.
function tokenize(s, joined,   n, i, c, brk) {
  delete tb
  delete te
  delete tsep
  tn = 0
  n = length(s)
  i = 1
  brk = 0
  while (i <= n) {
    c = substr(s, i, 1)
    if (cls[i] == "." && !(joined && esc[i]) && (c == " " || c == "\t")) { i++; continue }
    if (cls[i] == "." && !(joined && (esc[i] || (i in nd))) && (c == "\n" || index(SEPCH, c) > 0)) { brk = 1; i++; continue }
    tn++
    tb[tn] = i
    tsep[tn] = brk
    brk = 0
    while (i <= n) {
      c = substr(s, i, 1)
      if (cls[i] == "." && !(joined && (esc[i] || (i in nd))) && (c == " " || c == "\t" || c == "\n" || index(SEPCH, c) > 0)) break
      i++
    }
    te[tn] = i - 1
  }
}

function toktext(s, k) { return substr(s, tb[k], te[k] - tb[k] + 1) }

# The statement's arguments, one per line, quote characters dropped, so a gate
# can ask about an argument's ROLE instead of matching a substring: which
# operand is the tag NAME, whether every operand is a literal path, which token
# follows `checkout -b`. Splitting on UNQUOTED whitespace is what keeps a quoted
# path holding a space (or a whole `-m` message) as ONE argument.
#
# The CALLER chooses the input, which is the match-on-the-mask/extract-from-the-
# original contract with the decision left where it belongs: feed the ORIGINAL
# when a `$` or a backtick has to survive to be refused, feed a MASKED copy when
# a word inside a message-flag value must not be read as a name.
#
# Backslashes go through quote removal too, the way bash reads the word: outside
# quotes `\x` is x, inside double quotes only `\\ \" \$ \``, and `\<newline>`
# vanishes. Every other mode keeps tokword's backslash-preserving text, which the
# verb and flag gates match against. `args` emits the SPLIT reading and `words`
# the JOINED one (see tokenize), so `My\ Tools` is two args and one word.
function args_out(s,   k) {
  for (k = 1; k <= tn; k++) printf "%s\n", argword(s, k)
}

function argword(s, k,   i, out) {
  out = ""
  for (i = tb[k]; i <= te[k]; i++) if (cls[i] != "q" && !qrm[i]) out = out substr(s, i, 1)
  return out
}

# The shell WORD a token expands to as far as quoting goes: the quote characters
# themselves drop out, so `--title="a b"` yields --title=a b and a value read
# back from `'x'"y"` is xy.
function tokword(s, k,   i, out) {
  out = ""
  for (i = tb[k]; i <= te[k]; i++) if (cls[i] != "q") out = out substr(s, i, 1)
  return out
}

function is_optflag(w) {
  return (w == "-m" || w == "--message" || w == "-F" || w == "--file" \
       || w == "--reuse-message" || w == "--reedit-message")
}

function optarg_eq(w,   f, i) {
  split("--message --file --reuse-message --reedit-message", f, " ")
  for (i = 1; i <= 4; i++) if (substr(w, 1, length(f[i]) + 1) == f[i] "=") return length(f[i]) + 1
  return 0
}

# `git tag -a v1 -m "added --force"` is a tag annotation that MENTIONS a flag,
# not a command that uses one. -C is deliberately absent from the flag set:
# git overloads it as `git -C <dir>`, `git commit -C <commit>` and
# `git switch -C <branch>`, and masking its value would hide a branch name.
function mask_optarg_text(s,   k, w, i, j, out, n, c) {
  delete om
  for (k = 1; k <= tn; k++) {
    if (skipcls(cls[tb[k]])) continue
    w = tokword(s, k)
    if (is_optflag(w)) {
      if (k < tn && !tsep[k + 1]) for (i = tb[k + 1]; i <= te[k + 1]; i++) om[i] = 1
      continue
    }
    if (optarg_eq(w) == 0) continue
    for (j = tb[k]; j <= te[k]; j++) if (substr(s, j, 1) == "=" && cls[j] != "q") break
    for (i = j + 1; i <= te[k]; i++) om[i] = 1
  }
  n = length(s)
  out = ""
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    out = out ((c != "\n" && cls[i] != "q" && (i in om)) ? MK : c)
  }
  return out
}

function flag_value(s, lng, shrt,   k, w, e) {
  for (k = 1; k <= tn; k++) {
    if (skipcls(cls[tb[k]])) continue
    w = tokword(s, k)
    if ((lng != "" && w == lng) || (shrt != "" && w == shrt)) {
      if (k < tn && !tsep[k + 1]) return tokword(s, k + 1)
      return ""
    }
    if (lng != "") { e = length(lng) + 1; if (substr(w, 1, e) == lng "=") return substr(w, e + 1) }
    if (shrt != "") { e = length(shrt) + 1; if (substr(w, 1, e) == shrt "=") return substr(w, e + 1) }
  }
  return ""
}

function cd_last(s,   k, r) {
  r = ""
  for (k = 1; k < tn; k++) {
    if (cls[tb[k]] != ".") continue
    if (k > 1 && !tsep[k]) continue
    if (tokword(s, k) != "cd") continue
    if (tsep[k + 1]) continue
    r = tokword(s, k + 1)
  }
  return r
}

function stmt_start(k,   j) {
  j = k
  while (j > 1 && !tsep[j]) j--
  return j
}

# The token index of the VERB, found by stepping over what the shell steps over:
# env assignments, reserved words, and wrapper commands with their own options.
# This is a structural walk over the token map and not a regex over the raw
# statement prefix, because a prefix regex is what let `{ git reset --hard; }`,
# `timeout 5 git push --tags`, `then git push --tags` and `\git tag -d v1` past
# every gate in the tree (audit MF1/S1, 2026-09-14). Returns 0 when the
# statement has no verb (`fi`, `for x in 1`, a bare wrapper).
function cmdword_index(s, start,   k, raw, w, o) {
  k = start
  while (k <= tn) {
    raw = tokword(s, k)
    if (raw ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { k++; continue }
    w = verbword(raw)
    if (w == "for" || w == "select") {
      k++
      if (k <= tn) k++
      if (k <= tn && tokword(s, k) == "in") k++
      continue
    }
    if (index(RESERVED, " " w " ") > 0) { k++; continue }
    if (index(WRAPPERS, " " w " ") > 0) {
      k++
      while (k <= tn) {
        o = tokword(s, k)
        if (substr(o, 1, 1) != "-" || o == "-") break
        k++
        if (index(OPTVALFLAGS, " " o " ") > 0 && k <= tn) k++
      }
      if (w == "timeout" && k <= tn && tokword(s, k) ~ /^[0-9]+([.][0-9]+)?[smhd]?$/) k++
      continue
    }
    return k
  }
  return 0
}

# The word a token names as a command: quote characters are already gone
# (tokword drops them, so `"git"` and `g""it` are both git), then a quoting
# backslash and a path prefix come off.
function verbword(raw,   w) {
  w = raw
  sub(/^\\/, "", w)
  sub(/^.*\//, "", w)
  return w
}

function first_word(s, k,   ci) {
  ci = cmdword_index(s, stmt_start(k))
  if (ci == 0) return ""
  return verbword(tokword(s, ci))
}

# The argument of `bash -c` is a nested statement, not data: the child shell
# runs it. Neutralize the span in the enclosing statement and queue the body.
function find_dashc(s,   k, w, i) {
  delete dcm
  for (k = 1; k < tn; k++) {
    if (skipcls(cls[tb[k]])) continue
    if (!is_dashc(tokword(s, k))) continue
    if (tsep[k + 1]) continue
    w = first_word(s, k)
    if (w != "bash" && w != "sh" && w != "zsh") continue
    for (i = tb[k + 1]; i <= te[k + 1]; i++) if (cls[i] != "q") dcm[i] = 1
    wn++
    wq[wn] = tokword(s, k + 1)
    wqp[wn] = tb[k + 1]
  }
}

# `eval <rest>` hands its argument to THIS shell as code, so the argument is a
# nested statement for the same reason a `bash -c` body is. The quote characters
# come off because the shell removes them before it parses what is left, which
# is what makes `eval "git push origin --tags"` and the unquoted
# `eval git push origin --tags` the same command (audit MF1).
function find_eval(s,   k, i, b, e, body) {
  for (k = 1; k < tn; k++) {
    if (skipcls(cls[tb[k]])) continue
    if (tokword(s, k) != "eval") continue
    if (tsep[k + 1]) continue
    if (cmdword_index(s, stmt_start(k)) != k) continue
    b = tb[k + 1]
    e = eval_end(s, b)
    body = ""
    for (i = b; i <= e; i++) {
      if (cls[i] == "q") continue
      dcm[i] = 1
      body = body substr(s, i, 1)
    }
    if (body ~ /^[ \t\n]*$/) continue
    wn++
    wq[wn] = body
    wqp[wn] = b
  }
}

function eval_end(s, from,   i, n) {
  n = length(s)
  i = from
  while (i <= n) {
    if (boundary_at(s, i)) return i - 1
    i++
  }
  return n
}

# `(` `)` `{` `}` open and close compound commands whose contents the shell
# RUNS, so they end a statement the same way `;` does. Two exclusions keep that
# from eating things that only look like them: a paren belonging to `$(`, `<(`
# or `>(` is marked in nd[] by subspan, and a brace counts only when it is its
# own word, which is bash's own rule and what leaves `${x:---tags}` and
# `xargs -I {}` whole.
function boundary_at(s, i,   c, p, x) {
  if (cls[i] != ".") return 0
  c = substr(s, i, 1)
  if (c == ";" || c == "\n" || c == "&" || c == "|") return 1
  if (c == "(" || c == ")") return ((i in nd) ? 0 : 1)
  if (c != "{" && c != "}") return 0
  p = (i == 1) ? " " : substr(s, i - 1, 1)
  x = (i == length(s)) ? " " : substr(s, i + 1, 1)
  return (index(BCH, p) > 0 && index(BCH, x) > 0)
}

function emit_piece(s, a, b,   i, c, out, bare) {
  if (b < a) return
  out = ""
  bare = ""
  for (i = a; i <= b; i++) {
    c = substr(s, i, 1)
    if (c != "\n" && (cls[i] == "P" || cls[i] == "H" || cls[i] == "h" || (i in dcm))) c = MK
    out = out c
    if (c != MK) bare = bare c
  }
  sub(/^[ \t\n]+/, "", out)
  sub(/[ \t\n]+$/, "", out)
  gsub(/[ \t\n]/, "", bare)
  if (out == "" || bare == "") return
  sn++
  st[sn] = out
  sq[sn] = curq
  sg[sn] = grp
  pa[sn] = a
  pb[sn] = b
  pipe[sn] = (substr(s, b + 1, 1) == "|" && substr(s, b + 2, 1) != "|")
}

function split_one(s,   n, i, c, a, k, w0) {
  grp = ""
  w0 = wn
  scan(s)
  tokenize(s, 0)
  find_dashc(s)
  find_eval(s)
  for (k = 1; k <= nsn; k++) { wn++; wq[wn] = substr(s, nsb[k], nse[k] - nsb[k] + 1); wqp[wn] = nsb[k] }
  n = length(s)
  a = 1
  i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (boundary_at(s, i)) {
      if ((c == "&" || c == "|") && substr(s, i + 1, 1) == c) {
        emit_piece(s, a, i - 1)
        a = i + 2
        i += 2
        continue
      }
      emit_piece(s, a, i - 1)
      if (c == "(") { gn++; grp = grp "/" gn }
      if (c == ")") sub(/\/[0-9]+$/, "", grp)
      a = i + 1
      i++
      continue
    }
    i++
  }
  emit_piece(s, a, n)
  for (k = w0 + 1; k <= wn; k++) wqs[k] = piece_at(wqp[k])
  for (k = 1; k <= hdn; k++) {
    un++
    us[un] = piece_at(hop[k])
    ub[un] = hbody[k]
    uq[un] = hquo[k]
  }
}

# The statement of the item being split that holds byte p, or 0.
function piece_at(p,   k) {
  for (k = sn; k >= 1 && sq[k] == curq; k--) if (pa[k] <= p && p <= pb[k]) return k
  return 0
}

# The directory a statement moves to: "" when it is no cd, "~" for a bare cd,
# "-" when the new directory cannot be read off the text.
function cd_word(k,   s, c, w) {
  s = st[k]
  scan(s)
  tokenize(s, 1)
  c = cmdword_index(s, 1)
  if (c == 0) return ""
  w = verbword(tokword(s, c))
  if (w == "pushd" || w == "popd") return "-"
  if (w != "cd") return ""
  for (c++; c <= tn && !tsep[c]; c++) {
    w = argword(s, c)
    if (w == "-P" || w == "-L" || w == "-e" || w == "--") continue
    return w
  }
  return "~"
}

function cds_before(n,   k, t, out) {
  if (n < 1) return "-\n"
  out = (sq[n] == 1) ? "" : cds_before(wqs[sq[n]])
  for (k = 1; k < n; k++) {
    if (sq[k] != sq[n]) continue
    if (index(sg[n] "/", sg[k] "/") != 1) continue
    t = cd_word(k)
    if (t != "") out = out t "\n"
  }
  return out
}

# What the shell does with text handed to statement k on stdin. UT is set to the
# file when the text is only written to one.
function hd_use(k,   s, c, v, i, n) {
  if (k < 1) return "shell"
  s = st[k]
  scan(s)
  tokenize(s, 1)
  c = cmdword_index(s, 1)
  if (c == 0) return "shell"
  v = verbword(tokword(s, c))
  if (v == "cat" || v == "tee") {
    n = length(s)
    if (v == "cat") for (i = 1; i <= n; i++) {
      if (cls[i] != "." || substr(s, i, 1) != ">") continue
      if (substr(s, i + 1, 1) == ">" || substr(s, i + 1, 1) == "|") i++
      if (substr(s, i + 1, 1) == "&" || substr(s, i + 1, 1) == "(") continue
      for (c = 1; c <= tn; c++) if (tb[c] > i) { UT = argword(s, c); return "data" }
    }
    if (v == "tee") for (c++; c <= tn && !tsep[c]; c++) if (substr(tokword(s, c), 1, 1) != "-") { UT = argword(s, c); break }
    if (pipe[k]) return hd_use((sq[k + 1] == sq[k]) ? k + 1 : 0)
    if (sq[k] != 1) return hd_use(wqs[sq[k]])
    return "data"
  }
  if (index(HDDATA, " " v " ") > 0) return "data"
  if (v ~ /^python/ || index(HDCODE, " " v " ") > 0) return "code"
  return "shell"
}

# Statements in emission order: every top-level statement first, then the nested
# ones they yielded, breadth first. Nested bodies shrink strictly, so this ends.
function build_stmts(s,   qi) {
  delete st
  delete wq
  sn = 0
  un = 0
  wn = 1
  wq[1] = s
  qi = 1
  while (qi <= wn) {
    curq = qi
    split_one(wq[qi])
    qi++
  }
}

# The verb under EITHER reading. SPLIT alone reads `x=$(true) git push --tags`
# as the verb `true` (the substitution body is a token of its own); JOINED alone
# reads `sudo -u root\ git push` as the verb `push`, where SPLIT, like 9c456c4,
# sees git. A gate asks "could this be X", so a yes from either is a yes.
function cmdword_ok(s, word) {
  scan(s)
  return (cmdword_in(s, word, 0) || cmdword_in(s, word, 1))
}

function cmdword_in(s, word, joined,   k) {
  tokenize(s, joined)
  k = cmdword_index(s, 1)
  if (k == 0) return 0
  return (verbword(tokword(s, k)) == word)
}

# Quote REMOVAL, not quote masking, and the difference is the whole point: the
# shell hands git `--tags` for every one of `--tags`, `"--tags"`, `--ta""gs` and
# `-"-tags"`, so an option gate has to see them all the same way. Masking the
# span instead would erase the flag and turn `git push origin "--tags"` into an
# allow, which is the round-1 finding the Data Model's "option detection never
# masks quotes" rule exists for. Heredoc, comment and command-substitution
# contents keep their own classes, so nothing inside them is touched.
# NOT length preserving: no offset taken on this output is valid in the original.
function unquote_text(s,   n, i, out) {
  n = length(s)
  out = ""
  for (i = 1; i <= n; i++) if (cls[i] != "q") out = out substr(s, i, 1)
  return out
}

# Only the heredoc bodies bash EXPANDS, line structure preserved. The secret
# guard's input, and the one place the h/H split is visible outside this file.
function heredoc_expanded_text(s,   n, i, c, out) {
  n = length(s)
  out = ""
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (cls[i] == "h") out = out c
    else if (c == "\n") out = out c
  }
  return out
}

END {
  if (mode == "heredoc") { scan(buf); printf "%s", masked(buf, "Hh"); exit 0 }
  if (mode == "unquote") { scan(buf); printf "%s", unquote_text(buf); exit 0 }
  if (mode == "hdexpand") { scan(buf); printf "%s", heredoc_expanded_text(buf); exit 0 }
  if (mode == "squote")  { scan(buf); printf "%s", masked(buf, "SE"); exit 0 }
  if (mode == "dquote")  { scan(buf); printf "%s", masked(buf, "D"); exit 0 }
  if (mode == "comment") { scan(buf); printf "%s", masked(buf, "#"); exit 0 }
  if (mode == "optarg")  { scan(buf); tokenize(buf, 0); printf "%s", mask_optarg_text(buf); exit 0 }
  if (mode == "cmdword") { exit (cmdword_ok(buf, a1) ? 0 : 1) }
  if (mode == "args" || mode == "words") {
    scan(buf)
    tokenize(buf, mode == "words")
    args_out(buf)
    exit 0
  }
  if (mode == "flagvalue") {
    scan(buf)
    tokenize(buf, 0)
    v = flag_value(buf, a1, a2)
    if (v != "") printf "%s\n", v
    exit 0
  }
  if (mode == "cdtarget") {
    scan(buf)
    tokenize(buf, 0)
    v = cd_last(buf)
    if (v != "") printf "%s\n", v
    exit 0
  }
  if (mode == "cdat") {
    build_stmts(buf)
    v = ""
    for (k = 1; k < a1 + 0 && k <= sn; k++) {
      scan(st[k])
      tokenize(st[k], 0)
      t = cd_last(st[k])
      if (t != "") v = t
    }
    if (v != "") printf "%s\n", v
    exit 0
  }
  if (mode == "cdpath") {
    build_stmts(buf)
    printf "%s", cds_before(a1 + 0)
    exit 0
  }
  if (mode == "hduses") {
    build_stmts(buf)
    for (k = 1; k <= un; k++) {
      UT = ""
      v = hd_use(us[k])
      # an unquoted body runs its own substitutions, whoever reads it
      if (!uq[k] && (index(ub[k], "$(") > 0 || index(ub[k], "`") > 0)) v = "shell"
      printf "%s%c%s%c%s%c", v, 0, UT, 0, ub[k], 0
    }
    exit 0
  }
  if (mode == "stmts") {
    build_stmts(buf)
    for (k = 1; k <= sn; k++) printf "%s%c", st[k], 0
    exit 0
  }
  exit 2
}
LIBAWK

_lib_run() { LC_ALL=C awk -v mode="$1" -v a1="${2-}" -v a2="${3-}" -- "$_LIB_AWK"; }

mask_heredoc() { _lib_run heredoc; }
mask_squote()  { _lib_run squote; }
mask_dquote()  { _lib_run dquote; }
mask_comment() { _lib_run comment; }
mask_optarg()  { _lib_run optarg; }

unquote()           { _lib_run unquote; }
heredoc_expanded()  { _lib_run hdexpand; }

stmts()        { _lib_run stmts; }
args()         { _lib_run args; }
words()        { _lib_run words; }
flag_value()   { _lib_run flagvalue "${1-}" "${2-}"; }
cd_target()    { _lib_run cdtarget; }
cd_at()        { _lib_run cdat "${1-}"; }
cd_path()      { _lib_run cdpath "${1-}"; }
heredoc_uses() { _lib_run hduses; }
cmdword_is()   { _lib_run cmdword "${1-}"; }

if [ "${BASH_SOURCE[0]}" = "$0" ] && [ "${1:-}" = "--self-test" ]; then
  exec bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib-test.sh"
fi
