#!/usr/bin/env bash
# Fixture test: purge one session out of a fake HOME, keep its neighbour.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fx=$(mktemp -d)
trap 'rm -rf "$fx"' EXIT
export HOME="$fx" TMPDIR="$fx/tmp"
unset CLAUDE_CONFIG_DIR XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME CLAUDE_CODE_SESSION_ID
a=aaaaaaaa-1111-1111-1111-111111111111
b=bbbbbbbb-2222-2222-2222-222222222222
c="$fx/.claude" d="$fx/.local/share/clyde"
mkdir -p "$c/projects/p/$a" "$c/session-env/$a" "$c/paste-cache" "$d/logs" "$TMPDIR"
for s in $a $b; do
    echo "{}" >"$c/projects/p/$s.jsonl"
    echo "$s" >>"$d/logs/clyde.log"
done
printf '{"sessionId":"%s","pastedContents":{"1":{"contentHash":"mine"}}}\n{"sessionId":"%s"}\n' $a $b >"$c/history.jsonl"
touch "$c/paste-cache/mine.txt"
python3 -c "
import sqlite3
con = sqlite3.connect('$d/sessions.db')
con.execute('create table sessions(id integer primary key, session_id text)')
con.execute('create virtual table sessions_body_fts using fts5(body)')
for i, s in enumerate(['$a', '$b'], 1):
    con.execute('insert into sessions values(?,?)', (i, s))
    con.execute('insert into sessions_body_fts(rowid, body) values(?,?)', (i, s))
con.commit()
"

"$here/session-purge" --dry-run $a >/dev/null
test -f "$c/projects/p/$a.jsonl"
"$here/session-purge" --yes aaaaaaaa >/dev/null
test ! -e "$c/projects/p/$a.jsonl"
test ! -e "$c/projects/p/$a"
test ! -e "$c/session-env/$a"
test ! -e "$c/paste-cache/mine.txt"
test -f "$c/projects/p/$b.jsonl"
if grep -qr "$a" "$fx"; then echo "session-purge: id survived"; exit 1; fi
grep -q "$b" "$c/history.jsonl"
grep -q "$b" "$d/logs/clyde.log"
test "$(python3 -c "import sqlite3; print(sqlite3.connect('$d/sessions.db').execute('select count(*) from sessions_body_fts').fetchone()[0])")" = 1
echo "session-purge: ok"
