# The message check on arrival (#334, step D of #311): with message_check warn, each seat's UserPromptSubmit hook
# checks the tag of each peer's message as it arrives and adds one fixed line of context saying whether it verified,
# and if not, why. It never blocks. lib/message_check.sh runs this file; see there for how it is called.
#
#   message_check.rb <mode> <key file> <failure record> <team> [<session>=<role> ...]    the hook input on stdin
#
# In this order (sec's confirmation on #334):
# 1. Whether the prompt is a peer's message, from Claude Code's wrapper lines alone: its first line
#    <cross-session-message ...> and its last line </cross-session-message>. A peer's text cannot make either line:
#    Claude Code rewrites the wrapper's own tag inside it (#326, 3). Anything else (typed input, say and the kickoff,
#    Claude Code's notices, task notifications and subagent reports) gets no output, before the key is read or
#    anything else is done that can fail. Each wrapper block of the prompt is judged on its own (peer below).
# 2. The message's last line. Not a tag line, and no id in the text: "no tag". A tag line that is not in the tag's
#    exact format (its MAC not hex of the right length among them): "does not match", with nothing computed
#    (MessageTag.split). A message that does not verify names every id a reader could take from its text (ids,
#    judge), at most MAX_IDS on its line and then how many more (line); all lines stay within CONTEXT_MAX (fit).
# 3. The MAC made again with the team key over the text, by lib/message_tag.rb's encoding, and compared in time
#    that does not depend on where the two differ (MessageTag.same?: ruby 2.6 has no OpenSSL.secure_compare).
#    A MAC that differs: "does not match" (another key, or a changed text). One that matches but names another
#    team or a role that is not this roster's: "names no role of this team".
#
# The line holds fixed text and, from a verified tag, this team's name, a roster role id, the time in the tag's
# fixed format and the id (the MAC's first ID_HEX digits, hex). Nothing else a sender wrote is in it. The sender's
# claimed name, the wrapper's from-name, is shown as the roster's role id when it is exactly a roster session name,
# and as "not a roster name" otherwise. A tag that verifies while from-name is not that role's session says so: the
# tag binds neither the recipient nor an age (#311), so a whole message sent again still verifies.
#
# Each message that does not verify, and each check that fails after step 1, is one line in the failure record:
# the time, the claimed role or "not a roster name", and the reason, each escaped as the message log escapes a
# field, appended under the message log's guards (#216). Never the text. The sender is told nothing (#326).
# The key is read from its file only after step 1, held only in memory, and never printed.
require 'json'
require_relative 'message_tag'

module MessageCheck
  PREFIX = 'fabrikito message check:'.freeze
  NOT_ROSTER = 'not a roster name'.freeze
  # The wrapper's first line: the tag's name, then attributes, as Claude Code writes them (#326, 1). Read whole
  # lines only: the first must end there, and the prompt must end with the closing line.
  OPEN_LINE = /\A<cross-session-message((?: [a-z][a-z-]*="[^"\n]*")*)>\z/n.freeze
  CLOSE_LINE = '</cross-session-message>'.b.freeze
  TAG_START = '[fabrikito tag '.b.freeze
  ID_RE = /\A[0-9a-f]{#{MessageTag::ID_HEX}}\z/n.freeze
  # An id as a reader takes one under the prompt's rule: the first ID_HEX hex digits after "mac=", in any case and
  # whatever else the line holds (tl and sec on #894). It is read from a copy of the text without whitespace, without
  # what Unicode marks as not shown (default ignorable code points and format characters: a zero-width space, a soft
  # hyphen, a word joiner), and without bytes that are not UTF-8, since a reader takes the digits after "mac= ", or
  # with a zero-width space among them, as the id (sec on #894). Look-alike letters are not covered: no list closes
  # them, and the tag guards against accidents.
  ID_SCAN = /mac=([0-9a-f]{#{MessageTag::ID_HEX}})/i.freeze
  UNSEEN = /[\p{Space}\p{Default_Ignorable_Code_Point}\p{Cf}]/.freeze
  # A NOT verified line names at most MAX_IDS ids, then says "and <k> more", which the prompt's rule reads as naming
  # every id in the messages it arrived with. All the lines of one prompt stay within CONTEXT_MAX bytes (they are
  # ASCII, so characters): Claude Code shows a hook's additionalContext whole only up to 10,000 characters, and past
  # that a file path and a 2,000-character preview (its hooks docs, JSON output), so an id named past the cut would
  # not be seen (tl and sec on #894). MORE_ROOM is kept for the line that says how many blocks are left out.
  MAX_IDS = 8
  CONTEXT_MAX = 9000
  MORE_ROOM = 100
  REASONS = {
    no_tag: 'no tag',
    mismatch: 'tag does not match',
    foreign: 'tag names no role of this team'
  }.freeze

  module_function

  # The wrapper blocks of a peer's message, each [from-name or nil, text], in order; nil when the prompt is not a
  # peer's. Nothing here can fail on any string.
  # - A peer's message starts with a wrapper's first line and ends with its closing line.
  # - Each block runs from a raw first line to the next raw closing line, and is judged on its own, in case Claude
  #   Code ever delivers two messages in one prompt (sec on #894). A raw wrapper line can only be Claude Code's: it
  #   rewrites the wrapper's tag inside a peer's text (#326, 3). A line outside every block is not read.
  # - A block's text is the lines between its two wrapper lines; it is empty when they are next to each other.
  # - An attribute written twice has no value: a reader may take either, so from-name is then none (sec on #894).
  def peer(prompt)
    return nil unless prompt.is_a?(String)

    lines = prompt.b.split("\n", -1)
    return nil unless lines.size >= 2 && OPEN_LINE.match?(lines.first) && lines.last == CLOSE_LINE

    blocks = []
    open = nil
    lines.each do |l|
      if open.nil?
        m = OPEN_LINE.match(l) or next
        pairs = m[1].scan(/ ([a-z][a-z-]*)="([^"\n]*)"/n)
        names = pairs.map(&:first)
        open = [names.uniq.size == names.size ? pairs.to_h['from-name'] : nil, []]
      elsif l == CLOSE_LINE
        blocks << [open[0], open[1].join("\n").b]
        open = nil
      else
        open[1] << l
      end
    end
    blocks
  end

  # The claimed name as the line shows it: a roster role id, or NOT_ROSTER.
  def claimed(name, roles)
    n = name.is_a?(String) ? name.dup.force_encoding('UTF-8') : nil
    n && roles.key?(n) ? roles[n] : NOT_ROSTER
  end

  # Every id a reader could take from the text (ID_SCAN on the copy without UNSEEN), in lower case and once each, the
  # last in the text first: a copied tag line is the last line, and its mac= its last field.
  def ids(text)
    s = text.dup.force_encoding('UTF-8').scrub('').gsub(UNSEEN, '')
    s.scan(ID_SCAN).map { |m| m[0].downcase }.reverse.uniq
  end

  # [:verified, role, team, time, id], or [<reason key>, ids]. The key is read (by the block) only for a tag line in
  # the exact format. A message that does not verify names every id a reader could take from its text (ids), so that
  # the rule's "an id named by both a verified and a NOT verified line counts for neither" holds for a verified
  # message's tag line copied in any changed form: a character or a line after it, another case, a second mac=, text
  # after it, or whitespace or a character a reader does not see in it (tl and sec on #894). It is "no tag" only when
  # the text holds no such id and its last line does not start as a tag line.
  def judge(text, team, roles)
    i = text.rindex("\n")
    last = i ? text.byteslice(i + 1, text.bytesize - i - 1) : text
    seen = ids(text)
    return [:no_tag, seen] if seen.empty? && !last.start_with?(TAG_START)
    return [:mismatch, seen] unless MessageTag.split(text)

    ok, t, role, time, got = MessageTag.verify(yield, text)
    return [:mismatch, seen] unless ok
    return [:foreign, seen] unless t == team && roles.value?(role)

    [:verified, role, t, time, got]
  end

  # The one line of context. Only fixed text and the values the comment at the top names.
  def line(verdict, from)
    by = from == NOT_ROSTER ? 'a session that is not a roster name' : from
    kind, *rest = verdict
    if kind == :verified
      role, team, time, id = rest
      tail = from == role ? ", delivered by #{role}." : ", but delivered by #{by}, not by #{role}."
      "#{PREFIX} verified message #{id}: from #{role} of team #{team}, sent #{time}#{tail}"
    else
      ids = rest[0].to_a.select { |i| i =~ ID_RE }
      name = ids.empty? ? 'a message' : ids.first(MAX_IDS).map { |i| "message #{i}," }.join(' ')
      name += " and #{ids.size - MAX_IDS} more," if ids.size > MAX_IDS
      what = case kind
             when :no_tag then 'a message with no tag'
             when :mismatch then "#{name} whose tag does not match (another key, or a changed text)"
             else "#{name} whose tag names no role of this team"
             end
      "#{PREFIX} NOT verified: #{what}, delivered by #{by}."
    end
  end

  # The lines of one prompt, in order, as many as fit in CONTEXT_MAX; when some do not, the last line shown says how
  # many are left out. Each block still has its line in the failure record.
  def fit(lines)
    shown = []
    size = 0
    lines.each_with_index do |l, i|
      need = size + (shown.empty? ? 0 : 1) + l.bytesize
      if need <= CONTEXT_MAX - (i == lines.size - 1 ? 0 : MORE_ROOM)
        shown << l
        size = need
      else
        shown << "#{PREFIX} NOT verified: and #{lines.size - i} more messages, not shown."
        break
      end
    end
    shown
  end

  # A field as the message log writes one (log_field in fabrikito, field in lib/log_message.sh): every control,
  # format and invisible character as \xHH by byte (\\, \n, \r, \t by name), and in text that is not valid UTF-8
  # every byte from 0x80 up. test/e2e/say.sh checks that every copy escapes alike (#653).
  def field(s)
    s = s.to_s.dup.force_encoding('UTF-8')
    re = s.valid_encoding? ? /[\\\u0000-\u001f\u007f-\u009f͏ᅟᅠ᠋-᠏  ㅤﾠ\u{13439}-\u{1343f}\u{e0000}-\u{e007f}[\p{Cf}&&[^؀-؅۝܏࢐࢑࣢\u{110bd}\u{110cd}]]]/ : (s = s.b; /[\\\x00-\x1f\x7f-\xff]/n)
    esc = { '\\' => '\\\\', "\n" => '\n', "\r" => '\r', "\t" => '\t' }
    s.gsub(re) { |c| esc[c] || c.bytes.map { |b| format('\x%02X', b) }.join }
  end

  # One line appended to the failure record, as the message log's lines are (#216, lib/log_message.sh): one write in
  # append mode, never through a link (NOFOLLOW), never waiting on a FIFO (NONBLOCK), only into a regular file with
  # one link, and a file this makes is for the owner only. Returns nil, or why the line was not written; a line
  # that cannot be written is dropped, and the hook's answer does not change.
  def record(path, from, reason)
    return 'no folder' unless File.directory?(File.dirname(path))

    fields = [Time.now.strftime('%Y-%m-%dT%H:%M:%S'), field(from), field(reason)]
    File.open(path, File::WRONLY | File::APPEND | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600) do |f|
      st = f.stat
      return 'not a regular file' unless st.file? && st.nlink == 1

      f.write(fields.join("\t") + "\n")
    end
    nil
  rescue StandardError => e
    e.class.name
  end
end

def check_hook(argv)
  mode, key_path, rec, team, *pairs = argv
  # warn only: enforce, which would block, is step E of #311, and check and up refuse it in this version.
  return 0 unless mode == 'warn'

  j = (JSON.parse(STDIN.read) rescue nil)
  return 0 unless j.is_a?(Hash) && j['hook_event_name'] == 'UserPromptSubmit'

  blocks = MessageCheck.peer(j['prompt']) or return 0
  # A peer's message from here on: a check that fails prints nothing for its block, so that message is not verified
  # by the prompt's rule, and leaves its line in the failure record. Each block gets its own line, in order.
  roles = {}
  pairs.each { |x| s, r = x.split('=', 2); roles[s] = r if s && r }
  key = nil
  lines = blocks.map do |name, text|
    from = MessageCheck.claimed(name, roles)
    begin
      v = MessageCheck.judge(text, team.to_s, roles) { key ||= MessageTag.read_key(key_path) }
    rescue RuntimeError => e
      # read_key's reasons are fixed text; any other error is named by its class alone.
      MessageCheck.record(rec, from, "check failed: #{e.message =~ /\A(the key |there is no team key\z)/ ? e.message : e.class.name}")
      next
    rescue StandardError => e
      MessageCheck.record(rec, from, "check failed: #{e.class.name}")
      next
    end
    MessageCheck.record(rec, from, MessageCheck::REASONS[v[0]]) unless v[0] == :verified
    MessageCheck.line(v, from)
  end.compact
  key = nil
  return 0 if lines.empty?

  puts JSON.generate('hookSpecificOutput' => { 'hookEventName' => 'UserPromptSubmit', 'additionalContext' => MessageCheck.fit(lines).join("\n") })
  0
end

exit(check_hook(ARGV)) if $PROGRAM_NAME == __FILE__
