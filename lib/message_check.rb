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
#    anything else is done that can fail.
# 2. The message's last line. Not a tag line: "no tag". A tag line that is not in the tag's exact format (its MAC
#    not hex of the right length among them): "does not match", with nothing computed (MessageTag.split).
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
  OPEN_RE = /\A<cross-session-message((?: [a-z][a-z-]*="[^"\n]*")*)>\n/n.freeze
  CLOSE = "\n</cross-session-message>".b.freeze
  TAG_START = '[fabrikito tag '.b.freeze
  ID_RE = /\A[0-9a-f]{#{MessageTag::ID_HEX}}\z/n.freeze
  REASONS = {
    no_tag: 'no tag',
    mismatch: 'tag does not match',
    foreign: 'tag names no role of this team'
  }.freeze

  module_function

  # [from-name or nil, text] when the prompt is a peer's message, else nil. Nothing here can fail on any string.
  def peer(prompt)
    return nil unless prompt.is_a?(String)

    b = prompt.b
    m = OPEN_RE.match(b) or return nil
    finish = b.bytesize - CLOSE.bytesize
    return nil unless finish >= m.end(0) - 1 && b.byteslice(finish, CLOSE.bytesize) == CLOSE

    attrs = m[1].scan(/ ([a-z][a-z-]*)="([^"\n]*)"/n).to_h
    # The text: what lies between the first line's newline and the closing line's. An empty text has none.
    text = finish >= m.end(0) ? b.byteslice(m.end(0), finish - m.end(0)) : ''.b
    [attrs['from-name'], text]
  end

  # The claimed name as the line shows it: a roster role id, or NOT_ROSTER.
  def claimed(name, roles)
    n = name.is_a?(String) ? name.dup.force_encoding('UTF-8') : nil
    n && roles.key?(n) ? roles[n] : NOT_ROSTER
  end

  # [:verified, role, team, time, id], or [<reason key>, id or nil]. The key is read (by the block) only for a tag
  # line in the exact format. id is the tag's, printed only when it is hex of the right length.
  def judge(text, team, roles)
    i = text.rindex("\n")
    last = i ? text.byteslice(i + 1, text.bytesize - i - 1) : text
    return [:no_tag, nil] unless last.start_with?(TAG_START)

    mac = last[/ mac=([0-9a-f]{#{MessageTag::MAC_HEX}})\]\z/n, 1]
    id = mac && mac[0, MessageTag::ID_HEX]
    return [:mismatch, id] unless MessageTag.split(text)

    ok, t, role, time, got = MessageTag.verify(yield, text)
    return [:mismatch, id] unless ok
    return [:foreign, got] unless t == team && roles.value?(role)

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
      id = rest[0]
      name = id && id =~ ID_RE ? "message #{id}," : 'a message'
      what = case kind
             when :no_tag then 'a message with no tag'
             when :mismatch then "#{name} whose tag does not match (another key, or a changed text)"
             else "#{name} whose tag names no role of this team"
             end
      "#{PREFIX} NOT verified: #{what}, delivered by #{by}."
    end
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

  p = MessageCheck.peer(j['prompt']) or return 0
  # A peer's message from here on: a check that fails prints nothing, so the message is not verified by the
  # prompt's rule, and leaves its line in the failure record.
  roles = {}
  pairs.each { |x| s, r = x.split('=', 2); roles[s] = r if s && r }
  from = MessageCheck.claimed(p[0], roles)
  begin
    v = MessageCheck.judge(p[1], team.to_s, roles) { MessageTag.read_key(key_path) }
  rescue RuntimeError => e
    # read_key's reasons are fixed text; any other error is named by its class alone.
    MessageCheck.record(rec, from, "check failed: #{e.message =~ /\A(the key |there is no team key\z)/ ? e.message : e.class.name}")
    return 0
  rescue StandardError => e
    MessageCheck.record(rec, from, "check failed: #{e.class.name}")
    return 0
  end
  MessageCheck.record(rec, from, MessageCheck::REASONS[v[0]]) unless v[0] == :verified
  puts JSON.generate('hookSpecificOutput' => { 'hookEventName' => 'UserPromptSubmit', 'additionalContext' => MessageCheck.line(v, from) })
  0
end

exit(check_hook(ARGV)) if $PROGRAM_NAME == __FILE__
