# frozen_string_literal: true

# Whether a seat can read its working folder and its temp folder, as its own claude sees them (#213). A seat runs
# claude through the wrapper, and macOS privacy grants belong to that process tree: status and check run in another
# shell, with other grants, and can read a folder the seat cannot (the 2026-11-01 field case: EPERM on a mounted
# volume). So a hook the seat's claude starts checks, records what it saw, and status and check read the record.
#
#   access_check.rb record <state dir> <role> <event> <working folder> [<temp folder>]
#       the hook (lib/access_check.sh), on SessionStart (event start) and Stop (event stop), named by the settings
#   access_check.rb notices <state dir> [--enter [--no-tmp "<role>..."]] <role>...
#       for status and check: one NOTICE line for each of these roles whose record is not ok or cannot be read.
#       With --enter, the input holds each role's folders as `cfg access_folders` prints them (role, working folder,
#       temp folder or nothing, each ended by a NUL), and a role whose folder this process cannot enter gets a notice
#       of its own first. --no-tmp names, in one word split on spaces, the roles whose temp folder is left out of that:
#       check's own temp-folder notice (#940) has named it already.
#
# Why both (qa's live check on #881, Claude Code 2.1.316). Claude Code starts every hook in the session's folder. A
# seat whose working folder cannot be entered (mode 000, a folder removed) starts none: posix_spawn fails before the
# hook runs, so no record is written and the record's notice never comes. Then the seat's other hooks stop too: its
# turn state, and the SendMessage hook that logs its messages. Entering is what the hook's start needs, and status and
# check run as the seats' user, so they try it themselves. A folder that can be entered but not listed (the field
# case: the seats' processes started there and got EPERM from ls and git) is the record's to show. Neither replaces
# the other: macOS privacy grants differ between the seat's process tree and the shell that runs status, so either
# can see a folder the other cannot.
#
# The record is <state>/access/<role>, one line of four tab-separated fields: the time (epoch seconds), the event
# (start or stop), the working folder's class, and the temp folder's class or - when the seat has none. A class is
# ok, denied (EPERM or EACCES: macOS privacy gives EPERM, a folder's mode EACCES), missing (ENOENT: a volume not
# mounted, or the folder removed), slow (the listing did not end within LIMIT) or error (anything else). No path,
# error text or name from a folder goes into the record: the paths are the team file's, and status knows them.
#
# A folder is read by listing it, as ls, git and the Read tool did when the field case failed; a stat alone can
# pass where a listing fails. Nothing is written in the folder and no git is run there. Each listing runs in a
# child process of its own, both at once, and one that has not ended by LIMIT is left (a listing blocked on a hung
# volume may not even die of a KILL): the hook still ends inside its own 5-second timeout. A child holds none of the
# hook's own streams (they go to /dev/null first), so one that is left cannot keep the hook's output open after the
# hook has exited (a second reader on #213). While a volume hangs, each check can leave one such child per folder
# that hangs, so they add up turn by turn until the volume comes back or the seat is restarted. The parent lets go of
# the streams too before it writes the record (tl2 on #881), since the state folder can be on the lost volume.
#
# The hook is observability, so it fails open: whatever goes wrong, it writes nothing and exits 0. It prints only
# at a session start, one fixed line when a folder is not ok, so a seat that comes back after a restart or a
# compaction knows at once instead of working somewhere else. At a stop it prints nothing (a Stop hook's output is
# not for the seat). The record is written as lib/turn_state.rb writes its own: a new owner-only file renamed over
# it, never through a link, a hard link or anything but a regular file, and never in a folder that is a link.
module AccessCheck
  EVENTS = %w[start stop].freeze
  CLASSES = %w[ok denied missing slow error].freeze
  # A role id as lib/team_config.rb takes one (ID_RE): the record's file name, so nothing else may be one.
  ROLE_RE = /\A[a-z][a-z0-9]*\z/.freeze
  TIME_RE = /\A[0-9]{1,12}\z/.freeze
  # Seconds a listing may take. The hook's timeout in the settings is 5: two listings run side by side, so the
  # whole run is one ruby start, LIMIT, and the write.
  LIMIT = 3
  # The test's stand-in for a slow volume (test/e2e/hooks.sh): each listing first sleeps this many seconds (1 to 9).
  # Set in a seat's environment, it can only make that seat's record say slow: a false notice, never a hidden one.
  TEST_SLEEP = 'FABRIKITO_ACCESS_TEST_SLEEP'
  CODES = { 0 => 'ok', 10 => 'denied', 11 => 'missing', 12 => 'error' }.freeze
  # The heading of the troubleshooting entry the notice points to (docs/troubleshooting.md, #213 part (a)).
  ENTRY = 'A seat that could read its worktree now gets "Operation not permitted"'

  module_function

  def dir_of(state_dir)
    File.join(state_dir, 'access')
  end

  # A child that lists path (how :list) or enters it (how :enter, a chdir, as a hook's start needs) and exits with
  # its class's code. exit! so the child runs no at_exit of the parent's.
  def start_listing(path, how = :list)
    fork do
      begin
        $stdin.reopen(File::NULL)
        $stdout.reopen(File::NULL, 'w')
        $stderr.reopen(File::NULL, 'w')
      rescue StandardError
        exit!(12)
      end
      s = ENV[TEST_SLEEP].to_s
      sleep(s.to_i) if s =~ /\A[1-9]\z/
      code = begin
        how == :enter ? Dir.chdir(path) : Dir.children(path)
        0
      rescue Errno::EPERM, Errno::EACCES
        10
      rescue Errno::ENOENT
        11
      rescue StandardError
        12
      end
      exit!(code)
    end
  rescue StandardError
    nil
  end

  # The class of each path, listed (or entered) side by side, each within LIMIT seconds of the start.
  def classes(paths, how = :list)
    pids = paths.map { |p| start_listing(p, how) }
    out = Array.new(paths.size)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + LIMIT
    loop do
      pids.each_with_index do |pid, i|
        next if out[i]

        if pid.nil?
          out[i] = 'error'
          next
        end
        begin
          _, st = Process.waitpid2(pid, Process::WNOHANG)
          out[i] = st.exited? ? CODES.fetch(st.exitstatus, 'error') : 'error' if st
        rescue SystemCallError
          out[i] = 'error'
        end
      end
      break if out.all?
      break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 0.02
    end
    pids.each_with_index do |pid, i|
      next if out[i]

      out[i] = 'slow'
      begin
        Process.kill(:KILL, pid)
        Process.waitpid(pid, Process::WNOHANG)
      rescue SystemCallError
        nil
      end
    end
    out
  end

  # The record at path: { time:, event:, work:, tmp: }, nil when there is none, :bad when what is there is a regular
  # file that does not hold a record, and :unsafe when it is anything but a regular file with one link (a symlink, a
  # hard link, a FIFO, a folder), which is never opened, written or replaced (#194, #206). Opened without following a
  # link and without waiting, and the open file must be the one lstat saw.
  def read(path)
    st = File.lstat(path)
    return :unsafe unless st.file? && st.nlink == 1

    File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |f|
      fs = f.stat
      return :unsafe unless fs.file? && fs.nlink == 1 && fs.dev == st.dev && fs.ino == st.ino

      parse(f.read(256).to_s)
    end
  rescue Errno::ENOENT
    nil
  rescue SystemCallError, IOError
    :unsafe
  end

  def parse(text)
    f = text.chomp("\n").split("\t", -1)
    return :bad unless f.size == 4 && f[0] =~ TIME_RE && EVENTS.include?(f[1]) && CLASSES.include?(f[2])
    return :bad unless f[3] == '-' || CLASSES.include?(f[3])

    { time: f[0].to_i, event: f[1], work: f[2], tmp: f[3] }
  end

  # The folder, made owner-only when it is not there. False when what is there is not a real folder.
  def ready_dir(dir)
    begin
      Dir.mkdir(dir, 0o700)
    rescue Errno::EEXIST
      nil
    end
    File.lstat(dir).directory?
  rescue SystemCallError
    false
  end

  # Written whole: a new file of this run's own (EXCL, NOFOLLOW, mode 600), renamed over the record. Just before the
  # rename the record's name is looked at again, and anything but a regular file with one link there is left alone.
  def write(dir, path, role, line)
    tmp = File.join(dir, ".#{role}.#{Process.pid}.#{rand(1 << 32).to_s(16)}.tmp")
    made = false
    begin
      File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |f|
        made = true
        f.write(line)
      end
      return if read(path) == :unsafe

      File.rename(tmp, path)
      made = false
    ensure
      begin
        File.unlink(tmp) if made
      rescue SystemCallError
        nil
      end
    end
  end

  # The one line a session start prints when a folder is not ok, else nil. Only the folders and classes vary.
  def start_line(work, tmp)
    bad = []
    bad << ['working folder', work] unless work == 'ok'
    bad << ['temp folder', tmp] unless tmp.nil? || tmp == 'ok'
    return nil if bad.empty?

    "fabrikito: your #{bad.map(&:first).join(' and ')} cannot be read from this session (#{bad.map(&:last).join(', ')}). " \
      'Tell the EM, and do not work outside your worktree.'
  end

  # Points this process's stdin, stdout and stderr at /dev/null. False when that fails.
  def release_streams
    $stdin.reopen(File::NULL)
    $stdout.reopen(File::NULL, 'w')
    $stderr.reopen(File::NULL, 'w')
    true
  rescue StandardError
    false
  end

  # The hook. At a session start the line (when there is one) is printed and flushed before the record is written: the
  # seat needs it even when the state folder is on the lost volume too, where a write that hangs would run the hook
  # into its timeout and lose what it had not printed yet (a second reader on #213).
  def record(state_dir, role, event, work, tmp)
    return unless EVENTS.include?(event) && role =~ ROLE_RE && !state_dir.to_s.empty? && !work.to_s.empty?

    paths = [work]
    paths << tmp unless tmp.to_s.empty?
    got = classes(paths)
    w = got[0]
    t = got[1]
    line = event == 'start' ? start_line(w, t) : nil
    if line
      begin
        $stdout.puts line
        $stdout.flush
      rescue StandardError
        nil
      end
    end
    # Then the hook's streams are let go before the write, as the listing children's are: on the lost volume the
    # write itself can block, the hook's timeout then ends lib/access_check.sh, and this ruby, its child, would live on
    # holding the pipe Claude Code reads the hook's output from (tl2 on #881). If they cannot be let go, no write.
    return unless release_streams

    begin
      dir = dir_of(state_dir)
      if ready_dir(dir)
        path = File.join(dir, role)
        write(dir, path, role, [Time.now.to_i, event, w, t || '-'].join("\t") + "\n") unless read(path) == :unsafe
      end
    rescue StandardError
      nil
    end
  end

  def age(s)
    return "#{s}s" if s < 60
    return "#{s / 60}m" if s < 3600
    return "#{s / 3600}h" if s < 86_400

    "#{s / 86_400}d"
  end

  # The notice for one record, or nil when there is none to give. Only computed values: the time, the age, the
  # folders and their classes, all from the closed sets above, so nothing from the file reaches the terminal as text.
  def notice(role, cur, now)
    return nil if cur.nil?
    return "NOTICE #{role}: its access record cannot be read" unless cur.is_a?(Hash) && cur[:time] <= now + 60

    bad = []
    bad << "working folder (#{cur[:work]})" unless cur[:work] == 'ok'
    bad << "temp folder (#{cur[:tmp]})" unless %w[ok -].include?(cur[:tmp])
    return nil if bad.empty?

    at = Time.at(cur[:time]).strftime('%Y-%m-%dT%H:%M:%S')
    "NOTICE #{role}: at #{at} (#{age([now - cur[:time], 0].max)} ago) the seat could not read its #{bad.join(' and its ')}. " \
      "See docs/troubleshooting.md: #{ENTRY}. Do not move its work outside the team's worktrees."
  end

  # The folders of the roles asked about, from input as `cfg access_folders` prints it: { role => [work, tmp or nil] }.
  # A role not asked about, or one with no working folder, is left out; a role in no_tmp gets no temp folder.
  def folders(input, roles, no_tmp = [])
    f = input.to_s.split("\0", -1)
    out = {}
    (0...(f.size / 3)).each do |i|
      r, w, t = f[i * 3, 3]
      next unless roles.include?(r) && r =~ ROLE_RE && !w.empty?

      out[r] = [w, t.empty? || no_tmp.include?(r) ? nil : t]
    end
    out
  end

  # The notice for a role whose folders this process could not enter, or nil. Only the folders and their classes,
  # from the closed set above, are printed: never a path.
  def enter_notice(role, work, tmp)
    bad = []
    bad << "working folder (#{work})" unless work == 'ok'
    bad << "temp folder (#{tmp})" unless tmp.nil? || tmp == 'ok'
    return nil if bad.empty?

    # denied is what qa saw on #881: no hook starts (posix_spawn fails with EACCES). missing is a reading: a hook
    # whose folder is gone should fail to start the same way, with ENOENT (tl2 on #881). For slow and error the reading
    # is less sure (tl2 on #881): a hook started on a hung volume may hang rather than fail.
    hooks = case work
            when 'ok' then ''
            when 'denied', 'missing'
              ': its hooks cannot start there either, so it records no turn state or access check ' \
              'and its SendMessage sends are not logged'
            else
              ': its hooks start there too and may hang or fail, and then it records no turn state or access check ' \
              'and its SendMessage sends are not logged'
            end
    "NOTICE #{role}: this shell cannot enter the seat's #{bad.join(' and its ')}#{hooks}. " \
      "See docs/troubleshooting.md: #{ENTRY}. Do not move its work outside the team's worktrees."
  end

  # Each role's folders entered at once, all within LIMIT seconds: { role => [work class, tmp class or nil] }.
  def enter_classes(fold)
    paths = []
    fold.each_value { |w, t| paths << w; paths << t if t }
    got = classes(paths, :enter)
    i = -1
    fold.transform_values { |_, t| [got[i += 1], t ? got[i += 1] : nil] }
  end

  def notices(state_dir, roles, enter_input = nil, no_tmp = [])
    now = Time.now.to_i
    roles = roles.select { |r| r =~ ROLE_RE }
    entered = enter_input ? enter_classes(folders(enter_input, roles, no_tmp)) : {}
    dir = dir_of(state_dir)
    safe = begin
      File.lstat(dir).directory?
    rescue Errno::ENOENT
      nil
    rescue SystemCallError
      false
    end
    roles.each do |r|
      e = entered[r]
      line = e && enter_notice(r, e[0], e[1])
      puts line if line
      next if safe.nil?

      line = safe ? notice(r, read(File.join(dir, r)), now) : "NOTICE #{r}: its access record cannot be read"
      puts line if line
    end
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV[0]
  when 'record'
    begin
      AccessCheck.record(ARGV[1], ARGV[2], ARGV[3], ARGV[4], ARGV[5])
    rescue StandardError
      nil
    end
  when 'notices'
    if ARGV[2] == '--enter'
      roles = ARGV[3..-1]
      no_tmp = []
      if roles[0] == '--no-tmp'
        no_tmp = roles[1].to_s.split
        roles = roles[2..-1] || []
      end
      AccessCheck.notices(ARGV[1], roles, ($stdin.read(1 << 20) || ''), no_tmp)
    else
      AccessCheck.notices(ARGV[1], ARGV[2..-1])
    end
  else
    warn 'usage: access_check.rb record <state dir> <role> <event> <working folder> [<temp folder>] | ' \
         'notices <state dir> [--enter [--no-tmp "<role>..."]] <role>...'
    exit 2
  end
end
