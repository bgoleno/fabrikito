# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# Helpers that more than one area uses. A helper one area uses stays in that area.
# The platform layer (#376): the cases call its helpers (fs_links, sed_inplace and the rest) instead of
# writing a platform's own form, and read FAB_OS. It stops the run on a platform fabrikito does not run on.
. "$SRC/lib/platform.sh" || { echo "cannot load lib/platform.sh" >&2; exit 2; }
enc() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }
am() { ruby -rjson -e 's = JSON.parse(STDIN.read); puts [s["autoMemoryEnabled"].inspect, s.dig("env", "CLAUDE_CODE_DISABLE_AUTO_MEMORY").inspect].join(" ")'; }
# A minimal valid team file; $1 is the sessions.claude body, $2 extra top-level lines, $3 extra keys for role em.
mk() {
  cat > $T/v.yaml <<Y
team: tv
repo: { path: $T/repo, github: local/origin.git${REPO_EXTRA:+, $REPO_EXTRA} }
project: { name: B, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tv, claude: { ${1:-} } }
${2:-}
roles:
  em: { title: M, workdir: { type: project, path: $T/proj }, prompt_text: "p" ${3:-} }
Y
}
# reject <what> <expected message> <mk args...>
reject() {
  local what=$1 msg=$2 out rc; shift 2; mk "$@"
  out=$($S -c $T/v.yaml check 2>&1); rc=$?
  if [ $rc -ne 0 ] && echo "$out" | grep -qF -- "$msg"; then ok "rejects $what"; else bad "rejects $what (rc=$rc)"; echo "$out" | tail -2; fi
}
# accept <what> <mk args...>
accept() {
  local what=$1 out; shift; mk "$@"
  if out=$($S -c $T/v.yaml check 2>&1); then ok "accepts $what"; else bad "accepts $what"; echo "$out" | tail -2; fi
}
rule() { echo "permissions: { $1: [$2] }"; }
# A stand-in's key log (a file, or stdin) with the bracketed-paste marks removed: say pastes a
# message's label and its body separately (#150), so the label and the text sit in different pastes.
keytext() { LC_ALL=C sed $'s/\033\\[20[01]~//g' "$@"; }
# home_history_probe: test/e2e.sh calls it once, after the areas (#400). A shell the run starts keeps its
# history in the run's folder (HISTFILE and ZDOTDIR, test/e2e.sh), or keeps none, and never in the user's
# home. Two shells on the run's own server, as the run starts them: the server's default shell, a login
# shell as a seat's pane has it, and bash -i with no startup files, as a case starts one. Each runs a
# command that names the run and itself, then exits, which saves its history. The end of test/e2e.sh also
# checks the home's history files for any line naming the run, from these shells or any other.
home_history_probe() {
  local s m i where home want
  echo "--- shell history stays in the run's folder"
  for s in e2e-hist-login e2e-hist-bash; do tmux kill-session -t "=$s" 2>/dev/null; done
  tmux new-session -d -s e2e-hist-login -x 100 -y 20 && tmux new-session -d -s e2e-hist-bash -x 100 -y 20 "bash --norc --noprofile -i" \
    || { bad "history probe: tmux could not start its two shells"; return; }
  sleep 2
  for s in e2e-hist-login e2e-hist-bash; do tmux send-keys -t "=$s:" ": e2e-history-probe $e2e_name $s" Enter; done
  sleep 1
  for s in e2e-hist-login e2e-hist-bash; do tmux send-keys -t "=$s:" "exit" Enter; done
  i=0; while [ $i -lt 20 ] && { tmux has-session -t '=e2e-hist-login' 2>/dev/null || tmux has-session -t '=e2e-hist-bash' 2>/dev/null; }; do sleep 0.5; i=$((i + 1)); done
  [ $i -lt 20 ] && ok "history probe: both shells ran their command and exited" || { bad "history probe: a shell had not exited 10 s after exit"; for s in e2e-hist-login e2e-hist-bash; do tmux kill-session -t "=$s" 2>/dev/null; done; }
  for s in e2e-hist-bash e2e-hist-login; do
    m="e2e-history-probe $e2e_name $s"
    where=$(grep -r -l -a -F -- "$m" "$T/home" 2>/dev/null | sed "s|^$T/||" | tr '\n' ' ')
    home=$(cd "$HOME" && grep -l -a -F -- "$m" $e2e_hist 2>/dev/null | tr '\n' ' '); where=${where% }; home=${home% }
    case $s in
      e2e-hist-bash) [ -z "$home" ] && [ "$where" = home/sh_history ] && ok "history probe: bash -i keeps its history in the run's folder (HISTFILE), not the user's home" || bad "history probe: bash -i saved its history in: ${where:-no file of the run} ${home:+and in the home: $home}" ;;
      *)
        # Where the login shell must have saved the mark, so a probe whose mark was never saved cannot pass:
        # zsh on macOS by /etc/zshrc's HISTFILE=${ZDOTDIR:-$HOME}/.zsh_history, bash anywhere by HISTFILE.
        # Another shell, or zsh elsewhere (no system file names its history, and it saves none by default),
        # is only checked to have left nothing in the home.
        case $FAB_OS:${SHELL##*/} in macos:zsh) want=home/zdot/.zsh_history ;; *:bash) want=home/sh_history ;; *) want= ;; esac
        if [ -n "$want" ]; then
          [ -z "$home" ] && [ "$where" = "$want" ] && ok "history probe: a login shell on the run's server (${SHELL##*/}) saves its history in the run's folder ($want), not the user's home" || bad "history probe: a login shell on the run's server (${SHELL##*/}) saved its history in: ${where:-no file of the run} ${home:+and in the home: $home}. $e2e_hist_hint"
        else
          [ -z "$home" ] && ok "history probe: a login shell on the run's server (${SHELL##*/}) keeps its history in the run's folder or none (${where:-none}), not the user's home" || bad "history probe: a login shell on the run's server saved its history in the user's home: $home. $e2e_hist_hint"
        fi ;;
    esac
  done
}
# gnu_stat <folder>: puts a GNU-like stat in <folder>, to put first on PATH (#550), as Homebrew's coreutils
# with gnubin does on macOS. As GNU stat, it reads -f as file-system mode: given the macOS form
# (stat -f <format> -- <file>) it prints file-system details and exits 1. It answers -c <format> with what
# GNU stat prints: on macOS through the system stat, in that stat's own form; on Linux the stat on PATH
# is GNU's already. Anything else goes to the stat that was on PATH.
gnu_stat() {
  local real
  real=$(command -v stat) && mkdir -p "$1" || return 1
  printf '#!/bin/sh\nREAL=%s\nSOS=%s\n' "'$real'" "$FAB_OS" > "$1/stat"
  cat >> "$1/stat" <<'GNUSTATEOF'
case "$1" in
  -f) printf '  File: "%s"\n    ID: 0 Namelen: 255 Type: apfs\n' "$4"; exit 1 ;;
  -c) [ "$SOS" = macos ] || exec "$REAL" "$@"
      fmt=$(printf '%s' "$2" | sed 's/%h/%l/g; s/%s/%z/g; s/%a/%Lp/g'); shift 2; [ "${1:-}" = -- ] && shift
      exec /usr/bin/stat -f "$fmt" -- "$@" ;; # portable-ok: the stand-in answers GNU's form with the system's
esac
exec "$REAL" "$@"
GNUSTATEOF
  chmod +x "$1/stat"
}
# small_host_warn: the memory warning check rightly gives one team with the default limits on this host, or
# nothing. Under about 4.7 GB of RAM, the auto team limit (RAM minus the 25% reserve) is under a job of the
# default size and its claude (2.5 GB + 1.0 GB), and check says so (#490). 8 GB is the smallest host
# supported (#667), but the suite runs below it: a case that expects no warning from a team alone in its
# state root expects this one. Worked out from the rule the docs give (docs/design-resources.md, section 3),
# not from the code it checks, and from RAM as the platform layer reads it.
small_host_warn() {
  ruby -e 'r = Integer(ARGV[0][/\A[0-9]+/]); f = r - (r * 0.25).round
    g = f >= 1 << 30 ? format("%.1f GB", f / 1073741824.0) : "#{(f / 1048576.0).round} MB"
    puts "warning: memory: the team\x27s limit, #{g} (auto: #{g} / 1 team), is under the job limit plus the allowance for claude (2.5 GB + 1.0 GB): a job of the default size is stopped by the team\x27s limit before its own" if f < (5 << 29) + (1 << 30)' "$(ruby $SRC/lib/platform.rb ram)"
}
e2e_end=lib # the last line: test/e2e.sh checks that the file ran to here
