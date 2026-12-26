#!/usr/bin/env ruby
# frozen_string_literal: true

# The memory watcher (#423; the design is docs/design-resources.md, sections 4, 5 and 9). Not the watcher of the
# team's tmux server (lib/server_watch.rb, #324): this one runs in a tmux session of its own on the team's server,
# <prefix>-watch, which fabrikito's up starts (memw_ensure) and down stops with the team's last seat. Its record is
# <state>/resources.log, outside <state>/watch, which is the server watcher's folder.
#
# What it does so far: it logs its start and its stop, and wakes every limits.watch.interval. Sampling the seats'
# processes, the notices and the stopping of a job come in the next steps of #423, each with its cases; until then
# it reads no process and signals none.
#
#   ruby lib/resources.rb watch
#        the watcher's loop, run in its session. It reads what up hands it from the session's environment, as data:
#        TEAM_WATCH_STATE (the team's state folder) and TEAM_WATCH_INTERVAL (seconds).
#
# resources.log: one line per event, tab-separated: the time, the seat (- for the watcher's own lines), the
# process id, the executable's name, the size, and the action. A field is escaped as fabrikito's log_field escapes
# it (ServerWatch.esc, the same class: docs/design-resources.md section 4), so a line stays one line.
# Written for Ruby 2.6 (macOS's system Ruby), and runs under 3.2.

require 'time'
require_relative 'server_watch'

module Resources
  LOG = 'resources.log'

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

  # One line in the log. Each field is escaped with log_field's class (ServerWatch.esc, the copy that
  # test/e2e/say.sh's #653 case holds equal to the others), and the line is written with one write.
  def log(state, seat, pid, name, size, action)
    line = [Time.now.strftime('%Y-%m-%dT%H:%M:%S'), seat, pid, name, size, action].map { |v| ServerWatch.esc(v) }.join("\t") + "\n"
    f = open_log(state)
    return unless f

    begin
      f.write(line)
    ensure
      f.close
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
    loop { sleep iv }
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV[0]
  when 'watch' then Resources.watch
  else abort 'usage: resources.rb watch'
  end
end
