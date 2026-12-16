# The one reading of a `[from ...]` label (#663), shared by the team file's check of a kickoff and of
# prompts.project (lib/team_config.rb, #515) and by say's check of a message (fabrikito, #514), so that a line
# one of them takes for a label the other takes for one too. They differ only in where they look: the team
# file refuses a label anywhere in its text, say one at the start of a line, where it reads as a new message.
#
# Required by lib/team_config.rb; run by fabrikito as `ruby lib/from_label.rb line <text>`, which prints the
# number of the first line of <text> that starts with a label, or 0. Runs on system ruby 2.6.

module FromLabel
  # Characters that read as the letters of `[from` and are not them (#515): every one-character entry of
  # Unicode 18.0.0's confusables.txt for f, r, o, F, R, O, M and [, less the ASCII ones and those NFKD already
  # turns into the letter or into another entry; for m, the file's one-character entries for `rn`, which is how
  # it spells m (sec2 on #661); and the square brackets of other forms, from U+3010 on, which the file does not
  # list for [. Also, agreed with sec on #663: the Latin small capitals F, R and M (small capital O is a
  # confusable already), the Cyrillic m and the digit 0, as other scripts' zero digits are already here. A list
  # of characters that read as those letters, not every spelling a reader could take for the word.
  LOOKALIKES = {
    'm' => "\u{560}\u{11700}\u{118E3}\u{1D0D}\u{43C}",
    'f' => "\u{17F}\u{192}\u{284}\u{584}\u{1E9D}\u{A799}\u{AB35}\u{1017E}\u{A730}",
    'F' => "\u{3DC}\u{7D3}\u{15B4}\u{A4DD}\u{A798}\u{10287}\u{102A5}\u{10525}\u{118A2}\u{118C2}\u{1CCDB}\u{1D213}",
    'r' => "\u{433}\u{1D26}\u{2C85}\u{AB47}\u{AB48}\u{AB81}\u{16A19}\u{280}",
    'R' => "\u{1A6}\u{24C}\u{13A1}\u{13D2}\u{1587}\u{A4E3}\u{104B4}\u{16F35}\u{1CCE7}\u{1D216}",
    'o' => "\u{3BF}\u{3C3}\u{3ED}\u{43E}\u{585}\u{5E1}\u{647}\u{665}\u{6BE}\u{6C1}\u{6D5}\u{6F5}\u{7CB}\u{840}\u{966}" \
           "\u{9E6}\u{A66}\u{AE6}\u{B66}\u{BE6}\u{C02}\u{C66}\u{C82}\u{D02}\u{D20}\u{D66}\u{D82}\u{E50}\u{ED0}" \
           "\u{101D}\u{1040}\u{10FF}\u{110B}\u{11BC}\u{17E0}\u{1A45}\u{1A80}\u{1A90}\u{1BEA}\u{1C82}\u{1D0F}\u{1D11}" \
           "\u{2C9F}\u{AB3D}\u{1042C}\u{104EA}\u{1092C}\u{10D07}\u{11124}\u{11302}\u{114D0}\u{118C8}\u{118D7}0",
    'O' => "\u{39F}\u{41E}\u{555}\u{7C0}\u{B20}\u{CE6}\u{12D0}\u{1CBF}\u{2C9E}\u{2D54}\u{3007}\u{A4F3}\u{10292}" \
           "\u{102AB}\u{1030F}\u{10404}\u{104C2}\u{10516}\u{10C17}\u{118B5}\u{118E0}\u{11DE0}\u{16AE9}\u{1CCE4}" \
           "\u{1CCF0}\u{1E140}\u{1E2F0}\u{1FBF0}",
    'M' => "\u{39C}\u{3FA}\u{41C}\u{13B7}\u{15F0}\u{16D6}\u{2C98}\u{A4DF}\u{102B0}\u{10311}\u{10C21}\u{1CCE2}",
    '[' => "\u{2045}\u{2772}\u{27E6}\u{298B}\u{298D}\u{298F}\u{2997}\u{2E55}\u{2E57}\u{3010}\u{3014}\u{3016}" \
           "\u{3018}\u{301A}"
  }.freeze
  FROM = LOOKALIKES.values.join.freeze
  TO = LOOKALIKES.map { |to, from| to * from.length }.join.freeze
  # Characters that render blank and are no space to Unicode: the Hangul fillers, the Khitan filler, the Braille
  # blank and the null notehead. A reader takes one for a space: between `from` and the role, or before `[`.
  BLANKS = "\u{115F}\u{1160}\u{3164}\u{FFA0}\u{16FE4}\u{2800}\u{1D159}"
  # The label: `[`, any spaces, `from` as a word, in any case.
  LABEL = /\[[\s\p{Z}]*from\b/i.freeze
  # The label at the start of a line, after any spaces.
  LINE_START = /\A[\s\p{Z}]*\[[\s\p{Z}]*from\b/i.freeze
  # What breaks a line in a seat's pane: a newline, and U+2028 and U+2029. say takes the other controls out of
  # what it pastes (say_plain), so a carriage return or a form feed breaks no line there.
  LINE_BREAK = /[\n\u{2028}\u{2029}]/.freeze

  module_function

  # The copies of text a reader could take it for: compatibility forms (NFKD: full-width, mathematical),
  # look-alike letters and brackets (LOOKALIKES, before NFKD too, as NFKD makes the long s an s), the blanks
  # (BLANKS) as spaces, then combining marks, format characters (zero-width, bidi, soft hyphen, tags) and
  # unassigned characters (\p{Cn}) removed: to system ruby 2.6 (Unicode 12.1) every mark or format character of
  # a later Unicode is one. Two copies, as a control inside `from` hides it when kept, and one in place of the
  # space after it joins `from` to the next word when removed: every control but a tab and a newline removed in
  # one copy, exactly what say_plain takes out of what say pastes, so a carriage return, vertical tab or form
  # feed inside `from` hides nothing (tl and sec on #688); every control a space in the other (sec2 on #661).
  def copies(text)
    t = text.tr(FROM, TO).unicode_normalize(:nfkd).tr(FROM, TO)
    t = t.tr(BLANKS, ' ').gsub(/[\p{M}\p{Cf}]/, '')
    [t.gsub(/\p{Cn}|(?![\t\n])\p{Cc}/, ''), t.gsub(/[\p{Cn}\p{Cc}]/, ' ')]
  end

  # Whether text holds a label anywhere (a kickoff, prompts.project).
  def anywhere?(text)
    copies(text).any? { |c| c.match?(LABEL) }
  end

  # The number of the first line of text that starts with a label (a say message), or nil.
  def line(text)
    text.split(LINE_BREAK, -1).each_with_index { |l, i| return i + 1 if copies(l).any? { |c| c.match?(LINE_START) } }
    nil
  end
end

if $PROGRAM_NAME == __FILE__
  # ARGV comes in the locale's encoding (ASCII-8BIT under LC_ALL=C): read it as UTF-8, and refuse one that is not.
  abort 'usage: from_label.rb line <text>' unless ARGV.length == 2 && ARGV[0] == 'line'
  text = ARGV[1].dup.force_encoding('UTF-8')
  abort 'from_label.rb: the text is not valid UTF-8' unless text.valid_encoding?
  # 0 when no line starts with a label: say takes anything but a number for a failed check, so a run that
  # printed nothing fails closed (sec on #688).
  print FromLabel.line(text) || 0
end
