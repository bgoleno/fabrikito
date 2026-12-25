# The owner's notifier (#830, part A of the merge policy, #828): the team file's notify key, the record up keeps
# of it, and what fabrikito notify reads and writes in the state folder. Mixed into TeamConfig
# (lib/team_config.rb), whose command line hands the notify_* commands to notify_cli. System ruby 2.6: no gems.
#
# The record (<state>/notify/command.json) is what every send runs, never the team file as it is now: up writes
# it when it starts a role with may_merge: true from outside every seat (fabrikito's in_seat), so a changed
# notify: takes effect only at the owner's next up of that role. Its folder is one of GENERATED_DIRS, so every
# seat has an Edit deny on it, and up makes it owner-only and refuses a link there. Seats run as the owner's
# user, so this guards against accidents and relayed text, not against a process that sets out to change it
# (docs/safety.md).
module NotifyConfig
  NOTIFY_DIR = 'notify'.freeze
  NOTIFY_KEYS = %w[command timeout].freeze
  NOTIFY_TIMEOUT = 20
  # A failed key is tried again at most once an hour (#830): never in a loop.
  NOTIFY_RETRY = 3600
  # What of a send's output the log keeps: the first bytes, cut to this many.
  NOTIFY_OUTPUT_MAX = 4096
  # The fixed text for each reason. The launcher writes the whole message from these, never the caller, so it
  # holds no PR title, branch name, team name, path or other free text (tl's design on #828, section 3).
  NOTIFY_REASONS = {
    'gate-change' => 'needs you: the gate changes',
    'breaking-change' => 'needs you: a breaking change',
    'merge-rules' => 'needs you: it changes how merging works',
    'sec-needed' => 'needs you: a security review is needed',
    'outside-author' => 'needs you: an author or a push from outside the team',
    'reviewers-unclear' => 'needs you: who reviews it is unclear',
    'owner-question' => 'needs you: a question only you can answer',
    'check-failed' => 'needs you: a check failed',
    'policy-off' => 'needs you: the merge policy is off',
    'merged' => 'merged under the merge policy'
  }.freeze
  NOTIFY_PR_RE = /\A[1-9][0-9]{0,9}\z/.freeze
  NOTIFY_HEAD_RE = /\A[0-9a-f]{40}\z/.freeze
  NOTIFY_MESSAGE_MAX = 200

  def notify_set?
    @c.key?('notify')
  end

  def notify_command
    notify_set? ? @c['notify']['command'] : nil
  end

  def notify_timeout
    (notify_set? && @c['notify']['timeout']) || NOTIFY_TIMEOUT
  end

  # check's line (#830): the program and the time limit, or none. The rest of the argv is not shown: a later
  # argument may be a topic the owner does not want on screen (docs/safety.md says where a credential goes).
  def notify_summary
    notify_set? ? "#{log_field(notify_command.first)} (#{notify_timeout}s)" : 'none'
  end

  # The key's shape, for every command (validate).
  def validate_notify
    return unless notify_set?

    n = @c['notify']
    die 'notify must be a mapping with command (the program and its arguments, a list of strings) and an optional timeout' unless n.is_a?(Hash)
    bad = n.keys.map(&:to_s) - NOTIFY_KEYS
    die "unknown key(s) under notify: #{bad.join(', ')} (allowed: #{NOTIFY_KEYS.join(', ')})" unless bad.empty?
    c = n['command']
    ok = c.is_a?(Array) && !c.empty? && c.all? { |a| notify_arg_ok?(a) }
    die 'notify.command must be a list of strings, the program first: none empty, and no NUL or newline in any of them' unless ok
    t = n['timeout']
    die 'notify.timeout must be a whole number of seconds from 1 to 120' if n.key?('timeout') && !(t.is_a?(Integer) && t.between?(1, 120))
  end

  # One string of the argv: not empty (fabrikito reads the record's argv one per line, and a line read back cannot
  # tell an empty last argument from none), with no NUL or newline.
  def notify_arg_ok?(a)
    a.is_a?(String) && !a.empty? && !a.include?("\0") && !a.include?("\n")
  end

  # Where the program may be (#830, sec2's criteria on #828, section 4), for check and up (validate, unless
  # missing_ok) and for every send (notify_prepare), on the program as recorded.
  def validate_notify_program
    return unless notify_set?

    why = notify_program_problem(notify_command.first)
    die "notify.command: #{why}" if why
  end

  # Why program p may not run as the owner's notifier, or nil. It must be an absolute path to a regular executable
  # file, and its real path may not be inside a folder a seat writes: any seat's working folder, the worktree
  # folder, the main checkout, the state folder or any seat's temp folder. A seat that could change the program
  # would change what runs as the owner's notifier. The real path is what is judged, so a link from elsewhere into
  # one of those folders is refused too.
  def notify_program_problem(p)
    return "#{log_field(p)} is not an absolute path" unless p.start_with?('/')

    st = begin
      File.stat(p)
    rescue SystemCallError
      return "#{log_field(p)} is not there"
    end
    return "#{log_field(p)} is not a regular file" unless st.file?
    return "#{log_field(p)} is not executable" unless File.executable?(p)
    # A second name: a hard link elsewhere, a file in a worktree for one, changes the same file under its own path.
    return "#{log_field(p)} has more than one name (a hard link): a seat could change it through the other" if st.nlink > 1

    rp = real_path_or_bytes(p)
    fp = Platform.fold(rp.dup.force_encoding(Encoding::UTF_8))
    notify_seat_places.each do |what, dir|
      fd = Platform.fold(real_path_or_bytes(dir).dup.force_encoding(Encoding::UTF_8))
      next unless folded_within?(fp, fd)

      how = rp == p ? '' : " (its real path is #{log_field(rp)})"
      return "#{log_field(p)} is inside #{what}, #{log_field(dir)}#{how}: a seat writes there, so it could change what runs as " \
             'the owner\'s notifier. Put the program, or a wrapper for it, outside every folder of the team'
    end
    nil
  end

  def notify_seat_places
    [['the main checkout', repo_path], ['the state folder', state_dir], ['the worktree folder', worktree_root]] +
      roles.keys.map { |id| ["the working folder of #{id}", workdir(id)] } +
      roles.keys.select { |id| tmpdir(id) }.map { |id| ["the temp folder of #{id}", tmpdir(id)] } +
      notify_temp_roots.map { |d| ['a temp folder', d] }
  end

  # The temp folders a seat without roles.<id>.tmpdir writes in: what it inherits as TMPDIR cannot be seen from
  # here, so the system's temp roots are refused, with the TMPDIR and XDG_RUNTIME_DIR (Linux) of the shell that runs
  # this.
  NOTIFY_TEMP_ROOTS = %w[/tmp /private/tmp /var/tmp /private/var/tmp /var/folders /private/var/folders /dev/shm /run/user].freeze

  def notify_temp_roots
    extra = %w[TMPDIR XDG_RUNTIME_DIR].map { |v| env_utf8(v).to_s }.select { |t| t.start_with?('/') }
    (NOTIFY_TEMP_ROOTS + extra).uniq
  end

  # The programs every seat gets an Edit deny on: the team file's and the one up recorded (they differ after the
  # team file changes, until the next up of a role with may_merge from outside every seat), each as written and by
  # its real path (protected_paths spells each both ways too).
  def notify_protected_paths
    ps = []
    ps << notify_command.first if notify_set?
    rec, = notify_record
    ps << rec['command'].first if rec
    ps.flat_map { |p| [p, real_path_or_bytes(p)] }.uniq
  end

  def notify_dir
    File.join(state_dir, NOTIFY_DIR)
  end

  def notify_record_path
    File.join(notify_dir, 'command.json')
  end

  # The folders notify writes in, made owner-only, each refused when it is a link or not a folder: open, write and
  # rename follow a link at a folder on the way.
  def notify_dirs!
    [notify_dir, File.join(notify_dir, 'sent'), File.join(notify_dir, 'tried')].each do |d|
      begin
        Dir.mkdir(d, 0o700)
      rescue Errno::EEXIST
        nil
      end
      st = File.lstat(d)
      die "#{log_field(d)} is not a real folder (a symlink, or not a folder): remove it, then run up again" if st.symlink? || !st.directory?
    end
  rescue SystemCallError => e
    die "could not make the notification folders in #{log_field(state_dir)} (#{e.message})"
  end

  # A new file, then a rename (#830): a link or a FIFO at the name is replaced, never written through.
  def notify_write(path, text)
    tmp = "#{path}.#{Process.pid}.tmp"
    File.unlink(tmp) if File.symlink?(tmp) || File.exist?(tmp)
    File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) { |f| f.write(text) }
    File.rename(tmp, path)
  rescue SystemCallError => e
    (File.unlink(tmp) rescue nil)
    die "could not write #{log_field(path)} (#{e.message})"
  end

  # A file read only as a regular file with one name: nil when it is not there, :bad when it is anything else
  # or cannot be read.
  def notify_read(path)
    st = begin
      File.lstat(path)
    rescue Errno::ENOENT
      return nil
    end
    return :bad unless st.file? && st.nlink == 1

    File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) { |f| f.read(65_536) || '' }
  rescue SystemCallError
    :bad
  end

  # One line appended to the log (<state>/notify/log), only as a regular file with one name.
  def notify_append(line)
    p = File.join(notify_dir, 'log')
    File.open(p, File::WRONLY | File::APPEND | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600) do |f|
      st = f.stat
      die "#{log_field(p)} is not a regular file with one name: remove it, then send again" unless st.file? && st.nlink == 1
      f.write("#{line}\n")
    end
  rescue SystemCallError => e
    die "could not write the notification log #{log_field(p)} (#{e.message})"
  end

  # up, for a role with may_merge: true that it starts from outside every seat: the record of the notifier, or
  # none when the team file sets none.
  def notify_write_record
    # up calls this only from outside every seat (fabrikito's in_seat). Called any other way from a seat's shell,
    # which always has TEAM_ROLE, it refuses too: the record is the owner's to set, at the owner's up.
    die 'notify_write_record is up\'s, run from outside every seat, and TEAM_ROLE is set (a seat\'s shell): the record is left as it is' if ENV.key?('TEAM_ROLE')
    notify_dirs!
    if notify_set?
      notify_write(notify_record_path, JSON.generate('command' => notify_command, 'timeout' => notify_timeout,
                                                     'written' => Time.now.strftime('%Y-%m-%dT%H:%M:%S')) + "\n")
    else
      begin
        File.unlink(notify_record_path)
      rescue Errno::ENOENT
        nil
      rescue SystemCallError => e
        die "could not remove #{log_field(notify_record_path)} (#{e.message})"
      end
    end
  end

  # The record as up wrote it, or the reason it cannot be used.
  def notify_record
    t = notify_read(notify_record_path)
    return [nil, 'no notifier is recorded: up records one when it starts a role with may_merge: true from outside every seat'] if t.nil?
    return [nil, "#{log_field(notify_record_path)} is not a regular file with one name, or cannot be read"] if t == :bad

    r = begin
      JSON.parse(t)
    rescue JSON::ParserError
      nil
    end
    c = r.is_a?(Hash) && r['command']
    ok = c.is_a?(Array) && !c.empty? && c.all? { |a| notify_arg_ok?(a) } &&
         r['timeout'].is_a?(Integer) && r['timeout'].between?(1, 120)
    return [nil, "#{log_field(notify_record_path)} does not hold a notifier record"] unless ok

    [r, nil]
  end

  def notify_key(pr, head, reason)
    "#{pr}-#{head}-#{reason}"
  end

  def notify_message(pr, head, reason)
    "#{github} PR ##{pr} at #{head[0, 7]} #{NOTIFY_REASONS[reason]}"
  end

  # Why the message built may not be sent, or nil (sec2's criteria on #828, section 6). owner/repo comes from the
  # team file, so this keeps a bad value there out of the program's arguments.
  def notify_message_problem(m)
    return 'it is not one line of printable ASCII' unless m.match?(/\A[\x20-\x7e]*\z/)
    return "it is longer than #{NOTIFY_MESSAGE_MAX} characters" if m.length > NOTIFY_MESSAGE_MAX
    return "it starts with '-', which a program could read as an option" if m.start_with?('-')

    nil
  end

  # A failed send, with fixed fields: time, PR, head, reason and the status (an exit status, timeout, or a word
  # for what refused it). The notice status prints is the same line, until a later send succeeds.
  def notify_failed(pr, head, reason, status)
    line = [Time.now.strftime('%Y-%m-%dT%H:%M:%S'), pr, head, reason, status].join("\t")
    notify_append(line)
    notify_write(File.join(notify_dir, 'notice'), "#{line}\n")
    notify_write(File.join(notify_dir, 'tried', notify_key(pr, head, reason)), '')
  end

  def notify_args!(pr, head, reason)
    die "notify: the PR must be its number (digits), not #{log_field(pr.to_s)}" unless pr.to_s.match?(NOTIFY_PR_RE)
    die "notify: the head must be a full commit SHA (40 lowercase hex characters), not #{log_field(head.to_s)}" unless head.to_s.match?(NOTIFY_HEAD_RE)
    return if NOTIFY_REASONS.key?(reason.to_s)

    die "notify: the reason must be one of #{NOTIFY_REASONS.keys.join(', ')}, not #{log_field(reason.to_s)}"
  end

  # fabrikito notify, before the send. Exit 0 with the send on stdout: the time limit, the message, the program's
  # device and inode (<dev>:<ino>), then its real path and its arguments, one per line (none holds a newline: the
  # record is checked). Exit 3 when the key
  # was sent already, exit 4 when it failed less than an hour ago (both with why on stdout), exit 1 for a
  # refusal, logged when it is a failure of the send itself.
  def notify_prepare(pr, head, reason)
    notify_args!(pr, head, reason)
    notify_dirs!
    key = notify_key(pr, head, reason)
    sent = notify_read(File.join(notify_dir, 'sent', key))
    if sent
      puts "notify: PR ##{pr} at #{head[0, 7]} (#{reason}) was sent already: nothing sent"
      exit 3
    end
    tried = File.join(notify_dir, 'tried', key)
    if (st = (File.lstat(tried) rescue nil)) && Time.now - st.mtime < NOTIFY_RETRY
      puts "notify: PR ##{pr} at #{head[0, 7]} (#{reason}) failed at #{st.mtime.strftime('%H:%M:%S')}: it is tried again at most once " \
           "an hour, so nothing is sent before #{(st.mtime + NOTIFY_RETRY).strftime('%H:%M:%S')}"
      exit 4
    end
    rec, why = notify_record
    fail_with = lambda do |status, msg|
      notify_failed(pr, head, reason, status)
      die "notify: nothing was sent: #{msg}"
    end
    fail_with.call('no-record', why) if rec.nil?
    prob = notify_program_problem(rec['command'].first)
    fail_with.call('program-refused', "the recorded program #{prob}") if prob
    m = notify_message(pr, head, reason)
    mp = notify_message_problem(m)
    fail_with.call('message-refused', "the message built from repo.github is refused: #{mp}") if mp
    # The program is run by the real path checked, and only while it is the same file (device and inode): a link
    # swapped in after this check would otherwise run a program nobody checked (run_group_limited compares them
    # just before its exec).
    rp = real_path_or_bytes(rec['command'].first)
    st = begin
      File.stat(rp)
    rescue SystemCallError
      fail_with.call('program-refused', "the recorded program #{log_field(rec['command'].first)} is not there")
    end
    puts rec['timeout'], m, "#{st.dev}:#{st.ino}", rp, *rec['command'].drop(1)
  end

  # fabrikito notify, after the send: status is the program's exit status, or timeout. The output file is cut to
  # NOTIFY_OUTPUT_MAX bytes into <state>/notify/output.
  def notify_done(pr, head, reason, status, out_file)
    notify_args!(pr, head, reason)
    notify_dirs!
    out = begin
      File.open(out_file, 'rb') { |f| f.read(NOTIFY_OUTPUT_MAX) } || ''
    rescue SystemCallError
      ''
    end
    notify_write(File.join(notify_dir, 'output'), out)
    key = notify_key(pr, head, reason)
    if status == '0'
      notify_append([Time.now.strftime('%Y-%m-%dT%H:%M:%S'), pr, head, reason, 0].join("\t"))
      notify_write(File.join(notify_dir, 'sent', key), '')
      %w[notice].each { |n| (File.unlink(File.join(notify_dir, n)) rescue nil) }
      (File.unlink(File.join(notify_dir, 'tried', key)) rescue nil)
      puts "notify: sent: #{notify_message(pr, head, reason)}"
    else
      notify_failed(pr, head, reason, status)
      die "notify: the notifier failed (#{status == 'timeout' ? 'stopped at its time limit' : "exit #{status}"}); its output is in #{log_field(File.join(notify_dir, 'output'))}"
    end
  end

  # status's notice (#830): the last failed send, until a later one succeeds.
  def notify_notice
    t = notify_read(File.join(notify_dir, 'notice'))
    return nil if t.nil?
    return "NOTICE the record of the last failed notification, #{log_field(File.join(notify_dir, 'notice'))}, cannot be read" if t == :bad

    time, pr, _head, reason, status = t.chomp.split("\t")
    return nil unless pr.to_s.match?(NOTIFY_PR_RE) && NOTIFY_REASONS.key?(reason.to_s)

    "NOTICE the last notification failed: PR ##{pr}, #{reason}, at #{log_field(time.to_s)} (#{log_field(status.to_s)}); " \
      "see #{log_field(File.join(notify_dir, 'log'))}. It shows until a later one is sent."
  end

  def notify_cli(cmd, args)
    case cmd
    when 'notify_write_record' then notify_write_record
    when 'notify_prepare' then notify_prepare(*args.first(3))
    when 'notify_done' then notify_done(*args.first(5))
    when 'notify_notice' then (n = notify_notice) && puts(n)
    else die "unknown command: #{cmd}"
    end
  end
end
