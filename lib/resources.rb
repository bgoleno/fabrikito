#!/usr/bin/env ruby
# frozen_string_literal: true

# The memory watcher (#423; the design is docs/design-resources.md, sections 4, 5 and 9). Not the watcher of the
# team's tmux server (lib/server_watch.rb, #324): this one runs in a tmux session of its own on the team's server,
# <prefix>-watch, which fabrikito's up starts (memw_ensure) and down stops with the team's last seat. Its record is
# <state>/resources.log, outside <state>/watch, which is the server watcher's folder.
#
# What it does: every limits.watch.interval it samples each seat's processes and tells a seat, once, when one of
# its jobs passes 80% of the job limit or the seat passes 80% of its own limit. A job past the job limit is
# stopped: TERM, then KILL at the first sample at least ten seconds later if it is still there. A seat past its
# limit, or the team past its own, loses its largest job, one a sample. A seat whose protected processes alone pass
# its limit is told, with the EM, to hand off and restart, and nothing of it is signalled; a team whose seats'
# protected processes alone pass its limit has no job stopped for it, and the EM is told. The seat and the EM (role em) are told of each stop,
# once in ten minutes for a job that comes back. A seat's private tmux server (one it started, found by its marker)
# counts toward it, and the team, with everything under it, and is never signalled: when it puts the seat past its
# limit, the seat and the EM are told to stop it. It is memory no stop can free, so it counts in both floors: the
# protected processes with the private servers past the seat's limit, or the team's, stop no job, nor do the
# servers being what puts the team past its limit; the EM is told. Not here (memory D): a detached job counted as its seat's by its marker or
# by the watcher's record of it (rules 2 and 3 of section 4), and max_age.
#
# Every signal goes through one function, signal, which checks each pid before it signals it: the pid still has
# the start time it was sampled with (one that exited or was reused is recorded and left), the kill guard under
# test, the pid still belongs to the seat, it is not protected, neither it nor anything under it is a tmux server,
# and it is this user's; then its start time again, just before kill. Under test (a guarded run: TMUX_GUARD_DIR is
# in its environment) that function is the kill guard of section 9: a pid counts as in the run only when it is
# under the run's root, the tmux server the watcher runs on, or the watcher saw it under that root in this run with
# the same start time, or its parent is the system's first process (it detached) and its marker names this run's
# state folder. It refuses any other, records the refusal in resources.log and in TMUX_GUARD_LOG, the file
# test/e2e.sh fails the run on, and signals nothing then. A root it cannot read refuses every signal.
#
# The marker, FABRIKITO_SEAT=<team state>:<role>, is the one variable the watcher reads of another process's
# environment (Platform.env_var), and only of a process the system's first process took: for the guard's rule 3,
# and to find a seat's private tmux servers. It logs and keeps nothing else of an environment.
#
# Which processes are a seat's (section 4, rule 1): those under the seat's pane process, the walk stopping at a
# tmux server (a seat's private server, and what runs under it, are not walked into: the server is found by its
# marker instead, and its subtree counted toward the seat, never as a job). The seat's protected
# processes are the chain from the pane's shell down to its claude: the launch script and the wrapper between
# them. Each other child of one of them roots a job, its whole subtree. A seat where no claude is found has no
# job: everything under its pane counts toward the seat, and nothing is named as a job.
#
# The team's server is read, and nothing on it is acted on (tl's conditions on #423): one function, tmux, runs
# tmux, always with -S the server the watcher runs on, and only list-panes and show-environment (TMUX_READS). A
# session is a seat only when its environment is this team's (TEAM_STATE_REAL or TEAM_STATE_HEX, TEAM_GITHUB)
# and its TEAM_ROLE is one of up's roles, taken from no session name; a session whose environment cannot be read,
# or that does not match, is no seat, and two sessions with one role make neither a seat. Notices go through
# fabrikito's own say, labelled [from fabrikito], which say takes only from this session (its sender check).
#
#   ruby lib/resources.rb watch
#        the watcher's loop, run in its session. It reads what up hands it from the session's environment, as data:
#        TEAM_WATCH_STATE (the team's state folder), TEAM_WATCH_INTERVAL (seconds), TEAM_WATCH_LIMITS (each seat's
#        limits in bytes, <role>:<seat>:<job>), TEAM_WATCH_TEAM (the team's limit in bytes; none: no team limit is
#        enforced), TEAM_STATE_REAL, TEAM_STATE_HEX, TEAM_GITHUB, and TEAM_SCRIPT and
#        TEAM_CONFIG for say. The server is the one tmux names in TMUX, the server the session runs on.
#   ruby lib/resources.rb footprint <pid>
#        the footprint the watcher samples for one process, in bytes, or "not sampled" (the footprint case).
#
# resources.log: one line per event, tab-separated: the time, the seat (- for the watcher's own lines), the
# process id, the executable's name, the size, and the action. A field is escaped as fabrikito's log_field escapes
# it (ServerWatch.esc, the same class: docs/design-resources.md section 4), so a line stays one line; a name is
# also cut to 64 characters. A process is named by its pid and its executable's name only, never its command line.
# Written for Ruby 2.6 (macOS's system Ruby), and runs under 3.2.

require 'time'
require_relative 'server_watch'
require_relative 'platform'

module Resources
  LOG = 'resources.log'
  # The only tmux commands the watcher runs; a case in test/e2e/resources.sh holds this file to them.
  TMUX_READS = %w[list-panes show-environment].freeze
  NAME_MAX = 64
  NOTICE_AT = 0.8
  # A notice say did not deliver is tried again after this many seconds, not at each interval: say writes a line
  # to messages.log, which the owner and the EM read, for each send it refuses, and a seat's box that holds text
  # refuses every one (#212), 720 lines an hour at the default interval (tl on #885). Ten minutes, the cadence
  # #423 gives a job that comes back.
  RETRY_AFTER = 600
  # A job still there this many seconds after its TERM gets a KILL, through the same checks.
  KILL_AFTER = 10
  # A job that is stopped again within this many seconds of its last notice is stopped with no new notice; the log
  # counts it (#423: one notice per ten minutes, with a count).
  STOP_NOTICE_EVERY = 600
  # The role the watcher tells of every stop and hand-off (TeamConfig's LOG_READER, the EM).
  EM = 'em'
  # The seat marker the launch script exports (section 4, rule 3): the one variable the watcher reads of another
  # process's environment.
  MARKER = 'FABRIKITO_SEAT'

  module_function

  # The log opened for one append, as the project opens state files (#194, as lib/server_watch.rb does): never
  # through a link (NOFOLLOW), never waiting on a FIFO (NONBLOCK), only a regular file with no second name (a hard
  # link would write the record into another file too, as say refuses for messages.log), owner-only when made.
  # nil when it cannot be opened so; the line is then lost, never written elsewhere.
  def open_log(state)
    f = File.open(File.join(state, LOG), File::WRONLY | File::APPEND | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600)
    st = f.stat
    return f if st.file? && st.nlink == 1

    f.close
    nil
  rescue SystemCallError
    nil
  end

  # A process's executable name as notices and the log show it: escaped with log_field's class, then cut to 64
  # characters, never inside an escape (section 4). '-' when there is none.
  def name_field(name)
    return '-' if name.nil? || name.empty?

    out = +''
    ServerWatch.esc(name).scan(/\\x[0-9A-F]{2}|\\.|./m) do |u|
      break if out.length + u.length > NAME_MAX

      out << u
    end
    out
  end

  # One line in the log. Each field is escaped with log_field's class (ServerWatch.esc, the copy that
  # test/e2e/say.sh's #653 case holds equal to the others), the name through name_field, and the line is written
  # with one write.
  def log(state, seat, pid, name, size, action)
    line = [Time.now.strftime('%Y-%m-%dT%H:%M:%S'), seat, pid].map { |v| ServerWatch.esc(v) }
    line << (name == '-' ? '-' : name_field(name))
    line.concat([size, action].map { |v| ServerWatch.esc(v) })
    f = open_log(state)
    return unless f

    begin
      f.write(line.join("\t") + "\n")
    ensure
      f.close
    end
  end

  def fmt_size(b)
    b >= 1 << 30 ? format('%.1f GB', b / 1073741824.0) : "#{(b / 1048576.0).round} MB"
  end

  # The one function that runs tmux (tl on #423): always -S the team's server, and only a command of TMUX_READS.
  # The program is the server's own executable (config), not whatever tmux comes first on PATH. Its output, or nil
  # when tmux fails.
  def tmux(cfg, cmd, *args)
    raise ArgumentError, "resources: tmux #{cmd} is not one the memory watcher runs" unless TMUX_READS.include?(cmd)

    out = IO.popen([cfg[:tmux], '-S', cfg[:sock], cmd, *args], err: File::NULL, &:read)
    $?.success? ? out : nil
  rescue SystemCallError
    nil
  end

  # What up handed the watcher, from its environment; nil and a log line when a part is missing.
  def config(state)
    lim = {}
    ENV['TEAM_WATCH_LIMITS'].to_s.split(' ').each do |w|
      m = w.match(/\A([a-z0-9]+):([1-9][0-9]*):([1-9][0-9]*)\z/) or next
      lim[m[1]] = { seat: m[2].to_i, job: m[3].to_i }
    end
    # TMUX is <socket>,<server pid>,<session>: the server the session runs on, and its executable, read from the
    # process, is the tmux the watcher runs.
    sock, spid = ENV['TMUX'].to_s.split(',')
    bin = spid.to_s =~ /\A[1-9][0-9]*\z/ ? Platform.exe_path(spid.to_i) : nil
    bin = nil unless bin && File.basename(bin) == 'tmux'
    team = ENV['TEAM_WATCH_TEAM'].to_s =~ /\A[1-9][0-9]*\z/ ? ENV['TEAM_WATCH_TEAM'].to_i : nil
    cfg = { state: state, limits: lim, team: team, sock: sock.to_s, spid: spid.to_i, tmux: bin, real: ENV['TEAM_STATE_REAL'].to_s, hex: ENV['TEAM_STATE_HEX'].to_s,
            github: ENV['TEAM_GITHUB'].to_s, script: ENV['TEAM_SCRIPT'].to_s, conf: ENV['TEAM_CONFIG'].to_s }
    missing = []
    missing << 'TEAM_WATCH_LIMITS' if lim.empty?
    missing << 'TMUX (the server it runs on)' if cfg[:sock].empty?
    missing << 'the tmux server\'s executable (from the pid in TMUX)' unless bin
    missing << 'TEAM_STATE_REAL or TEAM_STATE_HEX' if cfg[:real].empty? && cfg[:hex].empty?
    missing << 'TEAM_GITHUB' if cfg[:github].empty?
    missing << 'TEAM_SCRIPT or TEAM_CONFIG' if cfg[:script].empty? || cfg[:conf].empty?
    return cfg if missing.empty?

    log(state, '-', '-', '-', '-', "memory watcher samples nothing: its session's environment lacks #{missing.join(', ')}")
    nil
  end

  # The role of the session with this id when it is one of this team's seats; :none when it is not, nil when its
  # environment cannot be read (no seat now, read again next time).
  def seat_role(cfg, sid)
    out = tmux(cfg, 'show-environment', '-t', sid) or return nil
    env = {}
    out.each_line do |l|
      k, v = l.chomp.split('=', 2)
      env[k] = v if v
    end
    state_ok = (!cfg[:hex].empty? && env['TEAM_STATE_HEX'] == cfg[:hex]) || (!cfg[:real].empty? && env['TEAM_STATE_REAL'] == cfg[:real])
    ok = state_ok && env['TEAM_GITHUB'] == cfg[:github] && cfg[:limits].key?(env['TEAM_ROLE'].to_s)
    ok ? env['TEAM_ROLE'] : :none
  end

  # { role => [pane pids] } of this team's seats now; nil when the server cannot be read. cache keeps each session
  # id's answer (ids are not reused while the server runs); a role two sessions claim is no seat.
  def seats(cfg, cache)
    out = tmux(cfg, 'list-panes', '-a', '-F', "\#{session_id}\t\#{pane_pid}") or return nil
    panes = Hash.new { |h, k| h[k] = [] }
    out.each_line do |l|
      sid, pid = l.chomp.split("\t", 2)
      panes[sid] << pid.to_i if sid =~ /\A\$[0-9]+\z/ && pid =~ /\A[1-9][0-9]*\z/
    end
    by_role = Hash.new { |h, k| h[k] = [] }
    panes.each do |sid, pids|
      r = cache.key?(sid) ? cache[sid] : (cache[sid] = seat_role(cfg, sid))
      cache.delete(sid) if r.nil?
      by_role[r] << [sid, pids] if r.is_a?(String)
    end
    by_role.each_with_object({}) { |(r, ss), h| h[r] = ss.size == 1 ? ss[0][1] : :twice }
  end

  def children_of(procs)
    procs.each_with_object(Hash.new { |h, k| h[k] = [] }) { |(pid, v), h| h[v[0]] << pid unless pid == v[0] }
  end

  def tmux_server?(pid)
    File.basename(Platform.exe_path(pid).to_s) == 'tmux'
  end

  def claude?(pid)
    File.basename(Platform.exe_path(pid).to_s) == 'claude'
  end

  # A process's seat marker, FABRIKITO_SEAT=<team state>:<role>, which the launch script exports (section 4, rule
  # 3), as [state, role] (bytes), or nil. Platform.env_var reads that variable and nothing else of the environment.
  def marker(pid)
    v = Platform.env_var(pid, MARKER) or return nil
    state, _, role = v.rpartition(':')
    state.empty? || role.empty? ? nil : [state, role]
  end

  # Whether a process whose parent is the system's first process (it detached) carries a marker naming this team's
  # state folder, by the real path up gives the watcher (TEAM_STATE_REAL). The role in it is returned, else nil.
  def our_marker(cfg, pid)
    return nil if cfg[:real].empty?

    m = marker(pid)
    m && m[0] == cfg[:real].b ? m[1] : nil
  end

  # { role => [pids] } of the seats' private tmux servers (section 4): a tmux server of this user's that the system's
  # first process took (a tmux server detaches at its start) and whose marker names this team's state folder and
  # one of its seats. The team's own server, the pid in TMUX, is never one. markers keeps each pid and start time's
  # answer, so a server's environment is read once; an entry whose process is gone is dropped.
  def private_servers(cfg, procs, markers)
    out = Hash.new { |h, k| h[k] = [] }
    first = Hash.new { |h, q| h[q] = Platform.first_process?(q) }
    live = {}
    procs.each do |p, v|
      next if p == cfg[:spid] || v[2] != Process.uid || !first[v[0]]

      k = "#{p}:#{v[3]}"
      live[k] = true
      unless markers.key?(k)
        role = tmux_server?(p) ? our_marker(cfg, p) : nil
        markers[k] = role && cfg[:limits].key?(role) ? role : nil
      end
      out[markers[k]] << p if markers[k]
    end
    markers.select! { |k, _| live.key?(k) }
    out
  end

  # The seat's processes under its pane pids, breadth first, the walk stopping at a tmux server (rule 1).
  def seat_procs(procs, kids, roots)
    seen = []
    queue = roots.select { |p| procs.key?(p) }
    until queue.empty?
      p = queue.shift
      next if seen.include?(p) || tmux_server?(p)

      seen << p
      queue.concat(kids[p])
    end
    seen
  end

  # [protected pids, { job root => its pids }] of a seat's processes: the chain from a pane pid to the
  # shallowest claude is protected, and each other child of a protected process roots a job. No claude: no job.
  def jobs_of(procs, kids, mine, roots)
    claude = mine.find { |p| claude?(p) }
    return [mine, {}] unless claude

    prot = []
    p = claude
    while p && mine.include?(p)
      prot << p
      break if roots.include?(p)

      p = procs[p][0]
    end
    jobs = {}
    prot.each do |q|
      kids[q].each do |c|
        next if prot.include?(c) || !mine.include?(c)

        jobs[c] = seat_procs(procs, kids, [c]) & mine
      end
    end
    [prot, jobs]
  end

  # Whether the pid no longer exists, is ending, or has ended and waits to be reaped (a zombie). kill -0 finds an
  # ending process or a zombie, but neither holds memory to read (Platform.exiting?). Another user's process (EPERM)
  # exists.
  def gone?(pid)
    Process.kill(0, pid)
    Platform.exiting?(pid)
  rescue Errno::ESRCH
    true
  rescue SystemCallError
    false
  end

  # The bytes of these pids' footprints, and how many could not be read.
  def total(pids)
    unread = 0
    sum = pids.inject(0) do |s, p|
      f = Platform.footprint(p)
      unread += 1 unless f
      s + (f || 0)
    end
    [sum, unread]
  end

  # One notice to a seat through fabrikito's say, as [from fabrikito]; [delivered?, say's last line].
  def tell(cfg, role, text)
    env = { 'TEAM_ROLE' => 'fabrikito' }
    out = IO.popen(env, [cfg[:script], '-c', cfg[:conf], 'say', role, text], err: %i[child out], &:read)
    [$?.success?, out.to_s.lines.last.to_s.strip]
  rescue SystemCallError => e
    [false, e.message]
  end

  # noted[key] is true once the notice is delivered, and the time to try it again after a refusal (RETRY_AFTER).
  def notify(cfg, noted, key, role, pid, name, size, what, text)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if noted[key] == true || (noted[key] && now < noted[key])

    ok, said = tell(cfg, role, text)
    noted[key] = ok || now + RETRY_AFTER
    log(cfg[:state], role, pid, name, fmt_size(size), ok ? "notice: #{what}" : "notice not delivered, tried again in #{RETRY_AFTER / 60} minutes: #{what}: #{said}")
  end

  # The watcher's set-up from its environment (watch calls it, and so does a case of test/e2e/resources.sh that
  # calls signal as the watcher does): config, then the kill guard, with a line in the log saying which. nil when
  # config is.
  def setup(state)
    cfg = config(state) or return nil
    cfg[:guard] = guard_setup
    g = cfg[:guard]
    log(state, '-', '-', '-', '-', if !g[:on]
                                     'kill guard: off (not a guarded run)'
                                   elsif g[:root]
                                     "kill guard: on, rooted at the tmux server, pid #{g[:root]} (started #{g[:root_start]})"
                                   else
                                     'kill guard: on, but its root, the tmux server in TMUX, could not be read: every signal is refused'
                                   end)
    cfg[:pending] = {}
    cfg[:stops] = {}
    cfg
  end

  # The kill guard (section 9), on in a guarded run only: TMUX_GUARD_DIR in the watcher's environment, which a
  # guarded up and test/e2e.sh put there and a team started normally never has (tl on #423, part 4). Its root is the
  # tmux server the watcher runs on (the pid in TMUX) with its start time, read once; one it cannot read leaves no
  # root, and every signal is refused.
  def guard_setup
    return { on: false } if ENV['TMUX_GUARD_DIR'].to_s.empty?

    spid = ENV['TMUX'].to_s.split(',')[1].to_s
    info = spid =~ /\A[1-9][0-9]*\z/ ? Platform.process_info(spid.to_i) : nil
    { on: true, root: info && spid.to_i, root_start: info && info[3], seen: {}, log: ENV['TMUX_GUARD_LOG'].to_s }
  end

  # Each sample records every process under the guard's root, by pid and start time, so a job that detaches (its
  # parent ends, and the system's first process or a subreaper takes it) still counts as in the run; an entry whose
  # pid no longer has that start is dropped.
  def guard_see(cfg, procs, kids)
    g = cfg[:guard]
    return unless g && g[:on]

    g[:seen].select! { |p, s| procs[p] && procs[p][3] == s }
    r = g[:root]
    return unless r && procs[r] && procs[r][3] == g[:root_start]

    # Every process under the root, at every sample: a job started after the first sample is a child of processes
    # already seen, so the walk goes on through them, recording only what is new (tl on #959).
    queue = kids[r].dup
    walked = {}
    until queue.empty?
      p = queue.shift
      next if walked[p]

      walked[p] = true
      g[:seen][p] = procs[p][3]
      queue.concat(kids[p])
    end
  end

  # nil when the guard lets the pid be signalled, else why it refuses it.
  def guard_refusal(cfg, pid, start, now)
    g = cfg[:guard]
    return nil unless g && g[:on]
    return 'the run\'s root, the tmux server in TMUX, could not be read' unless g[:root]

    p = pid
    4096.times do
      row = now[p] or break
      return nil if p == g[:root] && row[3] == g[:root_start]
      break if row[0] == p || row[0] <= 1

      p = row[0]
    end
    return nil if g[:seen][pid] == start
    # Rule 3 (tl's ruling 1 on #423, part 5): a detached process, its parent the system's first process, whose
    # marker names this run's state folder. The marker counts for no other process: a live parent decides.
    row = now[pid]
    return nil if row && Platform.first_process?(row[0]) && our_marker(cfg, pid)

    "outside the run: not under its root, the tmux server pid #{g[:root]}, not seen under it in this run, and not detached with this run's marker"
  end

  # A refusal of the guard: a line in TMUX_GUARD_LOG, the file the run fails on, then one in resources.log. Each write
  # is rescued by itself, so a log that cannot be written never keeps the other line from being written (tl on
  # #959), and the pid is refused whether or not either was.
  def guard_refuse(cfg, role, pid, start, name, why)
    path = cfg[:guard][:log]
    unless path.empty?
      begin
        File.open(path, File::WRONLY | File::APPEND | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600) do |f|
          f.write("kill-guard: refused pid #{pid} (started #{ServerWatch.esc(start)}): #{why}\n")
        end
      rescue SystemCallError, IOError
        nil
      end
    end
    begin
      log(cfg[:state], role, pid, name, '-', "kill guard: refused: #{why}")
    rescue SystemCallError, IOError
      nil
    end
  end

  # The seat's processes and protected ones, read now, for signal's checks.
  def seat_now(cfg, role, now, kids)
    s = seats(cfg, {}) or return nil
    roots = s[role]
    return nil unless roots.is_a?(Array)

    mine = seat_procs(now, kids, roots)
    prot, = jobs_of(now, kids, mine, roots)
    { mine: mine, prot: prot, roots: roots }
  end

  def subtree(now, kids, pid)
    out = []
    queue = [pid]
    until queue.empty?
      p = queue.shift
      next if out.include?(p)

      out << p
      queue.concat(kids[p])
    end
    out
  end

  # The checks before a pid is signalled, in tl's order (#423, part 4): :ok, :gone (it exited, or its pid was
  # reused, since it was sampled: recorded, not a refusal) or :refused (recorded, and by the guard in
  # TMUX_GUARD_LOG too). The start time is read again just before the kill itself (kill_one).
  def check(cfg, role, pid, start, name, now, kids, ctx)
    cur = Platform.process_info(pid)
    unless cur && cur[3] == start
      log(cfg[:state], role, pid, name, '-', 'not signalled: it exited, or its pid was reused, since it was sampled')
      return :gone
    end
    if (why = guard_refusal(cfg, pid, start, now))
      guard_refuse(cfg, role, pid, start, name, why)
      return :refused
    end
    ctx[:seat] = seat_now(cfg, role, now, kids) unless ctx.key?(:seat)
    seat = ctx[:seat]
    why = if seat.nil? then 'its seat could not be read'
          elsif !seat[:mine].include?(pid) then 'it no longer belongs to the seat'
          elsif seat[:prot].include?(pid) then 'it is protected (the seat\'s pane shell, launch script, wrapper or claude)'
          elsif subtree(now, kids, pid).any? { |p| tmux_server?(p) } then 'it is, or runs, a tmux server'
          elsif cur[2] != Process.uid then 'it is another user\'s'
          end
    return :ok unless why

    log(cfg[:state], role, pid, name, '-', "not signalled: #{why}")
    :refused
  end

  # The start time once more, then the signal: false when the pid has another start, or none, by now.
  def kill_one(target, sig, pid, start)
    cur = Platform.process_info(pid)
    return false unless cur && cur[3] == start

    Process.kill(sig, target)
    true
  rescue SystemCallError
    false
  end

  # The one function that signals (section 4; tl's rulings on #423, part 4). target: { pids: { pid => start }, name:,
  # size:, why:, pgid: } where pgid, when given, is a process group every member of which the caller found in the job
  # and none protected. The group's members, listed at the call's start, must be the job's pids with their start
  # times, and each must pass every check: any member refused refuses the whole job (nothing is signalled), and
  # members that changed, are gone or have a new start send it pid by pid instead, leaves first. After the checks,
  # just before kill(-pgid), the group is listed once more and must still be exactly those members (sec and tl on
  # #959). :sent when it signalled at least one pid, else :refused when any check refused, else :gone.
  #
  # The start time read just before each kill narrows the window in which a pid could be reused, and does not
  # close it: kill(2) takes a pid, and macOS has no process handle to signal through (Linux's pidfd), so a pid that
  # exits and is handed out again in the two system calls between the read and the kill can still be signalled. It
  # is always this user's (kill(2) reaches no other).
  def signal(cfg, role, target, sig)
    now = Platform.process_table
    kids = children_of(now)
    pids = target[:pids]
    name = target[:name] || '-'
    size = target[:size] ? fmt_size(target[:size]) : '-'
    what = target[:why] ? "stopped: #{target[:why]}: " : ''
    root = target[:root] || pids.keys.first
    ctx = {}
    if (g = target[:pgid])
      members = now.select { |_, v| v[1] == g }.keys.sort
      if members == pids.keys.sort && members.all? { |p| now[p][3] == pids[p] }
        verdicts = members.map { |p| check(cfg, role, p, pids[p], name, now, kids, ctx) }
        return :refused if verdicts.include?(:refused)
        return :gone if verdicts.all? { |v| v == :gone }

        again = Platform.process_table.select { |_, v| v[1] == g }
        if g > 1 && verdicts.all? { |v| v == :ok } && again.keys.sort == members && members.all? { |p| again[p][3] == pids[p] } &&
           members.all? { |p| (c = Platform.process_info(p)) && c[3] == pids[p] }
          err = begin
            Process.kill(sig, -g)
            nil
          rescue SystemCallError => e
            e
          end
          unless err
            log(cfg[:state], role, root, name, size, "#{what}#{sig} to its process group (#{members.size} process#{members.size == 1 ? '' : 'es'})")
            return :sent
          end
          log(cfg[:state], role, root, name, size, "#{what}#{sig} to its process group failed: #{err.message}; its pids one by one")
        else
          # A member ended or moved, another joined, or the id is 0 or 1 (never signalled as a group: kill(0) and
          # kill(-1) reach far more than a job).
          log(cfg[:state], role, root, name, size, "#{what}its process group was not the same once checked: its pids one by one")
        end
      else
        log(cfg[:state], role, root, name, size, "#{what}its process group changed since the sample: its pids one by one")
      end
      ctx = {}
    end
    depth = lambda do |p|
      d = 0
      q = p
      while (row = now[q]) && pids.key?(row[0]) && d < 4096
        d += 1
        q = row[0]
      end
      d
    end
    order = pids.keys.sort_by { |p| -depth.call(p) }
    verdicts = order.map do |p|
      v = check(cfg, role, p, pids[p], name, now, kids, ctx)
      next v unless v == :ok
      next :sent if kill_one(p, sig, p, pids[p])

      log(cfg[:state], role, p, name, '-', "not signalled: it ended, or its start time changed, just before the #{sig}")
      :gone
    end
    sent = verdicts.count(:sent)
    log(cfg[:state], role, root, name, size, "#{what}#{sig} to its #{sent} process#{sent == 1 ? '' : 'es'}, one by one, leaves first") if sent.positive?
    return :sent if sent.positive?

    verdicts.include?(:refused) ? :refused : :gone
  end

  # A stop's notices: to the seat and to the EM, once in STOP_NOTICE_EVERY seconds for a job that comes back; a stop
  # within that time is logged with its count instead. A job comes back when the seat runs it again: same seat, same
  # root's name and same name of its largest process (key), after the one stopped before has ended. A Bash-tool
  # command's root is always the tool's shell, so the root's name alone made every job of a seat one job (tl on
  # #959); and two jobs of one program at once have the same key, so a job that was there beside the one stopped
  # before, or that is stopped while that one is still there, is another job and its seat is told (qa2 on #959).
  def stop_notice(cfg, role, job, seat_text, em_text, key)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    root = job[:root]
    me = [root, job[:procs][root][3]]
    s = cfg[:stops][key] ||= { last: nil, count: 0, with: [], prev: nil }
    prev = s[:prev]
    beside = s[:with].include?(me) || (prev && job[:procs][prev[0]] && job[:procs][prev[0]][3] == prev[1])
    s[:prev] = me
    s[:count] += 1
    if s[:last] && now - s[:last] < STOP_NOTICE_EVERY && !beside
      s[:with] |= job[:peers]
      log(cfg[:state], role, root, job[:name], fmt_size(job[:size]), "stopped #{s[:count]} times in #{STOP_NOTICE_EVERY / 60} minutes: no notice until #{STOP_NOTICE_EVERY / 60} minutes after the last")
      return
    end
    s[:last] = now
    s[:count] = 1
    s[:with] = job[:peers]
    name = job[:name]
    size = job[:size]
    [[role, seat_text], ([EM, em_text] if role != EM && cfg[:limits].key?(EM))].compact.each do |to, text|
      ok, said = tell(cfg, to, text)
      log(cfg[:state], role, root, name, fmt_size(size), ok ? "notice of the stop to #{to}" : "notice of the stop to #{to} not delivered: #{said}")
    end
  end

  # Stop one job: TERM through signal, then a KILL KILL_AFTER seconds later if any of its pids is still there
  # (pending, which kill_pending runs at each sample).
  def stop_job(cfg, role, job, why, seat_why, em_why)
    pids = job[:pids].each_with_object({}) { |p, h| h[p] = job[:procs][p][3] }
    target = { pids: pids, root: job[:root], name: job[:name], size: job[:size], why: why, pgid: job[:pgid] }
    key = "#{role}:#{job[:name]}:#{largest_name(job)}" # read before the TERM, while the job is there
    r = signal(cfg, role, target, 'TERM')
    return r unless r == :sent

    cfg[:pending]["#{job[:root]}:#{pids[job[:root]]}"] = { at: Process.clock_gettime(Process::CLOCK_MONOTONIC) + KILL_AFTER, role: role, target: target }
    n = name_field(job[:name])
    stop_notice(cfg, role, job,
                "memory: your job pid #{job[:root]} (#{n}) used #{fmt_size(job[:size])} and was stopped: #{seat_why}. TERM now, KILL in #{KILL_AFTER} s if it is still there.",
                "memory: seat #{role}'s job pid #{job[:root]} (#{n}) used #{fmt_size(job[:size])} and was stopped: #{em_why}.", key)
    r
  end

  # The executable name of a job's largest process, by footprint (its root's when none can be read).
  def largest_name(job)
    big = job[:pids].max_by { |p| Platform.footprint(p) || -1 }
    Platform.exe_name(big) || job[:name]
  end

  # Each job that got its TERM: once none of its pids is there with its start time, it is done; KILL_AFTER seconds
  # after the TERM, those still there get a KILL through signal and every check again.
  def kill_pending(cfg, procs)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    cfg[:pending].delete_if do |_, j|
      left = j[:target][:pids].select { |p, s| procs[p] && procs[p][3] == s }
      next true if left.empty?
      next false if now < j[:at]

      t = j[:target].merge(pids: left, why: "still there #{KILL_AFTER} s after TERM (#{j[:target][:why]})")
      t[:pgid] = nil unless left.size == j[:target][:pids].size
      signal(cfg, j[:role], t, 'KILL')
      true
    end
  end

  # A job's pgid when its process group holds only its own pids, none protected (section 4): the group can then be
  # signalled whole. nil otherwise: its pids one by one.
  def job_pgid(procs, pids, prot)
    gs = pids.map { |p| procs[p][1] }.uniq
    return nil unless gs.size == 1

    members = procs.select { |_, v| v[1] == gs[0] }.keys
    (members - pids).empty? && (members & prot).empty? ? gs[0] : nil
  end

  # One sample: each seat's size and its jobs' sizes, and the notices and stops they call for.
  def sample(cfg, cache, noted, unsampled)
    seats = seats(cfg, cache)
    # Logged once until the server can be read again: a failure that lasts (the tmux recorded at the start gone
    # after an upgrade) would add a line at every interval (tl on #885).
    unless seats
      log(cfg[:state], '-', '-', '-', '-', 'the team\'s tmux server could not be read: nothing sampled until it can be') unless unsampled[:server]
      unsampled[:server] = true
      return
    end
    unsampled.delete(:server)
    procs = Platform.process_table
    kids = children_of(procs)
    guard_see(cfg, procs, kids)
    kill_pending(cfg, procs)
    servers = private_servers(cfg, procs, cfg[:markers] ||= {})
    pending = cfg[:pending].values.map { |j| [j[:role], j[:target][:root]] }
    team_total = 0
    prot_total = 0
    all_jobs = []
    team_srv = [] # [role, server pids, size] of each seat with private servers, for the team's floor
    srv_total = 0
    seats.each do |role, roots|
      if roots == :twice
        k = "twice:#{role}"
        log(cfg[:state], role, '-', '-', '-', 'not sampled: two sessions of this team claim the seat') unless unsampled[k]
        unsampled[k] = true
        next
      end
      lim = cfg[:limits][role]
      mine = seat_procs(procs, kids, roots)
      prot, jobs = jobs_of(procs, kids, mine, roots)
      mine.each do |p|
        k = "#{p}:#{procs[p][3]}"
        # A process that ended after the listing (a seat runs many short commands), or is ending, is gone, not
        # unreadable: it counts for nothing and is not logged.
        next if unsampled[k] || Platform.footprint(p) || gone?(p)

        unsampled[k] = true
        log(cfg[:state], role, p, Platform.exe_name(p) || '-', '-', 'not sampled: its footprint could not be read')
      end
      live = []
      peers = jobs.keys.map { |r| [r, procs[r][3]] } # the seat's jobs at this sample, for stop_notice
      jobs.each do |root, pids|
        size, = total(pids)
        name = Platform.exe_name(root) || '-'
        job = { root: root, pids: pids, size: size, name: name, procs: procs, pgid: job_pgid(procs, pids, prot), peers: peers }
        waiting = pending.include?([role, root])
        if size > lim[:job]
          next if waiting

          stop_job(cfg, role, job, "job past its limit (#{fmt_size(lim[:job])})", "past its #{fmt_size(lim[:job])} limit", "past its #{fmt_size(lim[:job])} limit")
          next
        end
        live << job unless waiting
        next unless size > lim[:job] * NOTICE_AT

        notify(cfg, noted, "job:#{root}:#{procs[root][3]}", role, root, name, size, "job past #{(NOTICE_AT * 100).round}% of its limit (#{fmt_size(lim[:job])})",
               "memory: your job pid #{root} (#{name_field(name)}) uses #{fmt_size(size)} of its #{fmt_size(lim[:job])} limit. Stop it if you no longer need it.")
      end
      # The seat's private tmux servers, each with its whole subtree, count toward it; none of it is a job, and
      # nothing under a tmux server is ever signalled (check).
      srv = servers.fetch(role, [])
      srv_size, = total(srv.flat_map { |s| subtree(procs, kids, s) }.uniq)
      size, = total(mine)
      size += srv_size
      team_total += size
      prot_total += total(prot)[0]
      if srv_size.positive?
        srv_total += srv_size
        team_srv << [role, srv.sort, srv_size]
      end
      if size > lim[:seat] * NOTICE_AT
        notify(cfg, noted, "seat:#{role}", role, '-', '-', size, "seat past #{(NOTICE_AT * 100).round}% of its limit (#{fmt_size(lim[:seat])})",
               "memory: your seat uses #{fmt_size(size)} of its #{fmt_size(lim[:seat])} limit, with #{jobs.size} job#{jobs.size == 1 ? '' : 's'}. Stop any job you no longer need.")
      else
        noted.delete("seat:#{role}")
      end
      all_jobs.concat(live.map { |j| [role, j] })
      over_seat(cfg, noted, role, lim, size, prot, live, srv, srv_size) if size > lim[:seat]
      %w[handoff server server-floor].each { |w| noted.delete("#{w}:#{role}") } if size <= lim[:seat]
    end
    over_team(cfg, noted, team_total, prot_total, all_jobs, srv_total, team_srv) if cfg[:team] && team_total > cfg[:team]
    %w[team-handoff team-server team-server-floor].each { |k| noted.delete(k) } if cfg[:team] && team_total <= cfg[:team]
  end

  # A seat past its limit. Its protected processes alone past it: nothing of the seat is signalled, and the seat and
  # the EM are told, once, to hand off and restart it (stopping its jobs would not bring it under). Its private tmux
  # servers putting it past (under its limit without them), or its protected processes and its servers together
  # past it (memory no stop can free, as the floor above: tl on #971): nothing is signalled, and the seat and the
  # EM are told, once, to stop them with their own down or helper (private_server_notice). Otherwise its largest
  # job is stopped, unless one of its jobs is still waiting for its KILL: the next sample sees what that stop freed.
  def over_seat(cfg, noted, role, lim, size, prot, live, srv = [], srv_size = 0)
    psize, = total(prot)
    if psize > lim[:seat]
      key = "handoff:#{role}"
      return if noted[key]

      noted[key] = true
      text = "memory: your seat uses #{fmt_size(size)} of its #{fmt_size(lim[:seat])} limit, and its claude with the processes that start it uses #{fmt_size(psize)} alone. " \
             'Nothing of it is stopped: hand off and restart this seat (the fabrikito:handoff skill).'
      ok, said = tell(cfg, role, text)
      log(cfg[:state], role, '-', '-', fmt_size(psize), ok ? "notice: hand off: its protected processes alone are past its limit (#{fmt_size(lim[:seat])})" : "hand-off notice not delivered: #{said}")
      if role != EM && cfg[:limits].key?(EM)
        ok, said = tell(cfg, EM, "memory: seat #{role} uses #{fmt_size(size)} of its #{fmt_size(lim[:seat])} limit, its claude #{fmt_size(psize)} alone: it should hand off and restart (the fabrikito:handoff skill).")
        log(cfg[:state], role, '-', '-', fmt_size(psize), ok ? 'notice of the hand-off to em' : "notice of the hand-off to em not delivered: #{said}")
      end
      return
    end
    if srv_size.positive?
      return private_server_notice(cfg, noted, role, lim, size, srv, srv_size) if size - srv_size <= lim[:seat]
      return private_server_notice(cfg, noted, role, lim, size, srv, srv_size, psize) if psize + srv_size > lim[:seat]
    end
    return if cfg[:pending].values.any? { |j| j[:role] == role }

    job = live.max_by { |j| j[:size] } or return
    why = "the largest job of seat #{role}, past its limit (#{fmt_size(lim[:seat])})"
    stop_job(cfg, role, job, why, "the largest job of your seat, which uses #{fmt_size(size)} of its #{fmt_size(lim[:seat])} limit", why)
  end

  # A seat that its private tmux servers put past its limit (section 4): the seat and the EM are told, once until the
  # seat is under its limit again, which servers and how much. The watcher never signals a tmux server or what runs
  # under it; the seat stops its own with that server's own down or helper. psize, when given, is its protected
  # processes' size: they and the servers together are past the limit, so no stop of a job could bring the seat
  # under, and the notice names both, so that nobody reads it as a hand-off of the claude alone. That is a notice
  # of its own, once too: it comes when the seat's jobs grow past what the servers alone left.
  def private_server_notice(cfg, noted, role, lim, size, srv, srv_size, psize = nil)
    key = psize ? "server-floor:#{role}" : "server:#{role}"
    return if noted[key]

    noted[key] = true
    pids = srv.sort
    what = pids.size == 1 ? "the tmux server pid #{pids[0]}" : "the tmux servers pids #{pids.join(', ')}"
    lims = fmt_size(lim[:seat])
    text, em_text, why =
      if psize
        ["memory: your seat uses #{fmt_size(size)} of its #{lims} limit: #{fmt_size(srv_size)} in #{what} that your seat started, with what runs under it, " \
         "and #{fmt_size(psize)} in its claude with the processes that start it. Those two together are past the limit, so no job is stopped. " \
         'The watcher never stops a tmux server: stop it with its own down or helper.',
         "memory: seat #{role} uses #{fmt_size(size)} of its #{lims} limit: #{fmt_size(srv_size)} in #{what} that it started, and #{fmt_size(psize)} in its " \
         'claude with the processes that start it, together past the limit, so no job is stopped: it should stop that server with its own down or helper.',
         "notice: its private tmux server and its claude with the processes that start it together put it past its limit (#{lims}): no job stopped"]
      else
        ["memory: your seat uses #{fmt_size(size)} of its #{lims} limit, #{fmt_size(srv_size)} of it in #{what} that your seat started, " \
         'with what runs under it. The watcher never stops a tmux server: stop it with its own down or helper.',
         "memory: seat #{role} uses #{fmt_size(size)} of its #{lims} limit, #{fmt_size(srv_size)} of it in #{what} that it started: it should stop that with its own down or helper.",
         "notice: its private tmux server puts it past its limit (#{lims})"]
      end
    name = Platform.exe_name(pids[0]) || 'tmux'
    ok, said = tell(cfg, role, text)
    log(cfg[:state], role, pids[0], name, fmt_size(srv_size), ok ? why : "private tmux server notice not delivered: #{said}")
    return unless role != EM && cfg[:limits].key?(EM)

    ok, said = tell(cfg, EM, em_text)
    log(cfg[:state], role, pids[0], name, fmt_size(srv_size), ok ? 'notice of the private tmux server to em' : "notice of the private tmux server to em not delivered: #{said}")
  end

  # The team past its limit: its largest job is stopped, from whichever seat, unless a stop still waits for its KILL.
  # This holds for the auto share too (the team file's team memory left at auto: the host's memory less its
  # reserve, over the teams counted), not only for a limit the team file sets: the owner's decision on #959. The
  # auto share is what keeps the teams of one host, together, inside the memory the reserve leaves, so a team past
  # it takes memory the host or another team needs; a notice alone would leave that to whoever reads it. The floor
  # below keeps the share from being enforced on what no stop can free.
  # When its seats' protected processes alone pass the limit, stopping jobs cannot bring it under, and stopped
  # every job of the team in turn (tl on #959): nothing is stopped then, and the EM is told once, until the team is
  # under its limit again (as over_seat's hand-off is).
  # Seats' private tmux servers are memory no stop can free too (tl on #971): when they are what puts the team past
  # its limit, or the protected processes and they together pass it, nothing is stopped either, and the EM is told
  # once, until the team is under again, which seats' servers and how much (team_server_notice).
  def over_team(cfg, noted, total, prot_total, all_jobs, srv_total = 0, team_srv = [])
    if prot_total > cfg[:team]
      return if noted['team-handoff']

      noted['team-handoff'] = true
      lim = fmt_size(cfg[:team])
      text = "memory: the team uses #{fmt_size(total)} of its #{lim} limit, and its seats' claudes with the processes that start them use " \
             "#{fmt_size(prot_total)} alone. No job is stopped for the team's limit: seats should hand off and restart (the fabrikito:handoff skill), " \
             'or the team limit is too low for this team.'
      ok, said = cfg[:limits].key?(EM) ? tell(cfg, EM, text) : [false, 'the team has no em seat']
      log(cfg[:state], '-', '-', '-', fmt_size(prot_total),
          ok ? "notice: the team's own processes alone are past its limit (#{lim}): no job stopped, the EM told" : "notice: the team's own processes alone are past its limit (#{lim}): no job stopped; the EM's notice not delivered: #{said}")
      return
    end
    if srv_total.positive?
      return team_server_notice(cfg, noted, total, team_srv, srv_total) if total - srv_total <= cfg[:team]
      return team_server_notice(cfg, noted, total, team_srv, srv_total, prot_total) if prot_total + srv_total > cfg[:team]
    end
    return unless cfg[:pending].empty?

    role, job = all_jobs.max_by { |_, j| j[:size] }
    return unless job

    why = "the largest job of the team, past its limit (#{fmt_size(cfg[:team])})"
    stop_job(cfg, role, job, why, "the largest job of the team, which uses #{fmt_size(total)} of its #{fmt_size(cfg[:team])} limit", why)
  end

  # The team past its limit through its seats' private tmux servers (over_team): the EM is told, once until the team
  # is under its limit again, each seat with its servers' pids and their size. prot_total, when given, is the seats'
  # protected processes' size, which with the servers passes the limit: the notice names both, and is one of its own.
  def team_server_notice(cfg, noted, total, team_srv, srv_total, prot_total = nil)
    key = prot_total ? 'team-server-floor' : 'team-server'
    return if noted[key]

    noted[key] = true
    lim = fmt_size(cfg[:team])
    seats = team_srv.map { |role, pids, sz| "seat #{role}'s tmux server#{pids.size == 1 ? '' : 's'} pid#{pids.size == 1 ? '' : 's'} #{pids.join(', ')} (#{fmt_size(sz)})" }.join('; ')
    text = "memory: the team is at #{fmt_size(total)} of its #{lim} limit, #{fmt_size(srv_total)} of it in private tmux servers that its seats started: #{seats}. " +
           (prot_total ? "Its seats' claudes with the processes that start them use #{fmt_size(prot_total)}, and with those servers they are past the limit. " : '') +
           "No job is stopped for the team's limit: each of those seats should stop its server with its own down or helper."
    what = prot_total ? "private tmux servers and the seats' own processes together put the team past its limit (#{lim})" : "private tmux servers put the team past its limit (#{lim})"
    ok, said = cfg[:limits].key?(EM) ? tell(cfg, EM, text) : [false, 'the team has no em seat']
    log(cfg[:state], '-', '-', '-', fmt_size(srv_total), ok ? "notice: #{what}: no job stopped, the EM told" : "notice: #{what}: no job stopped; the EM's notice not delivered: #{said}")
  end

  def watch
    state = ENV['TEAM_WATCH_STATE'].to_s
    abort 'resources: TEAM_WATCH_STATE is not set (up starts the memory watcher with it)' if state.empty?
    iv = Float(ENV['TEAM_WATCH_INTERVAL'].to_s) rescue nil
    abort 'resources: TEAM_WATCH_INTERVAL is not a number of seconds' unless iv && iv >= 1
    log(state, '-', '-', '-', '-', "memory watcher started (pid #{Process.pid}, every #{format('%g', iv)}s)")
    # down kills the session: tmux sends the pane's process a HUP. A TERM is the same request.
    %w[HUP TERM INT].each do |sig|
      trap(sig) do
        log(state, '-', '-', '-', '-', "memory watcher stopped (SIG#{sig})")
        exit 0
      end
    end
    cfg = begin
      setup(state)
    rescue StandardError => e
      log(state, '-', '-', '-', '-', "memory watcher samples nothing: its setup failed: #{e.class}: #{e.message}")
      nil
    end
    cfg&.dig(:limits)&.each { |r, l| log(state, r, '-', '-', '-', "limits: seat #{fmt_size(l[:seat])}, job #{fmt_size(l[:job])}") }
    log(state, '-', '-', '-', '-', cfg[:team] ? "limits: team #{fmt_size(cfg[:team])}" : 'limits: no team limit was handed over, so none is enforced') if cfg
    cache = {}
    noted = {}
    unsampled = {}
    loop do
      begin
        sample(cfg, cache, noted, unsampled) if cfg
      rescue StandardError => e
        log(state, '-', '-', '-', '-', "sample failed: #{e.class}: #{e.message}")
      end
      sleep iv
    end
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV[0]
  when 'watch' then Resources.watch
  when 'footprint'
    f = ARGV[1] =~ /\A[1-9][0-9]*\z/ ? Platform.footprint(ARGV[1].to_i) : nil
    puts f || 'not sampled'
  else abort 'usage: resources.rb watch | footprint <pid>'
  end
end
