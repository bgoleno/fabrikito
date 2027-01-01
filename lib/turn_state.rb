# frozen_string_literal: true

# Each seat's turn state (#315): whether it is in a turn or idle, since when, and when its main conversation
# last fired a hook event. lib/turn_state.sh runs this as a hook in every seat; `status` runs it to show the
# TURN column. It is the one reader and writer of the record, so the format lives here only.
#
#   turn_state.rb record <state dir> <role> <event>   the hook: event is start, prompt, tool, stop or wait, named
#                                                    by the seat's settings (never read from the input: tool is
#                                                    PostToolUse and PostToolUseFailure, stop is Stop and
#                                                    StopFailure, wait is Notification); the hook input (JSON)
#                                                    arrives on stdin
#   turn_state.rb show <state dir> <role>...          for status: one line per role, "<role>\t<column>"
#
# The record is <state>/turns/<role>, one line of four tab-separated fields: working, idle or waiting, the time that state
# began (epoch seconds), the prompt id of the turn (hex digits and dashes, or empty), and the time of the main
# conversation's last event. The folder is in HOOK_DIRS (lib/team_config.rb): every seat has an Edit deny on it,
# and up refuses a link there and removes a seat's record when it starts that seat.
#
# The hook is observability, not a control, so it fails open, the opposite of the stop gate: whatever goes wrong
# (input it cannot parse, a record it will not touch, a write that fails), it writes nothing, prints nothing and
# exits 0 (lib/turn_state.sh sees to the last two). What Claude Code showed (#326, on 2.1.316, and the #311
# measurement this follows):
# - UserPromptSubmit fires for a say delivery and a SendMessage delivery, and also during a running turn with that
#   turn's prompt id: a prompt with the id the record already has keeps the turn's start.
# - Stop can fire twice for one prompt, when the stop gate sends the seat back to work: a tool call of the main
#   conversation after a stop makes the seat working again, with its age counted from that call. Stop handlers run
#   side by side, so the record says idle while the gate runs and until that call.
# - An interrupted turn (Escape) fires no event at all, Stop included, and a claude that died fires nothing
#   either: so the record can say working when the seat is not. status shows a seat that reads working with no
#   event for more than STALE as "no event <age>" instead.
# - Events of a subagent, and of Claude Code's own agent that runs about a second after each Stop, carry an
#   agent_id: they are not the seat's turn, and are ignored. A seat whose turn ended while a subagent it started
#   still runs reads idle (docs/commands.md says the column misses it).
# And for the waiting state (#863), what 2.1.316 showed in a throwaway team (the live check on its PR):
# - Notification fires with notification_type permission_prompt for a permission prompt, for AskUserQuestion's
#   question, and for a prompt a background subagent raises after the turn has stopped. That last Notification
#   carries no agent_id (the PermissionRequest before it does), so the agent_id rule above does not drop it. It
#   comes some seconds after the prompt shows (6 in each case seen).
# - idle_prompt fires about 60 seconds after a turn ends, at the input box: no person is being waited on, so it
#   counts for nothing, nor does any other type.
# - Answering yes fires nothing at the answer: the tool's PostToolUse comes when the approved tool has finished
#   (working again), then Stop, so the record says waiting while that tool runs. After a subagent's prompt is
#   answered, only the subagent's events (with agent_id) follow, so it says waiting until the subagent finishes or
#   the seat's own next event. Answering no, or Escape, fires no event at all, idle_prompt included: the record
#   says waiting until the seat's next event. A claude that died at a prompt fires nothing more (docs/commands.md).
require 'json'

module TurnState
  EVENTS = %w[start prompt tool stop wait].freeze
  STATES = %w[working idle waiting].freeze
  # The notification types that mean the seat waits on a person (#863). Only what the live check saw: an
  # elicitation_dialog (an MCP server asking) would fit too, but none was seen, so none is counted.
  WAIT_TYPES = %w[permission_prompt].freeze
  # A role id as lib/team_config.rb takes one (ID_RE): the record's file name, so nothing else may be one.
  ROLE_RE = /\A[a-z][a-z0-9]*\z/.freeze
  PROMPT_ID_RE = /\A[0-9A-Fa-f-]{1,64}\z/.freeze
  TIME_RE = /\A[0-9]{1,12}\z/.freeze
  # How long a seat may read working with no event before status says "no event" instead: longer than the
  # longest foreground tool call, the 10 minutes Claude Code's Bash tool lets a call ask for at most (2 by
  # default; BASH_MAX_TIMEOUT_MS can raise the ceiling, and docs/commands.md says so).
  STALE = 15 * 60

  module_function

  def dir_of(state_dir)
    File.join(state_dir, 'turns')
  end

  # The record at path: { state:, since:, prompt_id:, last: }, nil when there is none, :bad when what is there
  # is a regular file that does not hold a record, and :unsafe when it is anything but a regular file with one
  # link (a symlink, a hard link, a FIFO, a folder), which is never opened, written or replaced (#194, #206). The
  # file is opened without following a link and without waiting (a FIFO put there after the lstat), and the open
  # file must be the one lstat saw.
  def read(path)
    st = File.lstat(path)
    return :unsafe unless st.file? && st.nlink == 1

    File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |f|
      fs = f.stat
      return :unsafe unless fs.file? && fs.nlink == 1 && fs.dev == st.dev && fs.ino == st.ino

      parse(f.read(512).to_s)
    end
  rescue Errno::ENOENT
    nil
  rescue SystemCallError, IOError
    :unsafe
  end

  def parse(text)
    f = text.chomp("\n").split("\t", -1)
    return :bad unless f.size == 4 && STATES.include?(f[0]) && f[1] =~ TIME_RE && f[3] =~ TIME_RE
    return :bad unless f[2].empty? || f[2] =~ PROMPT_ID_RE

    { state: f[0], since: f[1].to_i, prompt_id: f[2], last: f[3].to_i }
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

  # Written whole: a new file of this run's own (EXCL, NOFOLLOW, mode 600), renamed over the record, so a reader
  # never sees half a line and two handlers that race leave one whole record. Just before the rename the record's
  # name is looked at again, and anything but a regular file with one link there is left as it is.
  def write(dir, path, role, rec)
    line = [rec[:state], rec[:since], rec[:prompt_id], rec[:last]].join("\t") + "\n"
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

  # What one event makes of the record cur (nil when there is none), or nil to leave it as it is.
  def next_record(event, input, cur, now)
    pid = input['prompt_id']
    pid = pid.is_a?(String) && pid =~ PROMPT_ID_RE ? pid : ''
    working = cur && cur[:state] == 'working'
    case event
    when 'start'
      # startup and /clear begin a session with no turn, and so does a resume with no record (up removed it: a seat
      # started with --resume or --continue). Otherwise resume and compact keep what is there: a compaction can come
      # in the middle of a turn. Anything else, or no source, changes nothing.
      src = input['source']
      return { state: 'idle', since: now, prompt_id: '', last: now } if %w[startup clear].include?(src) || (src == 'resume' && !cur)
      return nil unless cur && %w[resume compact].include?(src)

      cur.merge(last: now)
    when 'prompt'
      # The same turn when its id is the record's (or the input has none): a message that arrived during it.
      return cur.merge(last: now) if working && (pid.empty? || pid == cur[:prompt_id])

      { state: 'working', since: now, prompt_id: pid, last: now }
    when 'tool'
      return cur.merge(last: now) if working

      # Working again after a stop (the stop gate sent the seat back), counted from now: the record keeps no older
      # start. The prompt id is kept through the stop, so a message that arrives during the resumed turn, with that
      # turn's id, does not start the count again.
      { state: 'working', since: now, prompt_id: cur ? cur[:prompt_id] : '', last: now }
    when 'stop'
      { state: 'idle', since: now, prompt_id: cur ? cur[:prompt_id] : '', last: now }
    when 'wait'
      # A person is waited on (#863), whatever the state was: a background subagent can ask after a stop. A second
      # prompt while waiting keeps the wait's start. The next prompt, tool call or stop ends it, as each ends idle:
      # neither is working, so those events start afresh. The prompt id is the input's, else the record's.
      return nil unless WAIT_TYPES.include?(input['notification_type'])
      return cur.merge(last: now) if cur && cur[:state] == 'waiting'

      { state: 'waiting', since: now, prompt_id: pid.empty? && cur ? cur[:prompt_id] : pid, last: now }
    end
  end

  # Ruby 2.6's json refuses a \u escape of half a surrogate pair, which tool output cut in the middle of one can
  # hold, and the whole event would be lost: each such escape becomes U+FFFD first, as lib/log_message.sh does.
  def lone_surrogates_replaced(raw)
    raw.to_s.b.gsub(/\\u[dD][89abAB]\h\h\\u[dD][c-fC-F]\h\h|\\u[dD][89a-fA-F]\h\h|\\./mn) { |m| m.bytesize == 6 ? '\\ufffd' : m }
       .force_encoding('UTF-8')
  end

  def record(state_dir, role, event, text)
    return unless EVENTS.include?(event) && role =~ ROLE_RE && !state_dir.to_s.empty?

    input = begin
      JSON.parse(lone_surrogates_replaced(text))
    rescue JSON::ParserError, EncodingError
      nil
    end
    # Only the top level is read: a tool's input or response can hold "agent_id" at any depth.
    return unless input.is_a?(Hash) && input['agent_id'].nil?

    dir = dir_of(state_dir)
    return unless ready_dir(dir)

    path = File.join(dir, role)
    cur = read(path)
    return if cur == :unsafe

    cur = nil if cur == :bad
    rec = next_record(event, input, cur, Time.now.to_i)
    write(dir, path, role, rec) if rec
  end

  def age(s)
    return "#{s}s" if s < 60
    return "#{s / 60}m" if s < 3600
    return "#{s / 3600}h" if s < 86_400

    "#{s / 86_400}d"
  end

  # The TURN column for one record: only computed values, the state and ages, so nothing from the file reaches
  # the terminal as text. ? for no record, one it will not read, or times from the future.
  def column(cur, now)
    return '?' unless cur.is_a?(Hash) && cur[:since] <= now && cur[:last] <= now
    return "idle #{age(now - cur[:since])}" if cur[:state] == 'idle'
    # No stale form: a person may take hours to answer, and no event comes while they do (#863).
    return "waiting #{age(now - cur[:since])}" if cur[:state] == 'waiting'
    return "no event #{age(now - cur[:last])}" if now - cur[:last] > STALE

    "working #{age(now - cur[:since])} (last #{age(now - cur[:last])})"
  end

  def show(state_dir, roles)
    now = Time.now.to_i
    dir = dir_of(state_dir)
    safe = begin
      File.lstat(dir).directory?
    rescue SystemCallError
      false
    end
    roles.each do |r|
      next unless r =~ ROLE_RE

      puts "#{r}\t#{safe ? column(read(File.join(dir, r)), now) : '?'}"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV[0]
  when 'record'
    begin
      TurnState.record(ARGV[1], ARGV[2], ARGV[3], $stdin.read)
    rescue StandardError
      nil
    end
  when 'show' then TurnState.show(ARGV[1], ARGV[2..-1])
  else
    warn 'usage: turn_state.rb record <state dir> <role> <event> | show <state dir> <role>...'
    exit 2
  end
end
