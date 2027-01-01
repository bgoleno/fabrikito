# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# A running seat whose team file changed since its start (#331): the record up writes for each seat it starts
# (<state>/started/<role>: a digest of the team file, its host file, prompts.common, prompts.project and the
# role's own prompt file), the Edit deny on it, and the notice status and check print. Nothing is blocked and
# no seat is restarted. A team of its own (dr), with a state folder of its own; it needs only the setup.
echo "--- status and check name a running seat whose team file changed since its start (#331)"
# The state folder sits alone in its own parent, so no other area counts it as a team beside its own.
drd=$T/dr331; drs=$T/dr331s/state
mkdir -p $drd/pa $drd/pb $drs
printf 'the common prompt\n' > $drd/common.md; printf 'the project part\n' > $drd/project.md; printf 'the prompt of da\n' > $drd/a.md
printf 'team: dr\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: dr, claude: { wrapper: %s/bin/wrap } }\nprompts: { common: %s/common.md, project: %s/project.md }\nroles:\n  da: { title: A, workdir: { type: project, path: %s/pa }, prompt: %s/a.md }\n  db: { title: B, workdir: { type: project, path: %s/pb }, prompt_text: "the prompt of db" }\n' \
  $T $VOL $ROOT $T $drd $drd $drd $drd $drd > $drd/dr.yaml
# The files as the seats were started with them: a case changes one and puts these bytes back.
for dr_f in dr.yaml common.md project.md a.md; do cp $drd/$dr_f $drd/$dr_f.first; done
dr_back() { cp "$drd/$1.first" "$drd/$1"; }
drf() { TEAM_STATE_DIR="$drs" TEAM_VIEW=0 $S -c $drd/dr.yaml "$@"; }
dr_live() { tmux has-session -t "=dr-$1" 2>/dev/null; }
# dr_rules <role>: the deny rules of the seat's settings, one per line.
dr_rules() { ruby -rjson -e 'puts((JSON.parse(File.read(ARGV[0]))["permissions"] || {})["deny"] || [])' "$drs/settings/$1.json"; }
# dr_sha <file>: its SHA-256, as the record holds it.
dr_sha() { sha256_hex < "$1"; }
# dr_st, dr_ck: status and check, into dr_o and dr_rc. dr_n: the NOTICE lines of dr_o.
dr_st() { dr_o=$(drf status 2>&1); dr_rc=$?; }
dr_ck() { dr_o=$(drf check 2>&1); dr_rc=$?; }
dr_n() { printf '%s\n' "$dr_o" | grep '^NOTICE' ; }
# dr_changed <role> <what>: dr_o names the seat as started with files that changed, naming exactly <what>, and
# gives the two commands that restart it.
dr_changed() {
  printf '%s\n' "$dr_o" | grep "^NOTICE $1: " | grep -F "it was started with files that have changed since ($2)." \
    | grep -F -- "-c $drd/dr.yaml down --yes $1, then " | grep -qF -- "-c $drd/dr.yaml up $1"
}
# dr_quiet <role>: dr_o has no notice for the seat.
dr_quiet() { ! printf '%s\n' "$dr_o" | grep -q "^NOTICE $1: "; }
dr_show() { echo "rc=$dr_rc"; printf '%s\n' "$dr_o" | grep -E '^(NOTICE|error|team config error)' | cut -c1-400; ls -la "$drs/started" 2>&1 | head -8; }
dr_o=$(drf up --no-view 2>&1); dr_rc=$?
dr_live da && dr_live db || { bad "drift's team did not start (rc=$dr_rc)"; printf '%s\n' "$dr_o" | tail -5; }
RDS=$(cd $drs && pwd -P)
dr_want_a="team $(dr_sha $drd/dr.yaml)
host -
common $(dr_sha $drd/common.md)
project $(dr_sha $drd/project.md)
prompt $(dr_sha $drd/a.md)"
dr_want_b="team $(dr_sha $drd/dr.yaml)
host -
common $(dr_sha $drd/common.md)
project $(dr_sha $drd/project.md)
prompt -"
[ "$(cat $drs/started/da 2>/dev/null)" = "$dr_want_a" ] && [ "$(cat $drs/started/db 2>/dev/null)" = "$dr_want_b" ] \
  && ok "up records, for each seat it starts, the SHA-256 of the team file, prompts.common, prompts.project and the role's prompt file, and - for a file there is none of (#331)" \
  || { bad "up's record of the files a seat was started with"; ls -la $drs/started 2>&1 | head -6; cat $drs/started/da $drs/started/db 2>&1 | head -12; }
[ "$(fs_mode $drs/started)" = 700 ] && [ "$(fs_mode $drs/started/da)" = 600 ] && [ "$(fs_mode $drs/started/db)" = 600 ] && [ -f $drs/started/da ] && [ ! -L $drs/started/da ] \
  && ok "the records are files of mode 600 in <state>/started, a folder of mode 700" || { bad "the mode of <state>/started or of a record in it"; ls -la $drs/started 2>&1 | head -6; }
dr_miss=""
for dr_r in da db; do for dr_p in "$RDS/started/**" "$drs/started/**"; do dr_rules $dr_r 2>/dev/null | grep -qxF "Edit(/$dr_p)" || dr_miss="$dr_miss $dr_r:$dr_p"; done; done
[ "$RDS" != "$drs" ] && [ -z "$dr_miss" ] && ok "each seat's settings deny Edit on <state>/started/**, in both spellings of the state folder" || { bad "the Edit deny on <state>/started is missing:$dr_miss"; dr_rules da 2>&1 | grep -F "/dr331s/"; }
dr_ids() { tmux display-message -p -t '=dr-da:' '#{session_id} #{session_created}' 2>/dev/null; tmux display-message -p -t '=dr-db:' '#{session_id} #{session_created}' 2>/dev/null; }
dr_ids0=$(dr_ids); dr_rec0=$(cat $drs/started/da $drs/started/db 2>/dev/null | cksum)
dr_st; dr_s=$dr_o; dr_src=$dr_rc; dr_ck
[ "$dr_src" = 0 ] && [ "$dr_rc" = 0 ] && ! printf '%s\n' "$dr_s" | grep -q '^NOTICE' && ! printf '%s\n' "$dr_o" | grep -q '^NOTICE' && printf '%s\n' "$dr_s" | grep -qE '^da .* up ' \
  && ok "status and check print no notice while the files the running seats were started with are unchanged" || { bad "a notice with nothing changed (status rc=$dr_src, check rc=$dr_rc)"; printf '%s\n' "$dr_s" | grep '^NOTICE'; dr_show; }
# The team file changes under two running seats: a rule more, as an owner would add one.
printf 'permissions: { deny: ["Bash(touch dr-deny*)"] }\n' >> $drd/dr.yaml
dr_st
[ "$dr_rc" = 0 ] && dr_changed da "the team file" && dr_changed db "the team file" && [ "$(dr_n | wc -l | tr -d ' ')" = 2 ] \
  && ok "status names each running seat whose team file changed since its start, says what changed and gives the down and up that restart it, and exits 0" || { bad "status after the team file changed"; dr_show; }
dr_ck
[ "$dr_rc" = 0 ] && dr_changed da "the team file" && dr_changed db "the team file" && printf '%s\n' "$dr_o" | tail -1 | grep -qxF "valid." \
  && ok "check names each running seat whose team file changed since its start, and still ends with valid. and exits 0" || { bad "check after the team file changed"; dr_show; }
[ -n "$dr_ids0" ] && [ "$(dr_ids)" = "$dr_ids0" ] && [ "$(cat $drs/started/da $drs/started/db 2>/dev/null | cksum)" = "$dr_rec0" ] \
  && ok "status and check restart no seat and leave the records as they were: the notice is all they do" || { bad "a seat or a record changed under status and check"; dr_ids; ls -la $drs/started 2>&1 | head -6; }
# A second up skips both seats, so it must leave their records: they still run with the old file.
dr_u=$(drf up --no-view 2>&1); dr_st
printf '%s\n' "$dr_u" | grep -qF "skip   da:" && printf '%s\n' "$dr_u" | grep -qF "skip   db:" && dr_changed da "the team file" && dr_changed db "the team file" \
  && ok "an up that skips a running seat keeps its record: status still names the seat" || { bad "the notice after an up that skipped the seats"; printf '%s\n' "$dr_u" | tail -4; dr_show; }
dr_back dr.yaml
dr_st; dr_s=$dr_o; dr_ck
! printf '%s\n' "$dr_s" | grep -q '^NOTICE' && ! printf '%s\n' "$dr_o" | grep -q '^NOTICE' \
  && ok "with the team file's bytes put back, status and check name no seat" || { bad "a notice after the team file was restored"; printf '%s\n' "$dr_s" | grep '^NOTICE'; dr_show; }
# One seat restarted with the changed file: its record is the new file's, the other seat's the old one's.
printf 'permissions: { deny: ["Bash(touch dr-deny*)"] }\n' >> $drd/dr.yaml
drf down --yes da >/dev/null 2>&1; dr_u=$(drf up --no-view da 2>&1); dr_st
dr_live da && dr_quiet da && dr_changed db "the team file" \
  && ok "a seat restarted after the change is not named; the seat still running from before it is" || { bad "the notice after one seat was restarted with the changed team file"; printf '%s\n' "$dr_u" | tail -3; dr_show; }
dr_back dr.yaml; dr_st
dr_changed da "the team file" && dr_quiet db \
  && ok "each seat is compared with its own record: with the first file back, the seat restarted with the changed one is named and the other is not" || { bad "the notice per seat after the first file came back"; dr_show; }
drf down --yes da >/dev/null 2>&1; drf up --no-view da >/dev/null 2>&1; dr_st
dr_live da && [ -z "$(dr_n)" ] || { bad "drift: da restarted with the first files is still named"; dr_show; }
# The other files a seat's prompt and rules are made from.
printf 'one line more\n' >> $drd/a.md; dr_st
dr_changed da "its prompt file" && dr_quiet db && ok "a change to a role's own prompt file names that seat alone" || { bad "the notice after a role's prompt file changed"; dr_show; }
printf 'permissions: { deny: ["Bash(touch dr-deny*)"] }\n' >> $drd/dr.yaml; dr_st
dr_changed da "the team file, its prompt file" && dr_changed db "the team file" && ok "a seat with two changed files is named once, with both" || { bad "the notice after the team file and a prompt file changed"; dr_show; }
dr_back a.md; dr_back dr.yaml
printf 'one line more\n' >> $drd/common.md; dr_st
dr_changed da "prompts.common" && dr_changed db "prompts.common" && ok "a change to prompts.common names every running seat" || { bad "the notice after prompts.common changed"; dr_show; }
dr_back common.md
printf 'one line more\n' >> $drd/project.md; dr_st
dr_changed da "prompts.project" && dr_changed db "prompts.project" && ok "a change to prompts.project names every running seat" || { bad "the notice after prompts.project changed"; dr_show; }
dr_back project.md
# A host file made after the start, even one that sets nothing, is a file the seats were not started with.
printf '# this host sets nothing\n' > $drd/dr.host.yaml; dr_st
dr_changed da "its host file" && dr_changed db "its host file" && ok "a host file made beside the team file after the start names every running seat" || { bad "the notice after a host file was made"; dr_show; }
rm -f "$drd/dr.host.yaml"; dr_st
[ "$dr_rc" = 0 ] && [ -z "$(dr_n)" ] && ok "with every file as it was at the start again, status names no seat" || { bad "a notice with every file restored"; dr_show; }
# A session with the seat's name that this state folder did not start is another team's: its record, if this
# folder has one, says nothing about it, so the only notice is the one that says whose it is.
mkdir -p $T/dr331o/state
dr_o=$(TEAM_STATE_DIR=$T/dr331o/state TEAM_VIEW=0 $S -c $drd/dr.yaml status 2>&1); dr_rc=$?
printf '%s\n' "$dr_o" | grep -q "^NOTICE da: session dr-da is another team's" && ! printf '%s\n' "$dr_o" | grep '^NOTICE' | grep -qE "files that have changed since|the files it was started with" \
  && ok "status from another state folder says the sessions are another team's and nothing about what they were started with" || { bad "the notice for another team's session (rc=$dr_rc)"; printf '%s\n' "$dr_o" | grep '^NOTICE' | cut -c1-300; }
# A running seat with no record (started by a release that wrote none, or the record removed), or with one that
# cannot be read: the notice says a change cannot be seen. The record is read only as a regular file with one
# name: a link is not followed (this one leads to a copy of the record), and a FIFO is refused by its lstat,
# before any open, so no read waits on it: that is what the fifo case checks. The alarm ends the launcher only,
# not a child that holds the output, so it does not bound a hang.
cp $drs/started/da $drd/da.rec; cp $drd/da.rec $drd/da.rec.first
for dr_k in none link hardlink fifo folder text; do
  rmdir "$drs/started/da" 2>/dev/null; rm -f "$drs/started/da"
  case $dr_k in
    none) dr_w="up left no record of the files it was started with" ;;
    link) ln -s $drd/da.rec $drs/started/da; dr_w="the record of the files it was started with cannot be read (it is not a regular file with one name)" ;;
    hardlink) ln $drd/da.rec $drs/started/da; dr_w="the record of the files it was started with cannot be read (it is not a regular file with one name)" ;;
    fifo) mkfifo $drs/started/da; dr_w="the record of the files it was started with cannot be read (it is not a regular file with one name)" ;;
    folder) mkdir $drs/started/da; dr_w="the record of the files it was started with cannot be read (it is not a regular file with one name)" ;;
    text) printf 'team x\n' > $drs/started/da; dr_w="the record of the files it was started with cannot be read (it is not a record up wrote)" ;;
  esac
  dr_t0=$(date +%s); dr_o=$(TEAM_STATE_DIR="$drs" TEAM_VIEW=0 perl -e 'alarm 30; exec @ARGV' $S -c $drd/dr.yaml status 2>&1); dr_rc=$?; dr_t1=$(date +%s)
  [ "$dr_rc" = 0 ] && [ $((dr_t1 - dr_t0)) -lt 25 ] && printf '%s\n' "$dr_o" | grep "^NOTICE da: " | grep -F "$dr_w" | grep -F "so a change to them cannot be seen" | grep -qF -- "-c $drd/dr.yaml up da" \
    && dr_quiet db && cmp -s $drd/da.rec $drd/da.rec.first \
    && ok "status says a change cannot be seen for a running seat whose record is not usable ($dr_k), names no other seat, and exits 0" \
    || { bad "status with a record that is not usable ($dr_k, rc=$dr_rc, $((dr_t1 - dr_t0)) s)"; dr_show; }
done
rmdir "$drs/started/da" 2>/dev/null; rm -f "$drs/started/da"
dr_ck
[ "$dr_rc" = 0 ] && printf '%s\n' "$dr_o" | grep "^NOTICE da: " | grep -qF "up left no record of the files it was started with" && dr_quiet db \
  && ok "check says the same of a running seat with no record" || { bad "check with no record for a running seat"; dr_show; }
# The next start of that seat writes its record as a new file renamed into place: a link there is replaced,
# and nothing is written through it.
printf 'keep\n' > $drd/sentinel; ln -s $drd/sentinel $drs/started/da
drf down --yes da >/dev/null 2>&1; dr_u=$(drf up --no-view da 2>&1); dr_urc=$?; dr_st
[ "$dr_urc" = 0 ] && dr_live da && [ -f $drs/started/da ] && [ ! -L $drs/started/da ] && [ "$(cat $drs/started/da)" = "$dr_want_a" ] && [ "$(cat $drd/sentinel)" = keep ] && [ -z "$(dr_n)" ] \
  && ok "up replaces a link where a seat's record goes with a file of its own, and does not write through the link" || { bad "up's record of a seat over a link (rc=$dr_urc)"; printf '%s\n' "$dr_u" | tail -3; cat $drd/sentinel; dr_show; }
# A record that cannot be written stops up before the seat starts: a seat with no record could not be named later.
drf down --yes db >/dev/null 2>&1; chmod a-w $drs/started
dr_u=$(drf up --no-view db 2>&1); dr_urc=$?; chmod u+w $drs/started
[ "$dr_urc" != 0 ] && printf '%s\n' "$dr_u" | grep -qF "the record of the files db was started with could not be written to $drs/started/db" && ! dr_live db && dr_live da \
  && ok "up stops, naming the record, when a seat's record cannot be written, and does not start that seat" || { bad "up with <state>/started not writable (rc=$dr_urc)"; printf '%s\n' "$dr_u" | tail -4; }
# A seat that is down is not compared: there is nothing running to differ from the file.
drf down --yes >/dev/null 2>&1
printf 'permissions: { deny: ["Bash(touch dr-deny*)"] }\n' >> $drd/dr.yaml
dr_st; dr_s=$dr_o; dr_ck
! dr_live da && ! dr_live db && ! printf '%s\n' "$dr_s" | grep -q '^NOTICE' && ! printf '%s\n' "$dr_o" | grep -q '^NOTICE' \
  && ok "status and check name no seat that is down, whatever its record says" || { bad "a notice for a seat that is down"; printf '%s\n' "$dr_s" | grep '^NOTICE'; dr_show; }
rm -rf "$T/dr331" "$T/dr331s" "$T/dr331o"
e2e_end=drift
