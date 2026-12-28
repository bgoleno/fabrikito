#!/usr/bin/env ruby
# frozen_string_literal: true

# The watcher of a team's tmux server (#324; the design is on #310). While a team is up, one watcher per
# state folder checks, once a second, whether the server's pid is still there, and records the stop in the
# state folder when it is not: when it saw it, and whether down stopped it. It is started by up and runs
# on its own: a daemon (its own session, a child of no process of the team's, its folder /, its standard
# files /dev/null), so stopping the server, closing the terminal that ran up and a TERM to up's process group
# all leave it running. It makes no tmux call: a stuck server cannot hold it, and it watches a server the
# same way whether the team runs on a server of its own or on the default one.
#
# Its folder, <state>/watch (mode 700), holds:
#   watcher.lock    held (flock) by the running watcher for as long as it runs, with its pid in it. One
#                   watcher per folder: a second one that cannot take the lock ends at once. Whether one
#                   runs is read from the lock, so a reused pid is never taken for it.
#   server          what it watches: the server's pid and start time, the socket, the mode, the team file.
#   down.pending    down's mark, written before down stops the last of the team's seats; renamed to down
#   down            once they are stopped, removed if one is left. With it the stop is down's.
#   stops/<time>.txt  the record of each stop, owner-only; for an unexpected stop, with a snapshot of the matching
#                   processes after it (snapshot, #325). Every seat's settings deny editing this folder, and every
#                   seat but the EM reading stops/ (lib/team_config.rb).
# The server file and down's pending mark hold a pid, and with it this host's id (host:, Platform.host_id; #704):
# a state folder can be carried to another host, where that pid means nothing. One from another host is stale:
# notice says nothing of its server, and its mark does not count (foreign?). The lock is a flock, which no
# other host's process holds here, so a watcher.lock carried with the folder is free on arrival.
#
# What the record can say. tmux leaves its socket file whether the server ends in an orderly way (its last
# session closed, a kill-server, a TERM) or is killed outright or crashes (seen in tmux 3.8a, #324), so a
# stop without down's mark is one class: unexpected. The pid's start time is read again once a minute, so a
# pid reused by another process within the minute is found then.
#
#   ruby lib/server_watch.rb start <folder> <socket> <server pid> <own|default> <team file>
#        starts a watcher in the background unless one runs; returns at once
#   ruby lib/server_watch.rb running <folder>   the running watcher's pid (exit 0), or exit 1 when none runs
#   ruby lib/server_watch.rb notice <folder> <running|stopped>
#        what status and up say about the team's last stop, given whether a server runs for the team now
#   ruby lib/server_watch.rb mark <folder> pending|done|clear [<who>]   down's mark
# Written for Ruby 2.6 (macOS's system Ruby), and runs under 3.2.

require 'time'
require_relative 'platform'

module ServerWatch
  INTERVAL = 1        # seconds between two checks
  START_EVERY = 60    # checks between two reads of the pid's start time
  LSTART = '%a %b %d %H:%M:%S %Y'
  PENDING_FOR = 10   # seconds a pending mark counts for after it was written, once its down is gone
  UTC_MARK = ' UTC'  # ends a start time read in UTC (start_of)
  ENDING_WAIT = 5    # seconds start waits for a watcher that is ending (ending?) before it gives up

  module_function

  def path(dir, name)
    File.join(dir, name)
  end

  # This host's id, read once per process: the watcher's loop reads marks every second (run).
  def here
    @here = Platform.host_id unless defined?(@here)
    @here
  end

  # Whether a record's fields (the server file, a mark) were written on another host (#704).
  def foreign?(fields)
    Platform.foreign_host?(fields['host'], here)
  end

  # The folder, made owner-only. Refused when it is a link or not the user's: the record and the mark must
  # not be written through someone else's folder.
  def folder!(dir)
    [dir, path(dir, 'stops')].each do |d|
      begin
        Dir.mkdir(d, 0o700)
      rescue Errno::EEXIST
        nil # made already, or by a second up at the same moment
      end
      st = File.lstat(d)
      abort "server_watch: #{d} is not a folder of yours" if st.symlink? || !st.directory? || !st.owned?
      File.chmod(0o700, d) if (st.mode & 0o077) != 0
    end
  end

  # A file of the folder, opened as the project opens state files (#194, as lib/run_exclusive.rb does its lock):
  # never through a link (NOFOLLOW), never waiting on a FIFO (NONBLOCK), and only when it is a regular file.
  # nil when it is not there or is anything else (sec on #632).
  def open_regular(file, flags)
    f = File.open(file, flags | File::NOFOLLOW | File::NONBLOCK, 0o600)
    return f if f.stat.file?

    f.close
    nil
  rescue SystemCallError
    nil
  end

  # The pid in the lock while a watcher holds it, else nil; :unknown in the moment between a watcher taking
  # the lock and writing its pid. The probe takes a shared lock, so two probes never stand in each other's way,
  # and a watcher that starts while one probes retries its own lock (run) rather than giving up (tl on #632).
  def running(dir)
    f = open_regular(path(dir, 'watcher.lock'), File::RDONLY)
    return nil unless f

    begin
      return nil if f.flock(File::LOCK_SH | File::LOCK_NB)

      pid = f.read.to_s.strip
      pid =~ /\A[1-9][0-9]*\z/ ? pid.to_i : :unknown
    ensure
      f.close
    end
  end

  # key: value lines; a key given twice keeps its first value, so a line added after it cannot replace it (sec
  # on #632).
  def read_fields(file)
    f = open_regular(file, File::RDONLY)
    return {} unless f

    begin
      f.read(65_536).to_s.each_line.each_with_object({}) do |l, h|
        k, v = l.chomp.split(': ', 2)
        h[k] = v if v && !h.key?(k)
      end
    ensure
      f.close
    end
  rescue SystemCallError, IOError
    {}
  end

  # A value shown on one line, escaped as fabrikito's log_field escapes it: a backslash, a control character
  # and the characters that reorder text or hide (the zero-width ones and the bidi marks, #613) are written as
  # escapes (#561, #634). The class is log_field's, character for character (the Unicode format category but
  # the prepended concatenation marks, #653, and the other invisible characters of #619); a case in
  # test/e2e/watcher.sh compares the two on one value (tl and sec on #632), and one in test/e2e/say.sh every copy
  # of the class on every code point (#653), so they cannot drift apart.
  def esc(v)
    s = v.to_s.dup.force_encoding('UTF-8')
    re = if s.valid_encoding?
           /[\\\u0000-\u001f\u007f-\u009f\u034f\u115f\u1160\u180b-\u180f\u2028\u2029\u3164\uffa0\u{13439}-\u{1343f}\u{e0000}-\u{e007f}[\p{Cf}&&[^\u0600-\u0605\u06dd\u070f\u0890\u0891\u08e2\u{110bd}\u{110cd}]]]/
         else
           s = s.b
           /[\\\x00-\x1f\x7f-\xff]/n
         end
    m = { '\\' => '\\\\', "\n" => '\\n', "\r" => '\\r', "\t" => '\\t' }
    s.gsub(re) { |c| m[c] || c.bytes.map { |b| format('\\x%02X', b) }.join }
  end

  # A value that was escaped (esc) when it was written, such as the who of down's mark: shown with its
  # backslashes as they are, so `role a\nb` does not read `role a\\nb` (qa on #632), and only the runs between
  # them escaped, as fabrikito's die shows a message (#634). An edited file still shows no control, as every
  # character but the backslash goes through esc; a backslash is no terminal control.
  def esc_once(v)
    v.to_s.b.split('\\'.b, -1).map { |p| esc(p) }.join('\\')
  end

  # Written through a new file and a rename, owner-only, so a reader never sees half of it and a file
  # planted at the name is replaced, not written through.
  def write_file(file, text)
    tmp = "#{file}.#{Process.pid}"
    File.open(tmp, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |f| f.write(text) }
    File.rename(tmp, file)
  ensure
    File.unlink(tmp) if tmp && File.exist?(tmp)
  end

  def utc(t)
    t.utc.strftime('%Y-%m-%dT%H:%M:%SZ')
  end

  # A process's start time as the watcher writes it (#648): read from ps in UTC and marked so, so the same pid
  # gives the same text whatever TZ the writer and the reader have (the server file, down's mark). `like` is a
  # start time read from a file: one in the older form, a local time with no zone (written before #648), is
  # compared with the local time, as it was then; that holds when the reader's TZ is the writer's, as before.
  def start_of(pid, like = nil)
    return Platform.proc_start(pid) if like && !like.to_s.end_with?(UTC_MARK)

    s = Platform.proc_start(pid, 'UTC0')
    s && "#{s}#{UTC_MARK}"
  end

  # The epoch of a start time in either form: UTC when it says so, else the reader's local time.
  def epoch_of(lstart)
    s = lstart.to_s
    s.end_with?(UTC_MARK) ? Time.strptime(s, "#{LSTART} %Z").to_i : Time.strptime(s, LSTART).to_i
  rescue ArgumentError
    nil
  end

  def duration(secs)
    secs = 0 if secs.negative?
    d, r = secs.divmod(86_400)
    h, r = r.divmod(3600)
    m, s = r.divmod(60)
    (d.positive? ? "#{d}d " : '') + format('%dh %dm %ds', h, m, s)
  end

  # Whether the server is gone, and why when the cause is not plain: kill(pid, 0) fails with ESRCH when the
  # pid is not there, and with EPERM when it is another user's process, which the server, the user's, cannot
  # be: a reused pid (tl on #324). A pid of the user's whose start time changed is reused too.
  # A start time that cannot be read after kill(0) has just found the pid (ps could not run: a fork refused
  # under load) is no evidence either way, so it is not taken for a stop (sec2 on #632): the watcher reads it
  # again at the next start-time check, START_EVERY ticks later, and so on for as long as it stays unreadable,
  # with no limit. Meanwhile kill(0) runs every tick, so a server that ends is still recorded ('its pid is
  # gone'). If the start time never becomes readable, the one stop it cannot see is a pid that another process
  # of the user's took over: that is recorded at the first start-time check that reads it, with that time.
  def gone(pid, start, tick)
    Process.kill(0, pid)
    return nil unless (tick % START_EVERY).zero?

    now = start_of(pid, start)
    return nil if now.nil?

    now == start ? nil : "its pid #{pid} was taken by another process (started #{now}); found at a start-time check, which comes once a minute"
  rescue Errno::ESRCH
    'its pid is gone'
  rescue Errno::EPERM
    "its pid #{pid} belongs to another user's process: the server ended and the pid was reused"
  end

  # down's mark, if one was left while this watcher watched: written at or after `since`, the later of the
  # server's start and the watcher's own start (the server file's `watched`). A mark from an earlier down, or
  # from a down stopped part way, never counts for a later watcher (tl and sec on #632); start also removes
  # such marks.
  # A pending mark (down before its kills are done) counts only while the down that wrote it still runs, or
  # for a stop seen within PENDING_FOR seconds of it: a down killed outright, which no trap of its own can
  # catch, leaves one behind, and a later crash must not read as down's (qa on #632).
  # down.pending is read first: done renames it to down, so a rename between the two reads still finds down
  # (tl on #632).
  def mark(dir, since, seen = nil)
    %w[down.pending down].each do |n|
      f = read_fields(path(dir, n))
      t = f['time'] && (Time.iso8601(f['time']).to_i rescue nil)
      next unless t && since && t >= since
      next if foreign?(f)
      next if n == 'down.pending' && !writer_alive?(f['pid'], f['pid start']) && !(seen && seen.to_i - t <= PENDING_FOR)

      return f.merge('state' => n)
    end
    nil
  end

  # Whether the down that wrote a pending mark still runs: its pid is there and started when the writer did, so
  # a pid reused after a down killed outright is not taken for it (tl and sec on #632). A mark with no start
  # (ps failed when it was written) goes by the pid alone.
  def writer_alive?(pid, start)
    return false unless pid.to_s =~ /\A[1-9][0-9]*\z/

    Process.kill(0, pid.to_i)
    # A start time ps cannot read is not the writer's: unlike the server checks (gone, alive?), this one fails
    # closed, so a mark left by a down killed outright, whose pid another process took, counts only within
    # PENDING_FOR while ps cannot run, and a later crash is not taken for down's (sec and sec2 on #632).
    start.to_s.empty? || start_of(pid.to_i, start) == start
  rescue SystemCallError
    false
  end

  # The record that a run's seats may have started with no watcher of their own (sec on #696): start writes it
  # before anything else and removes it once a watcher watches the server, so an exit 3 (#648), or any other
  # failure of start, leaves it. down's mark stays then, for the last run's watcher, which ends at it.
  def unwatched!(dir)
    write_file(path(dir, 'unwatched'), "time: #{utc(Time.now)}\n")
  end

  def watched!(dir)
    f = path(dir, 'unwatched')
    File.unlink(f) if File.exist?(f) || File.symlink?(f)
  end

  # down's mark, when it says the last stop of the team's seats: a mark in state down (mark) that is later than
  # the record that seats started unwatched. A mark from before that record is a down before those seats, so a
  # later end of the server is not down's (sec on #696). A record whose time cannot be read counts as now: the
  # mark is then not taken, and notice says that no stop was recorded, the side that hides no crash.
  def last_down(dir, srv)
    m = mark(dir, since(srv))
    return nil unless m && m['state'] == 'down'

    f = path(dir, 'unwatched')
    return m unless File.exist?(f) || File.symlink?(f)

    u = read_fields(f)['time']
    u = (Time.iso8601(u).to_i rescue nil) if u
    t = (Time.iso8601(m['time']).to_i rescue nil)
    u && t && t > u ? m : nil
  end

  # The moment from which a mark counts for the watcher of this server file.
  def since(srv)
    started = epoch_of(srv['start'])
    watched = srv['watched'] && (Time.iso8601(srv['watched']).to_i rescue nil)
    [started, watched].compact.max
  end

  # Whether the server this file names still runs: its pid is there, is the user's, and started when the server
  # did. Used by notice, so a server that runs on is never said to be gone (tl on #632).
  def alive?(srv)
    pid = srv['pid'].to_i
    return false unless pid.positive?

    Process.kill(0, pid)
    # A start time ps cannot read is no evidence that the server is gone, as in gone (sec2 on #632).
    now = start_of(pid, srv['start'])
    now.nil? || now == srv['start']
  rescue SystemCallError
    false
  end

  # The process snapshot in the record of an unexpected stop (#325, the design on #310): the user's processes that
  # match, a moment after the stop. It shows what was running then, not who made the call: tmux logs no kill-server.
  SNAP_LIMIT = 5     # seconds for the whole snapshot: the listing, then the working folders in what is left
  SNAP_CMD = 300     # characters of a command line kept (bytes when it is not valid UTF-8), then ...
  SNAP_MAX = 200     # processes listed at most
  # factory.sh, the launcher's name before #261, is gone from 0.5.0 (#911), but a checkout of 0.4.0 or earlier on the
  # same host still runs under it, and its tmux calls can stop a server too.
  SNAP_NAMES = %w[tmux fabrikito factory.sh e2e.sh live-env.sh].freeze
  SNAP_SHELLS = %w[sh bash zsh dash ksh ruby perl env].freeze

  # Whether a process matches, on its command and its first arguments, never the whole line (#310): every seat's
  # claude carries its whole prompt as one argument, and the prompt names tmux. The command is the first word's
  # base name (Linux's tmux server calls itself "tmux: server", hence the colon dropped); under a shell or an
  # interpreter (a stand-in tmux is a script), it is the first word after the shell's options and, for env, its
  # NAME=value words. A process also matches when one of the three words after that names the socket. Words are
  # split at spaces, so a command whose path holds a space is matched by its first word only.
  def snap_match?(args, socket)
    w = args.to_s.split(' ')
    cmd = File.basename(w.shift.to_s).sub(/:\z/, '')
    if SNAP_SHELLS.include?(cmd)
      skip = false
      w = w.drop_while do |x|
        s = skip || x.start_with?('-') || (cmd == 'env' && x.include?('='))
        skip = cmd == 'env' && %w[-u -C -S].include?(x)
        s
      end
      cmd = File.basename(w.shift.to_s)
    end
    return true if SNAP_NAMES.include?(cmd)

    s = socket.to_s
    !s.empty? && w.first(3).any? { |x| x == s || x.end_with?("=#{s}") || x == "-S#{s}" }
  end

  # The snapshot's lines: a header line, then one line per process (pid, parent pid, start in UTC, working folder,
  # the command line cut), each value escaped (esc). Never the environment. A field that cannot be read is ?.
  # A listing that does not end within SNAP_LIMIT, or fails, gives one line saying so.
  def snapshot(socket, limit = SNAP_LIMIT)
    snapshot_lines(socket, limit)
  rescue StandardError => e
    # The watcher runs unattended between the two writes of the record: an error here costs the snapshot, never
    # the watcher, and the record says so.
    ["processes: not listed: the snapshot failed (#{esc(e.class.name)})"]
  end

  def snapshot_lines(socket, limit)
    deadline = Time.now + limit
    procs = Platform.processes(limit)
    return ["processes: not listed: the process listing did not finish within #{limit} s"] if procs == :timeout
    return ['processes: not listed: ps could not run or failed'] unless procs.is_a?(Array)

    hits = procs.select { |_, _, _, args| snap_match?(args, socket) }
    return ['processes: none of the user\'s processes matched'] if hits.empty?

    shown = hits.first(SNAP_MAX)
    left = deadline - Time.now
    cwds = left.positive? ? Platform.proc_cwds(shown.map(&:first), left) : {}
    head = "processes: #{hits.size} of the user's processes matched (the command is tmux, the launcher, the e2e test or " \
           'test/live-env.sh, or its first arguments name the socket), seen a moment after the stop, not who made the ' \
           "call; each: pid, parent pid, start, working folder, the command line cut to #{SNAP_CMD} characters"
    lines = [head] + shown.map do |pid, ppid, start, args|
      "  #{pid} parent #{ppid}, started #{esc(start)}, in #{cwds[pid] ? esc(cwds[pid]) : '?'}: #{esc(snap_cut(args))}"
    end
    lines << "  and #{hits.size - SNAP_MAX} more, not listed" if hits.size > SNAP_MAX
    lines
  end

  # A command line cut to SNAP_CMD characters, or bytes when it is not valid UTF-8, with ... after a cut.
  def snap_cut(args)
    s = args.to_s.dup.force_encoding('UTF-8')
    s = s.b unless s.valid_encoding?
    s.length > SNAP_CMD ? "#{s[0, SNAP_CMD]}..." : s
  end

  # The record of a stop, written as soon as the stop is seen. For an unexpected stop the snapshot follows: the
  # record is written again, whole, with it, so a listing that hangs or fails, or a watcher that dies meanwhile,
  # leaves the record of when as it was (#325). An expected stop has no snapshot.
  def record(dir, srv, why, seen)
    file = path(dir, File.join('stops', "#{seen.utc.strftime('%Y%m%dT%H%M%SZ')}.txt"))
    text, expected = record_text(dir, srv, why, seen)
    write_file(file, text)
    return if expected

    # Joined as bytes: the record's values come from read_fields as binary, and a snapshot line can be UTF-8 with
    # a character outside ASCII (a Linux working folder such as /home/josé), which Ruby will not add to a binary
    # string holding a byte above 127 (tl on #903).
    write_file(file, text.b + snapshot(srv['socket']).join("\n").b + "\n")
  end

  def record_text(dir, srv, why, seen)
    started = epoch_of(srv['start'])
    m = mark(dir, since(srv), seen)
    exact = why == 'its pid is gone'
    lines = ["stopped: #{utc(seen)}"]
    lines << if exact
               "check interval: #{INTERVAL} s (the server stopped at most this long before the time above)"
             else
               "check interval: #{INTERVAL} s, and the pid's start time every #{START_EVERY} s (the server stopped at most #{START_EVERY} s before the time above)"
             end
    if m
      lines << 'class: expected'
      lines << "by: down, run by #{m['who'] || '?'} at #{m['time']}"
    else
      lines << 'class: unexpected'
      lines << 'by: not down: the server ended without down\'s mark. An orderly end (its last session closed, a kill-server, a TERM) and a kill or a crash cannot be told apart, as tmux leaves its socket file in each.'
    end
    lines << "seen: #{why}" unless exact
    lines << "socket: #{srv['socket']}"
    lines << "server pid: #{srv['pid']}"
    lines << "server started: #{srv['start']}#{started ? " (#{utc(Time.at(started))})" : ''}"
    lines << "ran for: #{started ? duration(seen.to_i - started) : '?'}"
    lines << "team file: #{srv['team']}"
    lines << "mode: #{srv['mode']}"
    [lines.join("\n") + "\n", !m.nil?]
  end

  # The watcher's own loop, after start has made it a daemon. Only the lock's file stays open. A probe of the
  # lock (running) holds it shared for a moment, so the lock is tried for up to two seconds before this watcher
  # takes another one's for taken and ends.
  def run(dir)
    lock = open_regular(path(dir, 'watcher.lock'), File::RDWR | File::CREAT)
    exit 0 unless lock
    got = false
    20.times do
      break if (got = lock.flock(File::LOCK_EX | File::LOCK_NB))

      sleep 0.1
    end
    exit 0 unless got
    lock.truncate(0)
    lock.write("#{Process.pid}\n")
    lock.flush
    Signal.trap('HUP', 'IGNORE')
    srv = read_fields(path(dir, 'server'))
    pid = srv['pid'].to_i
    from = since(srv)
    tick = 0
    loop do
      sleep INTERVAL
      tick += 1
      exit 0 unless File.directory?(dir)
      why = gone(pid, srv['start'], tick)
      if why
        record(dir, srv, why, Time.now)
        exit 0
      end
      # On the default server the team's seats are not the server's only sessions: once down has stopped
      # them the server may run on, and this watcher ends with nothing to record.
      exit 0 if srv['mode'] == 'default' && (m = mark(dir, from)) && m['state'] == 'down'
    end
  rescue SystemCallError, IOError
    exit 0
  end

  # Whether the running watcher is about to end, so start must wait for it rather than take it for the new
  # seats' (#648): it watches another server (own mode: down stopped that one, and up started this one), or,
  # on the default server, down's mark that ends it (run) is there.
  def ending?(dir, pid)
    old = read_fields(path(dir, 'server'))
    return true if old['pid'].to_s != pid.to_s

    m = old['mode'] == 'default' && mark(dir, since(old))
    m ? m['state'] == 'down' : false
  end

  def start(dir, socket, pid, mode, team)
    abort 'server_watch: the server pid must be a number' unless pid =~ /\A[1-9][0-9]*\z/
    abort "server_watch: the mode must be own or default, not #{mode}" unless %w[own default].include?(mode)
    folder!(dir)
    unwatched!(dir)
    lstart = start_of(pid)
    abort "server_watch: no process has the pid #{pid}" unless lstart
    if running(dir)
      # A watcher of this server that is not ending watches the new seats too.
      return watched!(dir) unless ending?(dir, pid)

      # An up right after down (#648): the watcher of the team's last run has not yet seen what ends it. It
      # does within a check or two, so it is waited for; one still running after ENDING_WAIT seconds is left
      # alone, and exit 3 tells the caller that no watcher runs for its seats, and why.
      # ending? is asked again on each poll: another up started at the same time may have started the new
      # watcher in the moment between the old one's end and this poll, and that one watches these seats too
      # (tl on #696).
      (ENDING_WAIT * 10).times do
        break unless running(dir) && ending?(dir, pid)

        sleep 0.1
      end
      if (old = running(dir))
        return watched!(dir) unless ending?(dir, pid)

        warn "server_watch: the watcher of the team's last run (pid #{old}) had not ended #{ENDING_WAIT} s later; none started"
        exit 3
      end
    end

    me = File.expand_path(__FILE__)
    fields = { 'pid' => pid, 'start' => lstart, 'watched' => utc(Time.now), 'socket' => socket, 'mode' => mode, 'team' => team }
    fields['host'] = here if here
    # Two ups at once may both get here: the second watcher finds the lock taken and ends. The server file
    # is the same for both, as they watch one server. Marks of an earlier down go: they were not written while
    # this watcher watched (tl and sec on #632).
    write_file(path(dir, 'server'), fields.map { |k, v| "#{k}: #{v}\n" }.join)
    set_mark(dir, 'clear', '')
    # With down's marks gone, no mark can be taken for the last stop; a daemon that then fails to start is
    # the watcher that was not running, as notice says.
    watched!(dir)
    # The daemon: a new session, its folder /, its standard files /dev/null. Then it runs itself again with
    # every other file closed, so no file of up's (a lock, a pipe) stays open in it for days.
    Process.daemon
    exec(RbConfig.ruby, me, 'run', dir, close_others: true)
  end

  # What status and up say about the last stop. Every value read from a file is escaped (esc), as fabrikito's
  # lines that show the state folder are (#634).
  def notice(dir, now)
    srv = read_fields(path(dir, 'server'))
    # A server file from another host names a server there: nothing here says whether or how it stopped.
    return [] if srv.empty? || now == 'running' || foreign?(srv)
    return [] if running(dir)

    if alive?(srv)
      m = last_down(dir, srv)
      return [] unless m

      return ["last stop: the team's seats were stopped by down at #{esc(m['time'])} (run by #{esc_once(m['who'])}); its tmux server runs on"]
    end
    started = epoch_of(srv['start'])
    recs = Dir.glob(File.join(dir, 'stops', '*.txt')).sort.reverse
    rec = recs.find do |r|
      f = read_fields(r)
      f['server pid'] == srv['pid'].to_s && f['server started'].to_s.start_with?(srv['start'].to_s)
    end
    if rec
      f = read_fields(rec)
      if f['class'] == 'expected'
        ["last stop: the team's tmux server was stopped by down at #{esc(f['stopped'])} (#{esc_once(f['by'].to_s.sub(/\Adown, /, ''))}; record: #{esc(rec)})"]
      else
        ["NOTICE the team's tmux server stopped unexpectedly at #{esc(f['stopped'])}, without down (record: #{esc(rec)})"]
      end
    elsif (m = last_down(dir, srv))
      # On the default server the watcher ends at down's mark, before the server does, so no record is
      # written: the mark says that down stopped the team, as a record does in own mode (#648), unless seats
      # started unwatched after it (last_down).
      ["last stop: the team's seats were stopped by down at #{esc(m['time'])} (run by #{esc_once(m['who'])}); its tmux server has since ended"]
    else
      boot = Platform.boot_time
      if boot && started && boot > started
        ["NOTICE the team's tmux server is gone and no stop was recorded: the machine restarted at #{utc(Time.at(boot))}, after the server started at #{utc(Time.at(started))}"]
      else
        ["NOTICE the team's tmux server is gone and no stop was recorded: the watcher was not running when it stopped (server pid #{esc(srv['pid'])}, started #{esc(srv['start'])})"]
      end
    end
  end

  def set_mark(dir, what, who)
    case what
    when 'pending'
      # who comes from TEAM_ROLE: escaped onto one line, so it cannot add a line of its own (sec on #632).
      # pid start: the writer's start time, read by writer_alive?.
      wstart = start_of(Process.ppid)
      write_file(path(dir, 'down.pending'),
                 "time: #{utc(Time.now)}\nwho: #{esc(who)}\npid: #{Process.ppid}\n#{wstart ? "pid start: #{wstart}\n" : ''}#{here ? "host: #{here}\n" : ''}")
    when 'done'
      File.rename(path(dir, 'down.pending'), path(dir, 'down')) if File.exist?(path(dir, 'down.pending'))
    when 'clear'
      %w[down down.pending].each do |n|
        File.unlink(path(dir, n)) if File.exist?(path(dir, n)) || File.symlink?(path(dir, n))
      end
    else
      abort "server_watch: mark takes pending, done or clear, not #{what}"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require 'rbconfig'
  cmd, dir, *rest = ARGV
  abort 'usage: server_watch.rb start|running|notice|mark <folder> ...' if dir.to_s.empty?
  case cmd
  when 'start'
    abort 'usage: server_watch.rb start <folder> <socket> <server pid> <own|default> <team file>' unless rest.size == 4
    ServerWatch.start(dir, *rest)
  when 'run'
    ServerWatch.run(dir)
  when 'running'
    pid = ServerWatch.running(dir)
    exit 1 unless pid
    exit 2 if pid == :unknown # running, its pid not written yet: nothing is printed, so nothing acts on it

    puts pid
  when 'notice'
    puts ServerWatch.notice(dir, rest[0].to_s)
  when 'mark'
    exit 0 unless File.directory?(dir)
    ServerWatch.set_mark(dir, rest[0].to_s, rest[1].to_s)
  else
    abort "server_watch: unknown command #{cmd}"
  end
end
