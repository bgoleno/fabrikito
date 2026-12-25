# The EM's reminder of the seats without work (#317, the design in #312): with roles.<id>.idle_on_stop, that seat's
# Stop hook sends its stop back once with the list of seats without work whenever the list holds an entry the seat
# has not been shown, and lets the stop through, silently, otherwise. lib/idle_stop.sh runs this file.
#
#   idle_stop.rb <fabrikito> <team file> <state dir> <role> <re-check interval s>     the hook input on stdin
#
# - A stop the hook already sent back (stop_hook_active) goes through: it never sends the same stop back twice.
# - The list is status --idle's (#316), read in its --tsv form: the seats that are up and idle by their turn record
#   (#315) and whose note does not say working. The seat's own role is left out, as team-status leaves it out (#349);
#   a seat that is down is never in it. Each line is the line status shows: a seat's own text is cut and escaped there.
# - An entry is the role, its class (available, blocked, no-status, ...) and the time the seat has been idle since.
#   It is new when this seat has not been shown that entry; a blocked entry is new again once the re-check interval
#   (display.idle_recheck) has passed since it was shown, so a block that has lifted gets a second look.
# - What it showed is kept in <state>/idle/<role>, one line per entry: role, class, since, and when it was shown.
#   Seats are denied Edit on the folder (HOOK_DIRS). It is never read or written through a link, and it is written
#   before the stop is sent back: with nothing it can record, it sends nothing back, as it could not tell the next
#   stop that the list was shown.
# - The text it sends back is fixed text and the list: no command, nothing that starts a merge or reads as an
#   instruction beyond the advice. It messages no seat and types into no pane.
#
# It is a reminder, not a safety control, so any failure (status failing or slow, a record it will not trust, input
# that is not a Stop hook's) lets the stop through and prints nothing: a reminder that failed closed would keep the
# EM from ending a turn over a fault in a list it can get with `status --idle`. lib/stop_gate.sh fails closed instead,
# because a gate that a fault switches off lets unchecked work through.
require 'json'

module IdleStop
  ROLE_RE = /\A[a-z][a-z0-9]*\z/.freeze
  KIND_RE = /\A[a-z][a-z-]*\z/.freeze
  HEADING = 'Seats without work (up and idle, and the progress note does not say working):'.freeze
  HEAD = 'fabrikito: the list of seats without work holds an entry you have not been shown (the idle-on-stop reminder, #317).'.freeze
  ADVICE = ['For each seat listed: assign it work, or write in your progress note why not. For a seat blocked on something, ' \
            'check the thing it names.',
            'This reminder only reads files and status: it messages no seat and types into none. It shows the list again ' \
            'only when the list holds something new.'].freeze
  # status runs in well under a second; past this the stop goes through rather than wait for the hook's own timeout.
  STATUS_SECONDS = 10
  RECORD_MAX = 65_536

  module_function

  # status --idle --tsv's output, or nil when it fails, is slow, or exits with any status but 0.
  def status_tsv(fab, team, state)
    r, w = IO.pipe
    pid = Process.spawn({ 'TEAM_STATE_DIR' => state }, fab, '-c', team, 'status', '--idle', '--tsv',
                        in: File::NULL, out: w, err: File::NULL, pgroup: true)
    w.close
    out = +''
    deadline = Time.now + STATUS_SECONDS
    loop do
      left = deadline - Time.now
      break unless left.positive? && IO.select([r], nil, nil, left)

      chunk = r.read_nonblock(65_536, exception: false)
      break if chunk.nil?

      out << chunk unless chunk == :wait_readable
    end
    done = Process.wait2(pid, Process::WNOHANG)
    unless done
      (Process.kill('KILL', -pid) rescue nil)
      Process.wait(pid)
      return nil
    end
    done[1].success? ? out : nil
  ensure
    r&.close
  end

  # [[role, kind, since, line], ...] from status's lines, the own role left out. A line it cannot read raises: the
  # list is then not one it can vouch for.
  def entries(out, own)
    out.dup.force_encoding('UTF-8').scrub('?').split("\n").map do |l|
      role, kind, since, line = l.split("\t", 4)
      raise 'not a line of status --idle --tsv' unless role =~ ROLE_RE && kind =~ KIND_RE && since =~ /\A\d+\z/ && line && !line.include?("\t")

      [role, kind, since, line]
    end.reject { |e| e[0] == own }
  end

  # The record: { [role, kind, since] => time shown }, empty when there is none. Only a regular file of this user's
  # with one link, opened without following a link and without waiting on a FIFO, and the file lstat saw.
  def read_shown(path)
    st = begin
      File.lstat(path)
    rescue Errno::ENOENT
      return {}
    end
    raise 'the record is not a regular file' unless st.file?

    File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |f|
      fs = f.stat
      raise 'the record changed' unless fs.file? && fs.dev == st.dev && fs.ino == st.ino
      raise 'the record is not this user\'s, or has another link' unless fs.uid == Process.euid && fs.nlink == 1
      raise 'the record is too large' if fs.size > RECORD_MAX

      f.read(RECORD_MAX).to_s.b.split("\n").each_with_object({}) do |l, h|
        role, kind, since, at = l.split("\t", -1)
        h[[role, kind, since]] = at.to_i if at =~ /\A\d+\z/n
      end
    end
  end

  # The record written whole: a new file, owner-only from its creation, renamed into place, so a link put at its path
  # is replaced, not written through. The folder must be a real folder of this user's; it is made if it is not there.
  def write_shown(dir, path, rows)
    begin
      Dir.mkdir(dir, 0o700)
    rescue Errno::EEXIST
      nil
    end
    st = File.lstat(dir)
    raise 'the record folder is not a real folder of this user\'s' unless st.directory? && st.uid == Process.euid

    tmp = File.join(dir, ".#{File.basename(path)}.#{Process.pid}.#{rand(1 << 32).to_s(16)}.tmp")
    begin
      File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) { |f| f.write(rows.map { |x| x.join("\t") + "\n" }.join) }
      File.rename(tmp, path)
    ensure
      (File.unlink(tmp) rescue nil) if File.exist?(tmp)
    end
  end

  def reason(es)
    ([HEAD, HEADING] + es.map { |e| e[3] } + ADVICE).join("\n")
  end
end

def idle_stop(argv)
  fab, team, state, role, recheck = argv
  return 0 unless role.to_s =~ IdleStop::ROLE_RE && recheck.to_s =~ /\A\d+\z/ && state.to_s.start_with?('/')

  j = (JSON.parse(STDIN.read) rescue nil)
  return 0 unless j.is_a?(Hash)
  return 0 if j['stop_hook_active'] == true

  out = IdleStop.status_tsv(fab, team, state) or return 0
  es = IdleStop.entries(out, role)
  return 0 if es.empty?

  dir = File.join(state, 'idle')
  path = File.join(dir, role)
  shown = IdleStop.read_shown(path)
  now = Time.now.to_i
  fresh = es.reject do |e|
    at = shown[e[0, 3]]
    at && !(e[1] == 'blocked' && now - at >= recheck.to_i)
  end
  return 0 if fresh.empty?

  # Recorded first: every entry of the list is shown now. A record that cannot be written raises, and nothing is sent.
  IdleStop.write_shown(dir, path, es.map { |e| e[0, 3] + [now] })
  puts JSON.generate('decision' => 'block', 'reason' => IdleStop.reason(es))
  0
rescue StandardError
  0
end

exit(idle_stop(ARGV)) if $PROGRAM_NAME == __FILE__
