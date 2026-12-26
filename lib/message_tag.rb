# The message check's tag (#333, step C of #311): a seat's message to a teammate goes out with one added last line,
# made with the team key over the team, the sender's role, the time and the text. lib/message_tag.sh runs this file
# for each hook; see there for how it is called and what each hook does with a failure.
#
#   message_tag.rb tag <mode> <key file> <address folder> <team> <role> <tmux socket> <yes|no: auto mode set>
#                      [<session>=<role> ...]
#   message_tag.rb verify <key file>              the message on stdin; one line, verified or not and why
#   message_tag.rb record <address folder> <role> SessionStart: this seat's messaging address, in its record
#   message_tag.rb clear <address folder> <role>  SessionEnd: the record removed, if it is this session's
#   message_tag.rb notices <address folder> [<role>=<pid> ...]   status: each running seat's record as the hook reads it
#
# The tag line: [fabrikito tag v1 team=<team> role=<role> sent=<time> mac=<32 hex digits>]
# - The MAC is HMAC-SHA256 with the team key (OpenSSL::HMAC, in the system ruby), cut to 32 hex digits (128 bits).
#   The id a reader names a message by is its first ID_HEX digits, so a valid id is bound to the text by the key.
# - Its input is an encoding in which every field has a fixed format or its length first (input below), so no two
#   different sets of fields give the same bytes.
# - The time is UTC, to the second, in one format (TIME_FORMAT).
# - The text is its bytes, except Claude Code's rewrite of its own wrapper tag (canonical below).
# - A message that already ends in a tag line (a forwarded one) gets the sender's own after it: only the last line
#   is a message's tag.
# The key is read from its file at each call and held only in memory: never in a command line, the environment,
# or anything printed. The recipient and an age limit are not in the tag (#311).
#
# Every seat runs as the same OS user (#29): a seat's shell can read the key, so the tag guards against mistakes
# and outside sessions, not against a seat of the team (docs/messaging.md, "Tagged messages").
require 'json'
require 'openssl'

module MessageTag
  MAC_HEX = 32
  ID_HEX = 12
  KEY_BYTES = 32
  TIME_FORMAT = '%Y-%m-%dT%H:%M:%SZ'.freeze
  TIME_RE = /\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z/.freeze
  # The team and role as the launcher allows them (PREFIX_RE and ID_RE in lib/team_config.rb): no space, no "=",
  # no "]", so the line splits one way only.
  TEAM_RE = /\A[a-z0-9][a-z0-9-]*\z/.freeze
  ROLE_RE = /\A[a-z][a-z0-9]*\z/.freeze
  LINE_RE = /\A\[fabrikito tag v1 team=([a-z0-9][a-z0-9-]*) role=([a-z][a-z0-9]*) sent=(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ) mac=([0-9a-f]{32})\]\z/n.freeze
  # The permission modes the tag hook was checked in (#326, Claude Code 2.1.316), and the answer each needs: in
  # auto the changed input alone is not sent, so the hook also allows it; in the others the changed input alone is
  # sent. acceptEdits and dontAsk were checked live by QA on #877 (section 1): a changed input with no allow is sent
  # there, as in default (#915). plan was checked there too and is left out: it reviews the call as auto mode does,
  # so the changed input alone is not sent. In any other mode the hook changes nothing (lib/team_config.rb refuses
  # the check for a seat set to one). The allow is given only to a seat its team file sets to auto (tag_hook).
  ALLOW_MODES = %w[auto].freeze
  INPUT_MODES = %w[bypassPermissions default auto acceptEdits dontAsk].freeze

  module_function

  # The text as the MAC covers it. Claude Code rewrites its own wrapper tag inside a message, so a peer cannot
  # close the wrapper early: </cross-session-message> arrives as <\/cross-session-message> and an opening
  # <cross-session-message as <\cross-session-message (#326, 3). So backslashes between the "<" and the tag's name
  # are dropped, in any case, and a forwarded message that quotes a wrapper verifies. Everything else is bytes.
  def canonical(text)
    text.b.gsub(%r{<\\+(?=/?cross-session-message)}ni, '<')
  end

  # What the MAC is made over: a version line, then each field with its length in bytes first, except the time,
  # whose format is fixed.
  def input(team, role, time, text)
    t = canonical(text)
    "fabrikito-tag-v1\n#{team.bytesize}:#{team}\n#{role.bytesize}:#{role}\n#{time}\n#{t.bytesize}:".b + t
  end

  def mac(key, team, role, time, text)
    OpenSSL::HMAC.hexdigest('SHA256', key, input(team, role, time, text))[0, MAC_HEX]
  end

  def line(key, team, role, time, text)
    "[fabrikito tag v1 team=#{team} role=#{role} sent=#{time} mac=#{mac(key, team, role, time, text)}]"
  end

  # The text with its tag as one added last line.
  def add(key, team, role, time, text)
    "#{text}\n#{line(key, team, role, time, text)}"
  end

  # [text, team, role, time, mac] when the last line of msg is a tag line, else nil.
  def split(msg)
    b = msg.b
    i = b.rindex("\n") or return nil
    m = LINE_RE.match(b[(i + 1)..-1]) or return nil
    [msg.byteslice(0, i), m[1], m[2], m[3], m[4]]
  end

  # Compares two strings of the same length in time that does not depend on where they differ.
  def same?(a, b)
    return false unless a.bytesize == b.bytesize

    a.bytes.zip(b.bytes).inject(0) { |acc, (x, y)| acc | (x ^ y) }.zero?
  end

  # [true, team, role, time, id] for a message whose last line is a tag made with this key over the rest, else
  # [false, why]: no tag line, or one that does not match (another key, or a changed text or field).
  def verify(key, msg)
    s = split(msg) or return [false, 'no tag']
    text, team, role, time, got = s
    return [false, 'tag does not match'] unless same?(mac(key, team, role, time, text), got)

    [true, team, role, time, got[0, ID_HEX]]
  end

  # The key, or raises with why it cannot be used. Its folder must be a real folder of this user's, for its owner
  # only, and the file is opened without following a link and without waiting on a FIFO; what was opened must be
  # this user's regular file, with one link, for its owner only, of KEY_BYTES: the tests check and up make on both
  # (key_problem in lib/team_config.rb), made again here because either can change after up (sec on #877). The key is
  # opened by its name in the folder tested (in_dir), as a record is, so a folder put at that path after the test is
  # never the one read (sec on #907).
  def read_key(path)
    dir = File.dirname(path)
    key = in_dir(dir) do |d|
      raise 'the key folder is not for its owner only' unless (d.mode & 0o077).zero?

      File.open(File.basename(path), File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |f|
        st = f.stat
        raise 'the key is not a regular file' unless st.file?
        raise "the key is not this user's" unless st.uid == Process.euid
        raise "the key has #{st.nlink} links" unless st.nlink == 1
        raise 'the key is not for its owner only' unless (st.mode & 0o077).zero?
        k = f.read(KEY_BYTES + 1).to_s
        raise "the key is not #{KEY_BYTES} bytes" unless k.bytesize == KEY_BYTES

        k
      end
    end
    return key if key

    # in_dir refused the folder: say why, from a second look. If that finds nothing wrong, the folder changed
    # between in_dir's test and its entry.
    d = File.lstat(dir)
    raise 'the key folder is a symlink' if d.symlink?
    raise 'the key folder is not a folder' unless d.directory?
    raise "the key folder is not this user's" unless d.uid == Process.euid

    raise 'the key folder changed while it was read'
  rescue Errno::ENOENT
    raise 'there is no team key'
  rescue Errno::ELOOP, Errno::EMLINK
    raise 'the key is a symlink'
  rescue SystemCallError => e
    raise "the key could not be read (#{e.class.name.sub('Errno::', '')})"
  end

  RECORD_MAX = 4096

  # Runs the block with dir, a real folder of this user's, as the current folder, and returns the block's value; nil
  # when dir is a link or not this user's folder. The folder entered must be the one tested (the same device and
  # inode), so a file the block opens by its name alone is in that folder, whatever is put at dir's path meanwhile:
  # one step, where an lstat of the folder and then an open by the whole path are two (sec on #877). The block gets
  # the folder's lstat. ruby 2.6 has no openat; the hooks are short-lived processes of their own, so changing their
  # current folder for the block is safe.
  def in_dir(dir)
    d = File.lstat(dir)
    return nil unless d.directory? && d.uid == Process.euid

    # Dir.chdir with a block reads the current folder first (getcwd), to go back to it after the block. A process
    # whose current folder was removed (a hook of a seat whose worktree was deleted under it) would fail there and
    # take a record that is there as none (tl on #907), so it starts from / instead. The hooks and status give this
    # module whole paths, so nothing else of theirs reads the current folder.
    begin
      Dir.pwd
    rescue SystemCallError
      Dir.chdir('/')
    end
    Dir.chdir(dir) do
      c = File.stat('.')
      # What was entered is a folder of this user's too, whatever the device and inode say (tl on #907).
      return nil unless c.directory? && c.uid == Process.euid && c.dev == d.dev && c.ino == d.ino

      yield d
    end
  end

  # [[address, time], nil, stat] for the record <role> in the current folder (in_dir), else [nil, [kind, why]]. Opened
  # without following a link and without waiting on a FIFO; what was opened must be a regular file of this user's
  # with one link and at most RECORD_MAX bytes, read to that limit, which holds even if the file grew after the stat.
  # The stat is of the file read, so a caller that then acts on the name can check it still names that file.
  def record_here(role)
    File.open(role, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |f|
      st = f.stat
      return [nil, [:unread, 'it is not a regular file']] unless st.file?
      return [nil, [:unread, "it is not this user's"]] unless st.uid == Process.euid
      return [nil, [:unread, "it has #{st.nlink} links"]] unless st.nlink == 1

      s = st.size <= RECORD_MAX ? f.read(RECORD_MAX + 1).to_s : ''
      return [nil, [:unread, "it is over #{RECORD_MAX} bytes"]] if st.size > RECORD_MAX || s.bytesize > RECORD_MAX

      a, t = s.chomp.split("\t", 2)
      a && !a.empty? ? [[a, t], nil, st] : [nil, [:none, 'it holds no address']]
    end
  rescue Errno::ENOENT
    [nil, [:none, 'there is none']]
  rescue Errno::ELOOP, Errno::EMLINK
    [nil, [:unread, 'it is a symlink']]
  rescue SystemCallError => e
    [nil, [:unread, "it could not be read (#{e.class.name.sub('Errno::', '')})"]]
  end

  # An address record: <address folder>/<role>, one line, the address and the UTC time it was written, a tab apart.
  # [[address, time], nil], or [nil, [kind, why]]: :none when there is no record or it holds no address, :unread when
  # it is not one the tag hook reads (record_here), or the address folder is a link or not this user's folder: a
  # record is never read through a linked folder (in_dir).
  def record_why(dir, role)
    in_dir(dir) { record_here(role) } || [nil, [:unread, "the address folder is a link or not this user's folder"]]
  rescue Errno::ENOENT
    [nil, [:none, 'there is none']]
  rescue SystemCallError => e
    [nil, [:unread, "the address folder could not be read (#{e.class.name.sub('Errno::', '')})"]]
  end

  # [address, time], or nil for a record the tag hook does not read.
  def record(dir, role)
    record_why(dir, role)[0]
  end

  # The record's time, or nil when it is not exactly a time in TIME_FORMAT: one that does not match, or one ruby would
  # read as another (a month 13 raises, a February 30 becomes March 2), so a time that does not parse is never a
  # failure of the hook (#888).
  def record_time(t)
    return nil unless TIME_RE.match?(t.to_s)

    tm = Time.utc(t[0, 4].to_i, t[5, 2].to_i, t[8, 2].to_i, t[11, 2].to_i, t[14, 2].to_i, t[17, 2].to_i)
    tm.strftime(TIME_FORMAT) == t ? tm : nil
  rescue ArgumentError, RangeError
    nil
  end

  # This session's own messaging address as `to` names it: Claude Code gives a hook its socket's path in
  # CLAUDE_CODE_MESSAGING_SOCKET (#326), and a peer's `from` is that path after "uds:". nil when it is not set
  # or holds a control character.
  def own_address
    v = ENV['CLAUDE_CODE_MESSAGING_SOCKET'].to_s
    return nil if v.empty? || v.bytesize > 1024 || v =~ /[\x00-\x1f\x7f]/n

    v.start_with?('uds:') ? v : "uds:#{v}"
  end

  # [folder, process id] of a uds: address as Claude Code makes one, <folder>/<pid>.sock: the folder absolute,
  # with no empty, "." or ".." part, so one folder has one spelling. nil for any other address.
  def uds_parts(addr)
    m = %r{\Auds:(/[^\x00-\x1f\x7f]*)/([1-9][0-9]{0,9})\.sock\z}n.match(addr.to_s.b) or return nil
    return nil if m[1].split('/', -1).drop(1).any? { |p| p.empty? || p == '.' || p == '..' }

    [m[1], m[2]]
  end

  # The role of a seat whose record holds the address `to`, while the socket there is still the one the record was
  # written for: a socket of this user's, made no later than the record's time (Claude Code makes its socket before
  # its SessionStart hook runs, and keeps it for the session). A socket made later belongs to a process that came
  # after the record, such as one given the process id of a seat that ended without its SessionEnd hook; then, and
  # for a missing socket, a link or anything else at that path, no role: the fallback lookup decides.
  def recorded(dir, roles, to)
    uds_parts(to) or return nil
    roles.values.uniq.each do |r|
      next unless r =~ ROLE_RE

      a, t = record(dir, r)
      return r if a == to && socket_why(to, t).nil?
    end
    nil
  rescue SystemCallError
    nil
  end

  # nil when the socket at a recorded uds: address is the one the record was written for (recorded), else why not.
  def socket_why(to, t)
    made = record_time(t) or return 'its time is missing or does not parse'
    s = File.lstat(to.sub(/\Auds:/, ''))
    return "what is at that address is not a socket of this user's" unless s.socket? && s.uid == Process.euid
    return 'its socket was made after the record' if s.mtime.to_i > made.to_i

    nil
  rescue Errno::ENOENT, Errno::ENOTDIR
    'there is no socket at that address'
  rescue SystemCallError => e
    "its socket could not be read (#{e.class.name.sub('Errno::', '')})"
  end

  # status's address notices (sec on #877): for each running seat, given as <role>=<its claude's process id>, at most
  # one line of four tab-separated fields: the role, the kind, why, and the address. Kinds: none (no record, or one
  # with no address), unread (a record the tag hook does not read), other (an address that is not a uds: address with
  # that process id), untaken (one with that process id that the tag hook does not take: recorded's test, socket_why).
  # Nothing for a record the tag hook takes whose address is uds:<folder>/<that process id>.sock. The address is
  # printed only when it holds no control character, so the line stays four fields; status escapes it.
  def notices(dir, pairs)
    pairs.map do |p|
      role, pid = p.split('=', 2)
      next unless role.to_s =~ ROLE_RE && pid.to_s =~ /\A[1-9][0-9]{0,9}\z/

      rec, why = record_why(dir, role)
      next [role, why[0].to_s, why[1], ''] unless rec

      a, t = rec
      shown = a.b =~ /[\x00-\x1f\x7f]/n ? '' : a
      parts = uds_parts(a)
      next [role, 'other', '-', shown] unless parts && parts[1] == pid

      w = socket_why(a, t)
      w && [role, 'untaken', w, shown]
    end.compact.map { |f| f.join("\t") }
  end
end

# The fallback lookup of a uds: address (sec on #311, section 2): the address names the sender's claude by its
# process id; its tty, then the roster session whose pane has that tty. lib/log_message.sh's uds_role reads an
# address the same way, with the same 2s limit for both commands. Used only when no record vouches for the
# address (MessageTag.recorded), and narrower than uds_role, since here the answer decides a tag and, in auto mode,
# an allow: the address must be in the folder of this session's own address (Claude Code's socket folder), the
# whole folder and spelt the same, and its process must be a claude process itself, named as fabrikito's
# seat_claude_pid finds one, not any process on the seat's tty.
module MessageTagLookup
  module_function

  def now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # argv's output, or nil if it has not finished by the deadline (it is then killed, its group with it).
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
    out
  ensure
    [r, w].each { |io| io.close if io && !io.closed? }
    if pid
      (Process.kill('KILL', -pid) rescue nil)
      (Process.waitpid(pid) rescue nil)
    end
  end

  # nil when this session has no address of its own (CLAUDE_CODE_MESSAGING_SOCKET unset or empty): no folder to
  # hold the address to, so no lookup.
  def role(to, roles, sock, own)
    dir, pid = MessageTag.uds_parts(to)
    mine = MessageTag.uds_parts(own) or return nil
    return nil if pid.nil? || dir != mine[0] || sock.empty?

    deadline = now + 2
    tty, comm = run_until(['ps', '-o', 'tty=', '-o', 'comm=', '-p', pid], deadline).to_s.strip.split(/\s+/, 2)
    return nil if tty.to_s.empty? || tty.start_with?('?') || comm.to_s !~ %r{(\A|/)claude(\.exe)?\z}

    # Only a seat's own pane: the active pane of its session's current window, which is the pane fabrikito's
    # seat_claude_pid reads for a seat (display-message -t <session>:). Not a second window or pane the seat opens
    # (sec on #877). In list-panes -a each pane is listed with its own session, so window_active is that session's.
    panes = run_until(['tmux', '-S', sock, 'list-panes', '-a', '-F', '#{window_active}#{pane_active} #{pane_tty} #{session_name}'], deadline).to_s
    panes.each_line do |l|
      f, t, s = l.chomp.split(' ', 3)
      return roles[s] if f == '11' && t && s && File.basename(t) == File.basename(tty) && roles.key?(s)
    end
    nil
  rescue StandardError
    nil
  end
end

# The PreToolUse hook on SendMessage. Prints the hook's answer, or nothing, and exits 0 when it decided; any other
# exit is a failure, which lib/message_tag.sh turns into a deny in enforce. The decisions, in order:
# - Not a SendMessage call, no message (a call with notify_when_idle and no message), or a `to` that is not a
#   teammate: nothing, so the call goes out untouched with no decision (a subagent, an outside session).
# - A teammate: `to` is a roster session name (with or without a " [ref]"), an address recorded for a seat of
#   this team whose socket is still the one recorded (MessageTag.recorded), or a uds: address the fallback lookup
#   finds to be a roster seat's claude (MessageTagLookup).
# - The tag made: the whole input given, with only `message` changed (#326, 4.1: the answer replaces all of it),
#   with "allow" only in auto, where nothing is sent otherwise. The model is told nothing that holds the tag.
# - The tag not made (no key, a key that fails its tests, a mode the hook was not checked in, or auto mode in a
#   seat its team file does not set to auto): in warn, nothing, so the message goes out untagged; in enforce, a
#   deny with the reason, which the seat sees.
# `auto` is "yes" only for a seat its team file sets to auto mode: check refuses the tag for such a seat with a deny
# or ask rule on SendMessage, so the allow is given only where check has looked for one. A seat whose auto mode
# comes from Claude Code's own settings, or that is switched into it during the session, gets no allow.
def tag_hook(argv)
  mode, key_path, addr_dir, team, role, sock, auto, *pairs = argv
  # The settings pass warn or enforce only (the hook is not there with the mode off); any other mode is no answer,
  # so "the mode is not off" holds in the hook itself (tl on #877).
  return 0 unless %w[warn enforce].include?(mode)

  roles = {}
  pairs.each { |p| s, r = p.split('=', 2); roles[s] = r if s && r }
  j = JSON.parse(STDIN.read)
  return 0 unless j.is_a?(Hash) && j['tool_name'] == 'SendMessage'

  inp = j['tool_input']
  return 0 unless inp.is_a?(Hash)

  msg = inp['message']
  to = inp['to']
  return 0 unless msg.is_a?(String) && !msg.empty? && to.is_a?(String)

  name = to.sub(/ \[[^\]]*\]\z/, '')
  mate = roles[name]
  mate ||= MessageTag.recorded(addr_dir, roles, to)
  mate ||= MessageTagLookup.role(to, roles, sock.to_s, MessageTag.own_address)
  return 0 unless mate

  pm = j['permission_mode'].to_s
  why =
    if !(team =~ MessageTag::TEAM_RE && role =~ MessageTag::ROLE_RE) then 'the team or role cannot be put in a tag'
    elsif !MessageTag::INPUT_MODES.include?(pm) then "the permission mode #{pm.empty? ? '(none)' : pm} was not checked with the tag"
    elsif MessageTag::ALLOW_MODES.include?(pm) && auto != 'yes' then "the seat runs in #{pm} mode, which its team file does not set"
    end
  key = nil
  begin
    key = MessageTag.read_key(key_path) unless why
  rescue RuntimeError => e
    why = e.message
  end
  if why
    return 0 unless mode == 'enforce'

    puts JSON.generate('hookSpecificOutput' => { 'hookEventName' => 'PreToolUse', 'permissionDecision' => 'deny',
                                                 'permissionDecisionReason' => "fabrikito: this message to a teammate was not sent: its tag could not be made (#{why}), and message_check is enforce" })
    return 0
  end
  time = Time.now.utc.strftime(MessageTag::TIME_FORMAT)
  out = { 'hookEventName' => 'PreToolUse', 'updatedInput' => inp.merge('message' => MessageTag.add(key, team, role, time, msg)) }
  key = nil
  if MessageTag::ALLOW_MODES.include?(pm)
    out['permissionDecision'] = 'allow'
    out['permissionDecisionReason'] = 'fabrikito: a message to a teammate, tagged by the team\'s message check'
  end
  puts JSON.generate('hookSpecificOutput' => out)
  0
end

# SessionStart: the record of this seat's messaging address, written to a new file and renamed into place, as the
# watcher writes its files: a link planted at the record's path is replaced, never written through. The folder is
# made owner-only if it is not there, brought to owner-only if it is, and must be a real folder of this user's. Only the address and the time: never
# CLAUDE_CODE_MESSAGING_TOKEN, which the launcher removes from every install (#164). Prints nothing (a
# SessionStart hook's output goes to the seat's context).
def record_hook(argv)
  dir, role = argv
  (STDIN.read rescue nil) # the hook input, which this hook does not need
  return 1 unless role.to_s =~ MessageTag::ROLE_RE

  a = MessageTag.own_address or return 0
  begin
    # Owner-only, as the rest of the state folder is: the address is not secret, but every reader is this user.
    Dir.mkdir(dir, 0o700)
  rescue Errno::EEXIST
    nil
  end
  # In the folder tested, by relative names (MessageTag.in_dir): nothing when it is a link or not this user's folder.
  done = MessageTag.in_dir(dir) do |st|
    # A folder that was already there is brought to owner-only as a new one is made, or no record is written there
    # (tl on #877).
    unless (st.mode & 0o077).zero?
      File.chmod(0o700, '.')
      return 1 unless (File.stat('.').mode & 0o077).zero?
    end
    tmp = ".#{role}.#{Process.pid}.#{rand(1 << 32).to_s(16)}.tmp"
    made = false
    begin
      File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |f|
        made = true
        f.write("#{a}\t#{Time.now.utc.strftime(MessageTag::TIME_FORMAT)}\n")
      end
      File.rename(tmp, role)
      made = false
    ensure
      (File.unlink(tmp) rescue nil) if made
    end
    0
  end
  done || 1
end

# SessionEnd: the record removed when it holds this session's address, so an ended session's process id is not
# left to name a teammate (sec on #311, section 2). Not for /clear, after which the same process goes on with the
# same address and records it again. A link at the record's path is removed, whatever it names, and never followed:
# only the SessionStart hook's rename puts a record there (sec on #877). In the folder tested (MessageTag.in_dir).
def clear_hook(argv)
  dir, role = argv
  return 1 unless role.to_s =~ MessageTag::ROLE_RE

  j = (JSON.parse(STDIN.read) rescue nil)
  return 0 if j.is_a?(Hash) && j['reason'] == 'clear'

  # The session's own address. Claude Code 2.1.316 gives this hook no CLAUDE_CODE_MESSAGING_SOCKET (qa2's live run on
  # #877), but it has CLAUDE_PID, the claude's process id, which is the number in the session's own address: without
  # the variable, a record whose uds: address holds that number is this session's.
  a = MessageTag.own_address
  pid = ENV['CLAUDE_PID'].to_s
  return 0 unless a || pid =~ /\A[1-9][0-9]{0,9}\z/

  MessageTag.in_dir(dir) do
    if File.symlink?(role)
      File.unlink(role)
    else
      r, _, st = MessageTag.record_here(role)
      mine = r && (a ? r[0] == a : (MessageTag.uds_parts(r[0]) || [])[1] == pid)
      # Only while the name still holds the file read: a SessionStart hook's rename in between puts a fresh record
      # there, which stays (tl on #907). The rest of the gap, from this lstat to the unlink, has no closer in ruby 2.6.
      now = mine && (File.lstat(role) rescue nil)
      File.unlink(role) if now && now.dev == st.dev && now.ino == st.ino
    end
  end
  0
rescue SystemCallError
  1
end

# status's address notices (MessageTag.notices), one line each.
def notices_cli(argv)
  dir, *pairs = argv
  puts MessageTag.notices(dir.to_s, pairs)
  0
end

def verify_cli(argv)
  key = MessageTag.read_key(argv[0])
  ok, *rest = MessageTag.verify(key, STDIN.read)
  key = nil
  if ok
    team, role, time, id = rest
    puts "verified team=#{team} role=#{role} sent=#{time} id=#{id}"
    0
  else
    puts "not verified: #{rest[0]}"
    1
  end
rescue RuntimeError => e
  puts "not verified: #{e.message}"
  1
end

if $PROGRAM_NAME == __FILE__
  cmd, *rest = ARGV
  exit(case cmd
       when 'tag' then tag_hook(rest)
       when 'record' then record_hook(rest)
       when 'clear' then clear_hook(rest)
       when 'verify' then verify_cli(rest)
       when 'notices' then notices_cli(rest)
       else 2
       end)
end
