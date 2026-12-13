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
#   stops/<time>.txt  the record of each stop, owner-only.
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

  module_function

  def path(dir, name)
    File.join(dir, name)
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

  # The pid in the lock while a watcher holds it, else nil; :unknown in the moment between a watcher taking
  # the lock and writing its pid. A lock nobody holds is taken and let go at once.
  def running(dir)
    File.open(path(dir, 'watcher.lock'), File::RDONLY) do |f|
      return nil if f.flock(File::LOCK_EX | File::LOCK_NB)

      pid = f.read.to_s.strip
      pid =~ /\A[1-9][0-9]*\z/ ? pid.to_i : :unknown
    end
  rescue Errno::ENOENT
    nil
  end

  # key: value lines.
  def read_fields(file)
    File.readlines(file).each_with_object({}) do |l, h|
      k, v = l.chomp.split(': ', 2)
      h[k] = v if v
    end
  rescue SystemCallError
    {}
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

  def epoch_of(lstart)
    Time.strptime(lstart.to_s, LSTART).to_i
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
  def gone(pid, start, tick)
    Process.kill(0, pid)
    return nil unless (tick % START_EVERY).zero?

    now = Platform.proc_start(pid)
    return 'its pid is gone' if now.nil?

    now == start ? nil : "its pid #{pid} was taken by another process (started #{now}); found at a start-time check, which comes once a minute"
  rescue Errno::ESRCH
    'its pid is gone'
  rescue Errno::EPERM
    "its pid #{pid} belongs to another user's process: the server ended and the pid was reused"
  end

  # down's mark, if one was left for this server: written after the server started.
  def mark(dir, started)
    %w[down down.pending].each do |n|
      f = read_fields(path(dir, n))
      t = f['time'] && (Time.iso8601(f['time']).to_i rescue nil)
      return f.merge('state' => n) if t && started && t >= started
    end
    nil
  end

  def record(dir, srv, why, seen)
    started = epoch_of(srv['start'])
    m = mark(dir, started)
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
    write_file(path(dir, File.join('stops', "#{seen.utc.strftime('%Y%m%dT%H%M%SZ')}.txt")), lines.join("\n") + "\n")
  end

  # The watcher's own loop, after start has made it a daemon. Only the lock's file stays open.
  def run(dir)
    lock = File.open(path(dir, 'watcher.lock'), File::RDWR | File::CREAT, 0o600)
    exit 0 unless lock.flock(File::LOCK_EX | File::LOCK_NB)
    lock.truncate(0)
    lock.write("#{Process.pid}\n")
    lock.flush
    Signal.trap('HUP', 'IGNORE')
    srv = read_fields(path(dir, 'server'))
    pid = srv['pid'].to_i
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
      exit 0 if srv['mode'] == 'default' && (m = mark(dir, epoch_of(srv['start']))) && m['state'] == 'down'
    end
  rescue SystemCallError, IOError
    exit 0
  end

  def start(dir, socket, pid, mode, team)
    abort 'server_watch: the server pid must be a number' unless pid =~ /\A[1-9][0-9]*\z/
    abort "server_watch: the mode must be own or default, not #{mode}" unless %w[own default].include?(mode)
    lstart = Platform.proc_start(pid)
    abort "server_watch: no process has the pid #{pid}" unless lstart
    folder!(dir)
    return if running(dir)

    me = File.expand_path(__FILE__)
    fields = { 'pid' => pid, 'start' => lstart, 'socket' => socket, 'mode' => mode, 'team' => team }
    # Two ups at once may both get here: the second watcher finds the lock taken and ends. The server file
    # is the same for both, as they watch one server.
    write_file(path(dir, 'server'), fields.map { |k, v| "#{k}: #{v}\n" }.join)
    # The daemon: a new session, its folder /, its standard files /dev/null. Then it runs itself again with
    # every other file closed, so no file of up's (a lock, a pipe) stays open in it for days.
    Process.daemon
    exec(RbConfig.ruby, me, 'run', dir, close_others: true)
  end

  def notice(dir, now)
    srv = read_fields(path(dir, 'server'))
    return [] if srv.empty? || now == 'running'
    return [] if running(dir)

    started = epoch_of(srv['start'])
    recs = Dir.glob(File.join(dir, 'stops', '*.txt')).sort.reverse
    rec = recs.find do |r|
      f = read_fields(r)
      f['server pid'] == srv['pid'].to_s && f['server started'].to_s.start_with?(srv['start'].to_s)
    end
    if rec
      f = read_fields(rec)
      if f['class'] == 'expected'
        ["last stop: the team's tmux server was stopped by down at #{f['stopped']} (#{f['by'].to_s.sub(/\Adown, /, '')}; record: #{rec})"]
      else
        ["NOTICE the team's tmux server stopped unexpectedly at #{f['stopped']}, without down (record: #{rec})"]
      end
    else
      boot = Platform.boot_time
      if boot && started && boot > started
        ["NOTICE the team's tmux server is gone and no stop was recorded: the machine restarted at #{utc(Time.at(boot))}, after the server started at #{utc(Time.at(started))}"]
      else
        ["NOTICE the team's tmux server is gone and no stop was recorded: the watcher was not running when it stopped (server pid #{srv['pid']}, started #{srv['start']})"]
      end
    end
  end

  def set_mark(dir, what, who)
    case what
    when 'pending'
      write_file(path(dir, 'down.pending'), "time: #{utc(Time.now)}\nwho: #{who}\npid: #{Process.ppid}\n")
    when 'done'
      File.rename(path(dir, 'down.pending'), path(dir, 'down')) if File.exist?(path(dir, 'down.pending'))
    when 'clear'
      %w[down down.pending].each { |n| File.unlink(path(dir, n)) if File.exist?(path(dir, n)) }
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
