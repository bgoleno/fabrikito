#!/usr/bin/env ruby
# frozen_string_literal: true

# The memory watcher (#423; the design is docs/design-resources.md, sections 4, 5 and 9). Not the watcher of the
# team's tmux server (lib/server_watch.rb, #324): this one runs in a tmux session of its own on the team's server,
# <prefix>-watch, which fabrikito's up starts (memw_ensure) and down stops with the team's last seat. Its record is
# <state>/resources.log, outside <state>/watch, which is the server watcher's folder.
#
# What it does so far: every limits.watch.interval it samples each seat's processes and tells a seat, once, when
# one of its jobs passes 80% of the job limit or the seat passes 80% of its own limit. It stops nothing and
# signals no process: stopping a job comes in the next step of #423, with its cases.
#
# Which processes are a seat's (section 4, rule 1): those under the seat's pane process, the walk stopping at a
# tmux server (a seat's private server, and what runs under it, are not walked into). The seat's protected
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
#        limits in bytes, <role>:<seat>:<job>), TEAM_STATE_REAL, TEAM_STATE_HEX, TEAM_GITHUB, and TEAM_SCRIPT and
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
    cfg = { state: state, limits: lim, sock: sock.to_s, tmux: bin, real: ENV['TEAM_STATE_REAL'].to_s, hex: ENV['TEAM_STATE_HEX'].to_s,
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

  # One sample: each seat's size and its jobs' sizes, and the notices they call for.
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
    seats.each do |role, roots|
      if roots == :twice
        k = "twice:#{role}"
        log(cfg[:state], role, '-', '-', '-', 'not sampled: two sessions of this team claim the seat') unless unsampled[k]
        unsampled[k] = true
        next
      end
      lim = cfg[:limits][role]
      mine = seat_procs(procs, kids, roots)
      _prot, jobs = jobs_of(procs, kids, mine, roots)
      mine.each do |p|
        k = "#{p}:#{procs[p][3]}"
        # A process that ended after the listing (a seat runs many short commands), or is ending, is gone, not
        # unreadable: it counts for nothing and is not logged.
        next if unsampled[k] || Platform.footprint(p) || gone?(p)

        unsampled[k] = true
        log(cfg[:state], role, p, Platform.exe_name(p) || '-', '-', 'not sampled: its footprint could not be read')
      end
      jobs.each do |root, pids|
        size, = total(pids)
        next unless size > lim[:job] * NOTICE_AT

        name = Platform.exe_name(root) || '-'
        notify(cfg, noted, "job:#{root}:#{procs[root][3]}", role, root, name, size, "job past #{(NOTICE_AT * 100).round}% of its limit (#{fmt_size(lim[:job])})",
               "memory: your job pid #{root} (#{name_field(name)}) uses #{fmt_size(size)} of its #{fmt_size(lim[:job])} limit. Stop it if you no longer need it.")
      end
      size, = total(mine)
      if size > lim[:seat] * NOTICE_AT
        notify(cfg, noted, "seat:#{role}", role, '-', '-', size, "seat past #{(NOTICE_AT * 100).round}% of its limit (#{fmt_size(lim[:seat])})",
               "memory: your seat uses #{fmt_size(size)} of its #{fmt_size(lim[:seat])} limit, with #{jobs.size} job#{jobs.size == 1 ? '' : 's'}. Stop any job you no longer need.")
      else
        noted.delete("seat:#{role}")
      end
    end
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
      config(state)
    rescue StandardError => e
      log(state, '-', '-', '-', '-', "memory watcher samples nothing: its setup failed: #{e.class}: #{e.message}")
      nil
    end
    cfg&.dig(:limits)&.each { |r, l| log(state, r, '-', '-', '-', "limits: seat #{fmt_size(l[:seat])}, job #{fmt_size(l[:job])}") }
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
