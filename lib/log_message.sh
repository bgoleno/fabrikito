#!/usr/bin/env bash
#
# PostToolUse and PostToolUseFailure hook on SendMessage that fabrikito puts in every seat's
# generated settings (#39). It appends one line per native message to the team's messages.log in
# say's format (docs/messaging.md, "The message log"): time, sender role, recipient, outcome, message.
#
#   log_message.sh [--tmux-socket=<path>] <log file> <sender role> [--triage=<role>,...] [--message-tag=<team>] [<session>=<role> ...]
#
# The hook input (JSON) arrives on stdin: tool_input.to and tool_input.message, and tool_response
# (PostToolUse) or error (PostToolUseFailure). The outcome is "sent" when SendMessage put the message
# in the receiver's inbox, and NOT-SENT when it returned success false or failed. The recipient is
# written as a role id when it names a roster seat's session (with or without a " [ref]"), or when
# it is a uds: address whose process runs in a roster seat's pane; anything else is written as given.
# A call with notify_when_idle and no message sends nothing: its outcome is NOTIFY-WHEN-IDLE and its
# message the placeholder "<no message: notify when idle>" (#247).
# A message or recipient that is not a string is written as its JSON text. Input that cannot be read
# at all is still recorded, as a line with recipient "?", outcome UNREADABLE and a placeholder message:
# the hook runs only on SendMessage, so a message was sent, and the log should say so.
#
# A message to or from a role that holds the triage record folder is written without its body: the
# marker "[body not logged: <role>]" stands in for the text, the other fields are as always (#227).
# --triage= names those roles (#492), from the same source check prints (roles.<id>.triage, #343); it
# can name none. Without the argument (settings written before #492) the role is sec, as before. So is a message to a uds: address
# that did not resolve to a roster seat, with the marker "[body not logged: unresolved address]".
#
# The message is the sender's to choose, so every field is escaped exactly as say's log_field does:
# a message cannot split or forge a log line, or drive the terminal that reads the log. The message
# goes into messages.log and nowhere else. The script never touches the message or the tool result:
# it prints nothing and exits 0 whatever happens, so a log it cannot write costs a line, not the
# message. The hook's own timeout (5s) is a backstop; the uds: lookup gives up after 2s by itself.
#
# A line the hook does not write leaves a trace (#303): one line in messages-trace.log, beside the log,
# of four tab-separated fields: the time, the sender role, why, and a detail cut to 200 characters. Why is
# one of no-folder (the log's folder is not a directory: the trace, which goes in that folder, is then
# dropped too), not-regular-file (what is at the log is not a regular file with one link), error (opening
# or writing raised: the class, and for a system error its message, which names the log's path),
# not-sendmessage (the input names another tool), signal (ruby was ended by a signal), and ruby-failed
# (ruby exited with a status other than 0 without writing either line, or did not start: its status and
# the first line of its error output). Never the message, the recipient or the tool response: a message
# to or from a security seat keeps its body out of every file (#227). The trace is written under the
# log's guards, and one that cannot be written is dropped: the hook still prints nothing and exits 0.
set -u
# --tmux-socket=<path> first: the team's own server (sessions.tmux_server: own, #320), named by the settings
# fabrikito writes, so the lookup does not depend on TMUX in the seat's environment.
given=
case ${1:-} in --tmux-socket=*) given=${1#--tmux-socket=}; shift ;; esac
log=${1:-} from=${2:-}
[ -n "$log" ] && [ -n "$from" ] || exit 0
shift 2
# The tmux socket the uds: lookup names with -S (#319): the one given, else the one a plain tmux call from
# this seat reaches, by the launcher's own rule (lib/tmux_socket.sh). tmux follows its links itself. Its folder
# is made and checked first as tmux does without -S (tmux_socket_dir_ready). When the rule cannot be loaded, or
# tmux would refuse the folder, the lookup is skipped, and the address is written as given, its body withheld.
sock=
if [ -n "$given" ]; then
  sock=$given
elif . "${0%/*}/platform.sh" 2>/dev/null && . "${0%/*}/tmux_socket.sh" 2>/dev/null; then
  sock=$(tmux_socket_path; printf .); sock=${sock%.}
  sdir=$(tmux_socket_dir; printf .); sdir=${sdir%.}
  [ -z "$sdir" ] || tmux_socket_dir_ready "$sdir" 2>/dev/null || sock=
fi
# The source is ASCII (escapes, not characters): outside a UTF-8 locale ruby reads -e as US-ASCII.
# Its output goes nowhere; its error output and then its status are kept in err for the trace (#303).
# RUBYOPT is ignored (--disable=rubyopt, which ruby 2.6 has, #808): with -d in it ruby prints every exception
# it raises, rescued ones included, and a JSON parse error quotes the text it could not parse, so the first
# line of that output, which the trace keeps, could hold the tool response (sec on #802). It stops a -r there
# too, but not RUBYLIB or PATH, which still choose what a require loads and which ruby runs, as for any command.
err=$(exec 2>&1; ruby --disable-gems --disable=rubyopt -rjson -e '
  $tmux_sock, log, from, *pairs = ARGV
  # Every link resolved, as the launcher names it (real_path in fabrikito): the same path for one socket.
  $tmux_sock = (File.realpath($tmux_sock) rescue (File.join(File.realpath(File.dirname($tmux_sock)), File.basename($tmux_sock)) rescue $tmux_sock)) unless $tmux_sock.empty?
  triage = ["sec"]
  triage = pairs.shift.sub("--triage=", "").split(",") if pairs.first.to_s.start_with?("--triage=")
  # --message-tag=<team> (#333): with message_check not off, the tag hook adds one last line to a message to a
  # teammate, and this hook is given the changed text (#326, 4.4). The log keeps the text as the seat wrote it: a
  # last line that is a tag of this team and this sender, made in this send (below), is taken off, with the newline
  # before it. A tag of anyone else stays, as text (a forwarded message keeps the tag it came with).
  tagteam = pairs.first.to_s.start_with?("--message-tag=") ? pairs.shift.sub("--message-tag=", "") : nil
  # How old, in seconds, a tag by the sender may be and still be one this send made (#888).
  TAG_AGE = 60
  roles = {}
  pairs.each { |p| s, r = p.split("=", 2); roles[s] = r if s && r }
  stamp = Time.now.strftime("%Y-%m-%dT%H:%M:%S")

  def field(s)
    s = s.to_s.dup.force_encoding("UTF-8")
    re = s.valid_encoding? ? /[\\\u0000-\u001f\u007f-\u009f\u034f\u115f\u1160\u180b-\u180f\u2028\u2029\u3164\uffa0\u{13439}-\u{1343f}\u{e0000}-\u{e007f}[\p{Cf}&&[^\u0600-\u0605\u06dd\u070f\u0890\u0891\u08e2\u{110bd}\u{110cd}]]]/ : (s = s.b; /[\\\x00-\x1f\x7f-\xff]/n)
    esc = { "\\" => "\\\\", "\n" => "\\n", "\r" => "\\r", "\t" => "\\t" }
    s.gsub(re) { |c| esc[c] || c.bytes.map { |b| format("\\x%02X", b) }.join }
  end

  def now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # Runs argv with its output on a pipe, in a process group of its own, until the deadline. Returns
  # its output, or nil if it has not finished by then: it is then killed, its whole group with it,
  # and reaped. Not Timeout around a block-form IO.popen, which waits for the child with no limit
  # when it closes the pipe (tl review of #110: a hung tmux held the hook for 20s).
  def run_until(argv, deadline)
    r, w = IO.pipe
    pid = Process.spawn(*argv, in: File::NULL, out: w, err: File::NULL, pgroup: true)
    w.close
    out = String.new
    loop do
      left = deadline - now
      return nil if left <= 0 || IO.select([r], nil, nil, left).nil?
      c = r.read_nonblock(65_536, exception: false)
      break if c.nil?
      out << c if c.is_a?(String)
    end
    until Process.waitpid(pid, Process::WNOHANG)
      return nil if now >= deadline
      sleep 0.01
    end
    pid = nil
    out.force_encoding("UTF-8")
  ensure
    [r, w].each { |io| io.close if io && !io.closed? }
    if pid
      (Process.kill("KILL", -pid) rescue nil)
      (Process.waitpid(pid) rescue nil)
    end
  end

  # The pane tty of each roster session, then the tty of the process named by a uds: address. Both
  # commands share one 2s limit.
  def uds_role(to, roles)
    pid = to[%r{\Auds:.*/(\d+)\.sock\z}, 1] or return nil
    deadline = now + 2
    tty = run_until(["ps", "-o", "tty=", "-p", pid], deadline).to_s.strip
    return nil if tty.empty? || tty.start_with?("?")
    return nil if $tmux_sock.empty?
    panes = run_until(["tmux", "-S", $tmux_sock, "list-panes", "-a", "-F", "\#{pane_tty} \#{session_name}"], deadline).to_s
    panes.each_line do |l|
      t, s = l.chomp.split(" ", 2)
      return roles[s] if t && s && File.basename(t) == File.basename(tty) && roles.key?(s)
    end
    nil
  rescue StandardError
    nil
  end

  # Ruby 2.6 json refuses a lone surrogate escape (a high half with no low half after it, or a low
  # half alone), which JSON.stringify writes for a JS string that holds one, so the whole line would
  # be lost (tl review of #110). Each lone one becomes \ufffd, U+FFFD. Escapes are matched left to
  # right, so a valid pair stays, and so does an escaped backslash followed by the text "ud800". Done
  # on the bytes, so input that is not valid UTF-8 still parses, and field escapes those bytes.
  def lone_surrogates_replaced(raw)
    raw.b.gsub(/\\u[dD][89abAB]\h\h\\u[dD][c-fC-F]\h\h|\\u[dD][89a-fA-F]\h\h|\\./mn) { |m| m.bytesize == 6 ? "\\ufffd" : m }.force_encoding("UTF-8")
  end

  # A field that is not a string is written as its JSON text; a missing one is empty.
  def text(x)
    return "" if x.nil?
    return x if x.is_a?(String)
    JSON.generate(x)
  rescue StandardError
    x.inspect
  end

  # One write in append mode, as say appends with >>: lines from both stay whole. Never through a
  # link at the log, or into anything there but a regular file (#194, as say): NOFOLLOW makes the
  # open fail on a symlink, NONBLOCK keeps it from waiting on a FIFO, and what was opened must be a
  # regular file with one link: a hard link passes the other two (tl and sec on #206). A refused
  # open raises, which costs the line, as any other failure here does. A log this creates is for the
  # owner only (0600, whatever the umask), as the one say creates is: it holds every message.
  # Returns nil when the line was written, else why not, as the trace names it (#303).
  def append(log, fields)
    return ["no-folder", ""] unless File.directory?(File.dirname(log))
    File.open(log, File::WRONLY | File::APPEND | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600) do |f|
      st = f.stat
      return ["not-regular-file", "#{st.ftype}, #{st.nlink} links"] unless st.file? && st.nlink == 1
      f.write(fields.join("\t") + "\n")
    end
    nil
  end

  # The trace of a line not written (#303), beside the log and under the same guards. The detail is cut
  # before it is escaped, so an escape is never cut in two. A trace that cannot be written is dropped.
  def trace(log, stamp, from, why, detail)
    append(File.join(File.dirname(log), "messages-trace.log"), [stamp, field(from), why, field(detail.to_s[0, 200])])
  rescue StandardError
    nil
  end

  # The rest runs inside this begin, so whatever stops it is traced (the rescues at the end).
  begin
  j = (JSON.parse(lone_surrogates_replaced(STDIN.read)) rescue nil)
  unless j.is_a?(Hash)
    why = append(log, [stamp, field(from), "?", "UNREADABLE", "<hook input could not be read>"])
    trace(log, stamp, from, *why) if why
    exit 0
  end
  unless j["tool_name"] == "SendMessage"
    trace(log, stamp, from, "not-sendmessage", "tool_name #{j.key?("tool_name") ? text(j["tool_name"]) : "(none)"}")
    exit 0
  end
  inp = j["tool_input"].is_a?(Hash) ? j["tool_input"] : {}
  to = text(inp["to"])
  outcome =
    if j["hook_event_name"] == "PostToolUseFailure" then "NOT-SENT"
    else
      r = j["tool_response"]
      r = (JSON.parse(r) rescue r) if r.is_a?(String)
      r.is_a?(Hash) && r["success"] == false ? "NOT-SENT" : "sent"
    end
  # A call with notify_when_idle and no message sends nothing: it asks to be told when the receiver
  # is idle (#247). Logged as sent with an empty message it read as an empty message sent, so it is
  # written with a placeholder message, and as outcome NOTIFY-WHEN-IDLE when it succeeded (a failure
  # stays NOT-SENT). Only a missing or empty message with notify_when_idle exactly true counts; every
  # other call is logged as before, byte for byte. The sender cannot choose the outcome, so a
  # message that spells the placeholder cannot pass for a subscription.
  watch = inp["notify_when_idle"] == true && (inp["message"].nil? || inp["message"] == "")
  outcome = "NOTIFY-WHEN-IDLE" if watch && outcome == "sent"
  raw = text(inp["message"])
  name = to.sub(/ \[[^\]]*\]\z/, "")
  mate = roles[name] || uds_role(to, roles)
  rcpt = mate || to
  # The tag line is taken off only when this send made it (sec on #877): the recipient is a roster seat, as the tag
  # hook tags only a message to a teammate, and its time is that of this send, at most TAG_AGE seconds before now, as the
  # tag hook ran just before the send. An earlier tag by the sender that ends a text sent outside the roster, or
  # sent again later, stays. A send held longer than that (a permission prompt) keeps its tag line in the log too.
  if tagteam && mate && inp["message"].is_a?(String)
    head, sep, last = raw.b.rpartition("\n")
    tagre = /\A\[fabrikito tag v1 team=#{Regexp.escape(tagteam.b)} role=#{Regexp.escape(from.b)} sent=(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)Z mac=[0-9a-f]{32}\]\z/n
    m = sep == "\n" ? tagre.match(last) : nil
    sent = m ? (Time.utc(*m.captures.map(&:to_i)) rescue nil) : nil
    raw = head.force_encoding("UTF-8") if sent && (Time.now.to_i - sent.to_i).between?(-1, TAG_AGE)
  end
  msg = watch ? "<no message: notify when idle>" : field(raw)
  # A message to or from a security seat is logged without its body (#227): it can hold an unfixed
  # finding, which hard rule 5 keeps to sec and the EM, and the log is readable by more than they are
  # (the observer role, a copy kept elsewhere). The line keeps time, sender, recipient and outcome, so
  # the delivery checks read it as before. The test is on the resolved recipient and the sender, both
  # role ids, so a session name, a "[ref]" or a uds: address that resolves to sec is caught too. The
  # security seats are the roles that hold the triage record folder (--triage=, #492), sec by default.
  # The marker names the recipient when it is one, else the sender. A message to "all" (say) is not one
  # to sec: see docs/messaging.md, "The message log".
  held = [rcpt, from].find { |r| triage.include?(r) }
  msg = "[body not logged: #{field(held)}]" if held && !watch
  # Fail closed (sec on #227): a uds: address that did not resolve to a roster seat (the 2s lookup ran
  # out on a loaded host, or the sender is outside a roster pane) may still be one for sec, and replying to a
  # message by its from address is the usual way to answer sec. Its body is not written either. A named
  # recipient that is not on the roster is still logged in full, as before.
  msg = "[body not logged: unresolved address]" if rcpt == to && to.start_with?("uds:") && !watch && !held
  why = append(log, [stamp, field(from), field(rcpt), outcome, msg])
  trace(log, stamp, from, *why) if why
  # Whatever else stops the line is traced by its class (#303): a system error with its message too, which
  # names a path and the error; any other message could quote the input, so it is left out. A signal ruby
  # turns into an exception (INT, TERM, HUP and others) is traced as one, and the hook exits as usual.
  rescue SystemExit
    raise
  rescue SignalException => e
    trace(log, stamp, from, "signal", "SIG#{Signal.signame(e.signo)}")
  rescue Exception => e
    trace(log, stamp, from, "error", e.is_a?(SystemCallError) ? "#{e.class}: #{e.message}" : e.class.name)
  end
' -- "$sock" "$log" "$from" "$@" </dev/stdin >/dev/null; printf "\n%s" "$?")
# ruby's status and error output, kept for the trace (#303): ruby that did not exit 0 wrote neither the
# line nor its own trace. A signal that ends it (KILL) is not reported by this shell, so nothing is printed.
rc=${err##*$'\n'} err=${err%$'\n'*}
[ "$rc" = 0 ] && exit 0
. "${0%/*}/platform.sh" 2>/dev/null || exit 0
case $log in */*) tf=${log%/*}/messages-trace.log ;; *) tf=messages-trace.log ;; esac
# Each field as plain text: every byte outside printable ASCII (a tab, a newline, an escape) becomes ?, so the
# trace line stays one line of four fields and holds nothing that acts on a terminal. A backslash becomes \\, as
# ruby's field writes it (#808), so printf %b of a field cannot turn text such as \x1B into the byte. The cut
# comes before the doubling, as ruby's trace cuts before it escapes, so a \\ is never cut in two.
plain() { printf '%s' "$1" | LC_ALL=C tr -c ' -~' '?' | LC_ALL=C cut -c1-200 | LC_ALL=C sed 's/\\/\\\\/g'; }
if [ "$rc" -gt 128 ] && sig=$(kill -l $((rc - 128)) 2>/dev/null); then why=signal detail="SIG${sig#SIG}, ruby status $rc"
else why=ruby-failed detail="status $rc"; fi
[ -z "$err" ] || detail="$detail: ${err%%$'\n'*}"
# The log's guards in shell (as say's log_unsafe): no symlink, no FIFO, and a regular file with one link if
# it is there. The check and the append are two steps, as flush's are, so a link or a FIFO put at the trace in
# the moment between them is written through or waited on (up to the hook's timeout). say closed its own gap by
# appending through ruby (log_append, #803); this writer runs because ruby did not exit 0, so it does not count
# on ruby. docs/messaging.md (The message log) names the gap (#808).
[ -d "${tf%/*}" ] || [ "$tf" = messages-trace.log ] || exit 0
[ ! -L "$tf" ] && [ ! -p "$tf" ] || exit 0
[ ! -e "$tf" ] || { [ -f "$tf" ] && [ "$(fs_links "$tf")" = 1 ]; } || exit 0
(umask 077; printf '%s\t%s\t%s\t%s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$(plain "$from")" "$why" "$(plain "$detail")" >> "$tf") 2>/dev/null
exit 0
