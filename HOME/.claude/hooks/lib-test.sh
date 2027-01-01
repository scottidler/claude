#!/bin/bash
# lib-test.sh: fixture matrix for lib.sh.
#
# Every function gets a positive and a negative case, and every masker also gets
# a byte-length assertion: a mask whose output is a different length than its
# input silently invalidates every offset a caller takes on it.
#
# Masked bytes are rendered as '@' so the expectations read as text, so no
# fixture may contain a literal '@'. Expected masks are built with mk(), which
# emits one '@' per byte of the span that is supposed to disappear, rather than
# a hand-counted run.
#
# Run directly, or via: lib.sh --self-test
set -u
export LC_ALL=C
. "$(cd "$(dirname "$0")" && pwd)/lib.sh"

pass=0
fail=0

eq() { # eq <label> <expected> <actual>
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    printf 'PASS  %s\n' "$1"
  else
    fail=$((fail + 1))
    printf 'FAIL  %s\n      want [%s]\n      got  [%s]\n' "$1" "$2" "$3"
  fi
}

vis() { sed -e 's/\x01/@/g'; }
mk() { printf '%s' "$1" | sed -e 's/./@/g'; }

case_mask() { # case_mask <masker> <label> <input> <expected>
  local f="$1" label="$2" in="$3" want="$4" nin nout
  eq "$label" "$want" "$(printf '%s' "$in" | "$f" | vis)"
  nin=$(printf '%s' "$in" | wc -c)
  nout=$(printf '%s' "$in" | "$f" | wc -c)
  eq "$label [byte length preserved]" "$nin" "$nout"
}

case_h() { case_mask mask_heredoc "$@"; }
case_s() { case_mask mask_squote "$@"; }
case_d() { case_mask mask_dquote "$@"; }
case_c() { case_mask mask_comment "$@"; }
case_o() { case_mask mask_optarg "$@"; }

case_stmts() { # case_stmts <label> <input> <expected, statements joined by |>
  eq "$1" "$3" "$(printf '%s' "$2" | stmts | tr '\0' '|' | sed -e 's/|$//' | vis)"
}

case_flag() { # case_flag <label> <input> <long> <short> <expected>
  eq "$1" "$5" "$(printf '%s' "$2" | flag_value "$3" "$4")"
}

case_cmdword() { # case_cmdword <label> <input> <word> <expected rc>
  local rc=0
  printf '%s' "$2" | cmdword_is "$3" || rc=1
  eq "$1" "$4" "$rc"
}

case_cd() { # case_cd <label> <input> <expected>
  eq "$1" "$3" "$(printf '%s' "$2" | cd_target)"
}

case_cdat() { # case_cdat <label> <input> <n> <expected>
  eq "$1" "$4" "$(printf '%s' "$2" | cd_at "$3")"
}

case_args() { # case_args <label> <input> <expected, arguments joined by |>
  eq "$1" "$3" "$(printf '%s' "$2" | args | tr '\n' '|' | sed -e 's/|$//' | vis)"
}

case_words() { # case_words <label> <input> <expected, words joined by |>
  eq "$1" "$3" "$(printf '%s' "$2" | words | tr '\n' '|' | sed -e 's/|$//' | vis)"
}

case_unquote() { # case_unquote <label> <input> <expected>
  eq "$1" "$3" "$(printf '%s' "$2" | unquote | vis)"
}

case_hdx() { # case_hdx <label> <input> <expected>
  eq "$1" "$3" "$(printf '%s' "$2" | heredoc_expanded | vis)"
}

SQ=\'
DQ='"'
TAGS="--ta""gs"
SECRET="SOME_""TOKEN"

echo "=== mask_heredoc ==="
case_h 'a quoted opener is not a heredoc, and the next line survives (problem 2a)' \
  "$(printf 'echo "<<EOF"\ngit push %s' "$TAGS")" \
  "$(printf 'echo "<<EOF"\ngit push %s' "$TAGS")"
case_h 'body and terminator masked, opener line kept, next command kept' \
  "$(printf 'cat > x.md <<EOF\nbump the manifest\nEOF\ngit status')" \
  "$(printf 'cat > x.md <<EOF\n%s\n%s\ngit status' "$(mk 'bump the manifest')" "$(mk 'EOF')")"
case_h 'an indented terminator closes a <<- heredoc' \
  "$(printf 'cat <<-EOF\n\tbody\n\tEOF\ngit status')" \
  "$(printf 'cat <<-EOF\n%s\n%s\ngit status' "$(mk "$(printf '\tbody')")" "$(mk "$(printf '\tEOF')")")"
case_h 'two openers on one line are consumed in order' \
  "$(printf 'cat <<A <<B\none\nA\ntwo\nB\ngit status')" \
  "$(printf 'cat <<A <<B\n%s\n%s\n%s\n%s\ngit status' "$(mk one)" "$(mk A)" "$(mk two)" "$(mk B)")"
case_h 'a quoted delimiter still opens a heredoc' \
  "$(printf 'cat <<%sEOF%s\nbody\nEOF\nls' "$SQ" "$SQ")" \
  "$(printf 'cat <<%sEOF%s\n%s\n%s\nls' "$SQ" "$SQ" "$(mk body)" "$(mk EOF)")"
case_h 'a herestring is not a heredoc' \
  "$(printf 'grep -q foo <<< "$body"\ngit status')" \
  "$(printf 'grep -q foo <<< "$body"\ngit status')"
case_h 'a command with no heredoc is untouched' 'git status' 'git status'
case_h 'byte length survives a composite input' \
  "$(printf 'cat <<EOF # c\n%sbody%s\nEOF\necho "x" %s' "$SQ" "$SQ" "$TAGS")" \
  "$(printf 'cat <<EOF # c\n%s\n%s\necho "x" %s' "$(mk "${SQ}body${SQ}")" "$(mk EOF)" "$TAGS")"

echo "=== mask_squote ==="
case_s 'a single-quoted span is masked and the bare word beside it survives' \
  "echo ${SQ}the manifest${SQ} && manifest -l y" \
  "echo ${SQ}$(mk 'the manifest')${SQ} && manifest -l y"
case_s 'a -c argument is a nested statement, never masked data' \
  "bash -c ${SQ}echo hi${SQ}" \
  "bash -c ${SQ}echo hi${SQ}"
case_s 'a backslash-escaped dollar is masked, both bytes' \
  "echo \\\$$SECRET" \
  "echo $(mk '\$')$SECRET"
case_s 'double-quoted content is not squote business' \
  'echo "the manifest"' \
  'echo "the manifest"'
case_s 'a command with no single quotes is untouched' 'git status' 'git status'

echo "=== mask_dquote ==="
case_d 'a double-quoted word is neutralized for the bare-word gates' \
  'echo "manifest"' \
  "echo \"$(mk manifest)\""
case_d 'the same word bare stays visible' 'manifest -l x' 'manifest -l x'
case_d 'single-quoted content is not dquote business' \
  "echo ${SQ}manifest${SQ}" \
  "echo ${SQ}manifest${SQ}"
case_d 'a command substitution inside double quotes is executed, so it survives' \
  'echo "$(manifest -l x)"' \
  'echo "$(manifest -l x)"'
case_d 'a quoted flag IS a flag, which is why option gates skip this masker' \
  "git push origin \"$TAGS\"" \
  "git push origin \"$(mk "$TAGS")\""

echo "=== mask_comment ==="
case_c 'a trailing comment is masked' \
  "git status # push the $TAGS" \
  "git status $(mk "# push the $TAGS")"
case_c 'a hash inside double quotes is not a comment' 'echo "a # b"' 'echo "a # b"'
case_c 'a hash that does not start a word is not a comment' 'ls a#b' 'ls a#b'
case_c 'a comment ends at the newline and the next line survives' \
  "$(printf '# leading comment\ngit status')" \
  "$(printf '%s\ngit status' "$(mk '# leading comment')")"
case_c 'a hash inside single quotes is not a comment' \
  "echo ${SQ}# not a comment${SQ}" \
  "echo ${SQ}# not a comment${SQ}"

echo "=== mask_optarg ==="
case_o 'a flag named inside a -m value is prose' \
  'git tag -a v1 -m "added --force"' \
  "git tag -a v1 -m \"$(mk 'added --force')\""
case_o 'the -C target is never masked, git overloads that flag' \
  'git -C /tmp status' \
  'git -C /tmp status'
case_o 'the --message=value form is masked after the equals' \
  'git commit --message=--force' \
  "git commit --message=$(mk '--force')"
case_o 'a -F value is masked' 'git commit -F body.txt' "git commit -F $(mk body.txt)"
case_o 'a flag in flag position is left alone' \
  'git push origin --force' \
  'git push origin --force'
case_o 'git switch -C keeps its branch name visible' \
  'git switch -C feature-x' \
  'git switch -C feature-x'

echo "=== stmts ==="
case_stmts 'a quoted semicolon does not split, a bare one does' \
  'git commit -m "a;b" ; ls' \
  'git commit -m "a;b"|ls'
case_stmts 'splits on && || | & and newlines' \
  "$(printf 'a && b || c | d & e\nf')" \
  'a|b|c|d|e|f'
case_stmts 'a subshell is yielded as its own statement and neutralized in the outer' \
  "git push origin \"\$(git describe $TAGS)\"" \
  "git push origin \"\$($(mk "git describe $TAGS"))\"|git describe $TAGS"
case_stmts 'a bash -c argument is yielded as its own statement' \
  "bash -c ${SQ}echo hi${SQ}" \
  "bash -c ${SQ}$(mk 'echo hi')${SQ}|echo hi"
case_stmts 'a variable inside a -c argument reaches the nested statement intact' \
  "bash -c ${SQ}echo \$X${SQ}" \
  "bash -c ${SQ}$(mk 'echo $X')${SQ}|echo \$X"
case_stmts 'an sh -c argument is yielded too' \
  "sh -c ${SQ}ls /tmp${SQ}" \
  "sh -c ${SQ}$(mk 'ls /tmp')${SQ}|ls /tmp"
case_stmts 'a backtick body is yielded as its own statement' \
  'echo `git describe`' \
  "echo \`$(mk 'git describe')\`|git describe"
case_stmts 'a heredoc body is never a statement' \
  "$(printf 'cat <<EOF\nbump 1.0\nEOF\ngit status')" \
  'cat <<EOF|git status'
case_stmts 'a single-quoted && does not split' \
  "echo ${SQ}a && b${SQ}" \
  "echo ${SQ}a && b${SQ}"

echo "=== stmts: compound commands are statements, not decoration ==="
case_stmts 'a subshell body is a statement of its own' \
  '(git push origin main)' 'git push origin main'
case_stmts 'a brace group is a statement of its own' \
  '{ git reset --hard; }' 'git reset --hard'
case_stmts 'a list operator in front of a subshell still splits' \
  'true && (ls /tmp)' 'true|ls /tmp'
case_stmts 'a case arm yields the command it guards' \
  'case x in x) ls;; esac' 'case x in x|ls|esac'
case_stmts 'a one-line function definition yields its body' \
  'f(){ ls; }; f' 'f|ls|f'
case_stmts 'a parameter expansion is not a brace group' \
  'git push origin ${x:-main}' 'git push origin ${x:-main}'
case_stmts 'an xargs placeholder is not a brace group' \
  'xargs -I {} ls {}' 'xargs -I {} ls {}'
case_stmts 'a process substitution body is yielded and neutralized' \
  'echo <(ls /tmp)' "echo <($(mk 'ls /tmp'))|ls /tmp"
case_stmts 'an output process substitution is yielded too' \
  'echo >(ls /tmp)' "echo >($(mk 'ls /tmp'))|ls /tmp"
case_stmts 'a quoted eval argument is a nested statement' \
  "eval ${DQ}ls /tmp${DQ}" "eval ${DQ}$(mk 'ls /tmp')${DQ}|ls /tmp"
case_stmts 'an unquoted eval argument is a nested statement too' \
  'eval ls /tmp' "eval $(mk 'ls /tmp')|ls /tmp"
case_stmts 'eval as an operand is not an eval' \
  'echo eval ls' 'echo eval ls'
case_stmts 'a combined short flag is still a -c body' \
  "bash -lc ${SQ}ls /tmp${SQ}" "bash -lc ${SQ}$(mk 'ls /tmp')${SQ}|ls /tmp"
case_stmts 'a combined short flag on a non-shell command is not a -c body' \
  "grep -lc ${SQ}ls /tmp${SQ} f" "grep -lc ${SQ}ls /tmp${SQ} f"

echo "=== flag_value ==="
case_flag 'recovers a quoted value verbatim' \
  'gh pr create --title "fix(x): a b" --body z' --title -t 'fix(x): a b'
case_flag 'recovers the equals form' \
  'gh pr create --title=hello-world' --title -t 'hello-world'
case_flag 'returns the RAW text, unexpanded variable and all' \
  'gh pr create --body-file "$TMPDIR/b.md"' --body-file -F '$TMPDIR/b.md'
case_flag 'recovers a short-form value' \
  'gh pr create -t short-title' --title -t 'short-title'
case_flag 'earlier multibyte text does not shift the value' \
  'echo "caffè latte ☕" && gh pr create --title "the right title"' --title -t 'the right title'
case_flag 'an absent flag returns empty' \
  'gh pr create --body z' --title -t ''
case_flag 'a flag inside a heredoc body is not the flag' \
  "$(printf 'cat <<EOF\n--title fake\nEOF\ngh pr create --title real')" --title -t 'real'

echo "=== flag_value: characterization, NOT a specification ==="
# flag_value has no per-flag arity table, so it cannot tell an ATTACHED value
# from a value that merely begins with a dash. These five rows pin what it does
# today so a future change to it fails here loudly.
#
# Chunk D's GH-WRITE rule parses the gh method ITSELF rather than using this,
# for the two defects rows 1 and 4 record. Teaching flag_value the attached form
# was measured and rejected: it flips rows 2 and 3 from their correct values to
# 'esting' and 'bad/name', which are allow-to-deny flips in
# branch-name-guard.sh:172 (and were in the retired branch-match title guard), and it
# opens row 4 as a fresh bypass. The patched copy passed this whole file 135/0,
# which is exactly why these rows exist.
case_flag 'attached short-flag value is INVISIBLE (the -XDELETE gap)' \
  'gh api -XDELETE repos/o/r' '' -X ''
case_flag 'a dash-leading value is taken verbatim, not as a flag' \
  'gh pr create --body -testing --title "feat: right"' --title -t 'feat: right'
case_flag 'a dash-leading value does not capture the next flag either' \
  'gh pr create --body -Hbad/name --head right' --head -H 'right'
case_flag 'an attached form hiding behind a header operand stays invisible' \
  'gh api -H "-XGET: x" -XDELETE repos/o/r' '' -X ''
case_flag 'the equals form is unaffected by any of the above' \
  'gh pr create --title=add-viewport-support' --title -t 'add-viewport-support'

echo "=== cmdword_is ==="
case_cmdword 'git in command position matches' 'git push origin main' git 0
case_cmdword 'git inside a grep argument does not match' \
  "grep -n \"git push $TAGS\" notes.md" git 1
case_cmdword 'a hook name starting with git does not match' \
  '~/.claude/hooks/git-release-guard.sh --help' git 1
case_cmdword 'env assignments, a wrapper and a path prefix are allowed' \
  'FOO=1 sudo /usr/bin/git status' git 0
case_cmdword 'manifest in command position matches' 'manifest -l x' manifest 0
case_cmdword 'manifest as an argument does not match' 'echo manifest' manifest 1

echo "=== cmdword_is: every prefix the shell steps over ==="
case_cmdword 'an env assignment' 'FOO=1 git status' git 0
case_cmdword 'an assignment AFTER env, which is the same prefix in the other order' \
  'env X=1 git status' git 0
case_cmdword 'a then keyword' 'then git status' git 0
case_cmdword 'a do keyword' 'do git status' git 0
case_cmdword 'a negation' '! git status' git 0
case_cmdword 'a time keyword' 'time git status' git 0
case_cmdword 'a coproc keyword' 'coproc git status' git 0
case_cmdword 'timeout with an option, its value, and a duration' \
  'timeout -k 5 30s git status' git 0
case_cmdword 'nice with an option value' 'nice -n 5 git status' git 0
case_cmdword 'sudo with an option value' 'sudo -u root git status' git 0
case_cmdword 'xargs with an attached option' 'xargs -I{} git status' git 0
case_cmdword 'a quoting backslash on the verb' '\git status' git 0
case_cmdword 'quote characters around the verb' "${DQ}git${DQ} status" git 0
case_cmdword 'quote characters inside the verb' "g${DQ}${DQ}it status" git 0
case_cmdword 'a for header names no command' 'for x in 1' git 1
case_cmdword 'the loop variable is not the command' 'for git in 1' git 1
case_cmdword 'a wrapper alone wraps nothing' 'sudo' git 1
case_cmdword 'the word as an operand is still not the command' 'ls git' git 1
case_cmdword 'an assignment from a substitution is stepped over (JOINED reading)' \
  'x=$(true) git push --tags' git 0
case_cmdword 'an escaped space inside an assignment is stepped over (JOINED reading)' \
  'X=a\ b git push --tags' git 0
case_cmdword 'a wrapper value cut at an escape still finds the verb (SPLIT reading)' \
  'sudo -u root\ git push --tags' git 0

echo "=== unquote ==="
case_unquote 'a split flag reads as the flag it is' \
  "git push origin --ta${DQ}${DQ}gs" "git push origin $TAGS"
case_unquote 'a wholly quoted flag is still that flag' \
  "git push origin ${DQ}$TAGS${DQ}" "git push origin $TAGS"
case_unquote 'a partly quoted flag too' \
  "git push origin -${DQ}-tags${DQ}" "git push origin $TAGS"
case_unquote 'a single-quoted verb is the verb' "${SQ}git${SQ} status" 'git status'
case_unquote 'quotes inside a heredoc body are content, not quoting' \
  "$(printf 'cat <<EOF\nsay %shi%s\nEOF' "$DQ" "$DQ")" \
  "$(printf 'cat <<EOF\nsay %shi%s\nEOF' "$DQ" "$DQ")"
case_unquote 'a command with no quotes is untouched' 'git status' 'git status'

echo "=== heredoc_expanded: only the bodies bash substitutes into ==="
case_hdx 'an unquoted delimiter body is expanded, so the guard sees it' \
  "$(printf 'cat <<EOF\nhas %s in it\nEOF' "\$$SECRET")" \
  "$(printf '\nhas %s in it' "\$$SECRET")"
case_hdx 'a quoted delimiter body is inert, so nothing comes back' \
  "$(printf 'cat <<%sEOF%s\nhas %s in it\nEOF' "$SQ" "$SQ" "\$$SECRET")" ''
case_hdx 'the terminator line is never a body' \
  "$(printf 'cat <<EOF\nbody\nEOF\nls')" "$(printf '\nbody')"
case_hdx 'a command with no heredoc has no expanded body' 'git status' ''

echo "=== cd_target ==="
case_cd 'picks the last of three' 'cd /a && cd /b && cd /c && bump' '/c'
case_cd 'no cd returns empty' 'bump --no-tag' ''
case_cd 'quotes are stripped from the target' 'cd "/tmp/with space" && bump' '/tmp/with space'
case_cd 'a cd inside a quoted string is not a cd' 'echo "cd /nope" && bump' ''

echo "=== cd_at ==="
CDCHAIN='cd /a && x && cd /b && y && cd /c && z'
case_cdat 'the cd in effect at the statement between the second and third' "$CDCHAIN" 4 '/b'
case_cdat 'the cd in effect at the second statement' "$CDCHAIN" 2 '/a'
case_cdat 'nothing is in effect at the first statement' "$CDCHAIN" 1 ''
case_cdat 'the last cd is in effect at the final statement' "$CDCHAIN" 6 '/c'

echo "=== cd_path ==="
case_cdpath() { # case_cdpath <label> <input> <n> <expected, joined by |>
  eq "$1" "$4" "$(printf '%s' "$2" | cd_path "$3" | paste -sd'|' -)"
}
case_cdpath 'every cd before the statement, in order' "$CDCHAIN" 6 '/a|/b|/c'
case_cdpath 'a later cd is not in effect yet' "$CDCHAIN" 2 '/a'
case_cdpath 'a subshell cd ends at its paren' '(cd /a && x) && y' 3 ''
case_cdpath 'and is in effect inside it' 'cd /z && (cd a && x)' 3 '/z|a'
case_cdpath 'a substitution starts where its statement does' 'cd /a && y=$(x); cd /b' 4 '/a'
case_cdpath 'a bare cd goes home, pushd cannot be read' 'cd; pushd x; y' 3 '~|-'
case_cdpath 'options are not the target' 'cd -P -- "a b"; y' 2 'a b'

echo "=== heredoc_uses ==="
case_hduse() { # case_hduse <label> <input> <expected use:target>
  eq "$1" "$3" "$(printf '%s' "$2" | heredoc_uses | tr '\0\n' '\n ' | sed -n '1{h;d};2{H;x;s/\n/:/;p}')"
}
case_hduse 'a file being written is data' "$(printf 'cat > a/b.md <<E\nx\nE')" 'data:a/b.md'
case_hduse 'text for git is data' "$(printf 'git commit -F - <<E\nx\nE')" 'data:'
case_hduse 'an interpreter reads code' "$(printf 'python3 - <<E\nx\nE')" 'code:'
case_hduse 'a pipe hands it on' "$(printf 'cat <<E | bash\nx\nE')" 'shell:'
case_hduse 'an unknown reader is a shell' "$(printf 'frob <<E\nx\nE')" 'shell:'

echo "=== args ==="
case_args 'a quoted path holding a space stays one argument, quotes dropped' \
  'git checkout -- "src/a b.rs" other.rs' \
  'git|checkout|--|src/a b.rs|other.rs'
case_args 'a whole -m message is one argument, so a word in it is never an operand' \
  'git tag -a v1 -m "switch -c bad/name"' \
  'git|tag|-a|v1|-m|switch -c bad/name'
case_args 'an unexpanded dollar survives, which is what lets a gate refuse it' \
  'git checkout -- $HOME/x' \
  'git|checkout|--|$HOME/x'
case_args 'a mask byte survives as its own argument' \
  "git checkout -b ${SQ}$(printf '\001\001')${SQ}" \
  'git|checkout|-b|@@'
case_args 'an empty command yields nothing' '' ''
echo "=== args: the SPLIT reading, cut at every escape and substitution delimiter ==="
# 74913d8 joined these for every mode, and the text beside the escape or the
# substitution stopped being an argument: `rm -v x\>y ~/.local/bin/slack` (after
# a guard's redirect strip) and `git $(true)checkout -b fix/x` went from deny to
# allow. The backslash still comes off each piece.
case_args 'an escaped space cuts the argument' \
  'rm ~/My\ Tools/slack' \
  'rm|~/My|Tools/slack'
case_args 'a backslash left by a redirect strip does not swallow the next argument' \
  'rm -v x\ ~/.local/bin/slack' \
  'rm|-v|x|~/.local/bin/slack'
case_args 'the text glued to a substitution is an argument of its own' \
  'git $(true)checkout -b fix/x' \
  'git|$|true|checkout|-b|fix/x'
case_args 'a process substitution is cut the same way' \
  'ln -s x <(y)/tmp/loop' \
  'ln|-s|x|y|/tmp/loop'

echo "=== words: the JOINED reading, as bash reads the word (DELETE-REF only) ==="
case_words 'an escaped space joins the word, and the backslash drops out' \
  'rm ~/My\ Tools/slack' \
  'rm|~/My Tools/slack'
case_words 'an unquoted backslash escapes any character and is removed' \
  'rm a\b \\x \"q\" \$HOME' \
  'rm|ab|\x|"q"|$HOME'
case_words 'an escaped separator is part of the word, not a statement break' \
  'find . -exec rm {} \;' \
  'find|.|-exec|rm|{}|;'
case_words 'in double quotes only \\ \" \$ and \` lose the backslash' \
  'echo "a\\b \"c\" \$d \`e\` \n"' \
  'echo|a\b "c" $d `e` \n'
case_words 'a backslash in single quotes is literal' \
  "echo ${SQ}a\\ b${SQ}" \
  'echo|a\ b'
case_words 'a command or process substitution stays inside its word' \
  'rm $HOME/.local/$(echo bin)/slack x"$(a b)"y <(c d)' \
  'rm|$HOME/.local/$(echo bin)/slack|x$(a b)y|<(c d)'
case_words 'a backslash-newline continues the word' \
  "$(printf 'rm ab\\\ncd')" \
  'rm|abcd'

echo
echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
