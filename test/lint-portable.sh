#!/usr/bin/env bash
# The portability lint (docs/design-linux.md, section 2; #380): fails on a platform's own form outside the
# platform layer, so a BSD or GNU form cannot come back into shared code unseen.
#
#   test/lint-portable.sh [tree]     the tree to lint; this one if not given
#
# It reads fabrikito, every file under lib/ and test/ (test/guard/tmux among them), and leaves out
# lib/platform.sh and lib/platform.rb, where these forms belong. It reads a line ended by a backslash
# together with the lines it continues to, and reports them at the first. A line that is only a comment is
# skipped: one starting with # in any file but a .c file, and in a .js or .c file one starting with //, /*
# or *. A heredoc's lines are not the file's comments (#438): one that starts with # is read, unless the
# heredoc writes a script (its first line starts with #!), where such a line is that script's comment.
# A heredoc opens with << and its word with no space between (cat <<EOF): one written with a space is
# not taken for a heredoc, so its lines are read as the file's own. Any other line with one of the forms
# below is either converted to a helper of the layer, or ends with a marker that a reviewer sees in the
# diff:
#
#   x=$(stat -f %z "$f") # portable-ok: <why this line may name the form>
#
# (// portable-ok: in a .js or .c file). The marker counts only at the end of the line: its reason runs
# to the end, with no double quote or backtick in it and a single quote only inside a word (the case's),
# so a marker inside a string with code after it marks nothing. That covers a message that names a tool, a
# stand-in such as the e2e's osascript, and a case that proves a helper matches the raw form. A form the
# lint does not know still fails the Linux CI job, which runs the whole gate there.
#
# Prints one line for each line found, file:line: form: text, and exits 1; exits 0 when there is none,
# 64 on a wrong call. Ruby, as the gate already needs it: one regular expression dialect on every host,
# where grep's differs between BSD and GNU.
set -u
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[ $# -le 1 ] || { echo "usage: test/lint-portable.sh [tree]" >&2; exit 64; }
tree=${1:-$SRC}
# A trailing slash would cut every path the lint prints by one character (#438).
while [ "$tree" != / ] && [ "${tree%/}" != "$tree" ]; do tree=${tree%/}; done
[ -d "$tree" ] && [ -f "$tree/fabrikito" ] || { echo "lint-portable: $tree is not a tree with fabrikito in it" >&2; exit 64; }
exec ruby - "$tree" <<'RUBY'
require "find"
tree = ARGV[0]
# A command's option: the tool's name, then any words up to the end of that command (|, ;, &, a closing
# parenthesis or a backtick), then a cluster of letters with the option's letter among them. So the
# option is found in a cluster, after other options and after an option's argument, as well as alone
# (#438). A quoted word may hold any of those characters.
WORD = %q{(?:'[^']*'|"[^"]*"|[^\s|;&)`'"])+}
# An option that takes an argument may have it attached, a number or a format right after the letter: for
# those (arg), anything may follow the letter. Any other option's letters must end the word.
def opt(tool, letter, long = nil, arg: false)
  flag = arg ? "-[A-Za-z]*#{letter}" : "-[A-Za-z]*#{letter}[A-Za-z]*\\b"
  flag = "(?:#{flag}|#{Regexp.escape(long)})" if long
  /\b#{tool}(?:\s+#{WORD})*?\s+#{flag}/
end
FORMS = [
  ["stat -f", opt("stat", "f", arg: true)], # portable-ok: the lint's own list
  ["stat -c", opt("stat", "c", arg: true)], # portable-ok: the lint's own list
  ["date -r", opt("date", "r", arg: true)], # portable-ok: the lint's own list
  ["date -d", opt("date", "d", arg: true)], # portable-ok: the lint's own list
  ["sed -i", opt("sed", "i", "--in-place", arg: true)], # portable-ok: the lint's own list
  ["mv -n", opt("mv", "n")], # portable-ok: the lint's own list
  ["cp -c", opt("cp", "c")], # portable-ok: the lint's own list
  ["--reflink", /--reflink/], # portable-ok: the lint's own list
  ["lsof", /\blsof\b/], # portable-ok: the lint's own list
  ["osascript", /\bosascript\b/], # portable-ok: the lint's own list
  ["shasum", /\bshasum\b/], # portable-ok: the lint's own list
  ["sha256sum", /\bsha256sum\b/], # portable-ok: the lint's own list
  ["/proc/", %r{/proc/}], # portable-ok: the lint's own list
  ["/Volumes/", %r{/Volumes/}], # portable-ok: the lint's own list
  ["Library/Application Support", %r{Library/Application Support}], # portable-ok: the lint's own list
  ['"Library"', /"Library"/], # portable-ok: the lint's own list
  ["RUBY_PLATFORM", /\bRUBY_PLATFORM\b/], # portable-ok: the lint's own list
  ["uname", /\buname\b/] # portable-ok: the lint's own list
].freeze
LAYER = %w[lib/platform.sh lib/platform.rb].freeze
# At the end of the line only: see the header.
MARK = %r{(#|//)\s*portable-ok:\s*(?:[^\s"`']|\w'\w)(?:[^"`']|(?<=\w)'(?=\w))*\z}
# A heredoc's opening: << (or <<- or Ruby's <<~) and its word, quoted or not, with no space between,
# which leaves out Ruby's `list << item`; <<< is a here-string, not a heredoc. So a shell heredoc written
# with a space (`cat << EOF`) is not read as one either: its lines are read as the file's own.
HEREDOC = /(?<!<)<<([-~]?)(['"]?)([A-Za-z_]\w*)\2/

files = []
files << "fabrikito" if File.file?(File.join(tree, "fabrikito"))
%w[lib test].each do |top|
  dir = File.join(tree, top)
  next unless File.directory?(dir)
  Find.find(dir) do |p|
    next if File.symlink?(p) || !File.file?(p)
    files << p[(tree.length + 1)..-1]
  end
end
files = (files - LAYER).sort

found = 0
files.each do |rel|
  slashes = rel.end_with?(".js", ".c")
  code = !slashes
  lines = File.binread(File.join(tree, rel)).each_line.map(&:chomp)
  heredocs = [] # the heredocs opened and not yet ended: [indent allowed, word]
  script = false # the heredoc being read writes a script: its first line starts with #!
  body_first = false
  logical = nil # the line a backslash continues: [first line number, text so far]
  lines.each_with_index do |line, i|
    n = i + 1
    if heredocs.any?
      indent, word = heredocs.first
      if (indent ? line.strip : line.rstrip) == word
        heredocs.shift
        body_first = true if heredocs.any?
        next
      end
      in_heredoc = true
      script = line.start_with?("#!") if body_first
      body_first = false
    else
      in_heredoc = false
    end
    next if in_heredoc && script && !logical && line =~ /\A\s*#/
    unless logical || in_heredoc
      next if line =~ /\A\s*#/ && !rel.end_with?(".c")
      next if slashes && line =~ %r{\A\s*(//|/\*|\*)}
    end
    if code && !in_heredoc
      line.scan(HEREDOC) { |dash, _q, word| heredocs << [!dash.empty?, word] }
      body_first = true if heredocs.any?
    end
    text = logical ? "#{logical[1]} #{line.strip}" : line
    first = logical ? logical[0] : n
    if line =~ /(?<!\\)(\\\\)*\\\z/ && i + 1 < lines.length
      logical = [first, text.sub(/\\\z/, "").rstrip]
      next
    end
    logical = nil
    next if text =~ MARK
    hits = FORMS.select { |_, re| text =~ re }.map(&:first)
    next if hits.empty?
    found += 1
    puts "#{rel}:#{first}: #{hits.join(", ")}: #{text.strip[0, 160]}"
  end
end
if found > 0
  puts "lint-portable: #{found} line(s) name a platform's own form outside lib/platform.sh and lib/platform.rb: use the layer's helper, or end the line with # portable-ok: <reason>"
  exit 1
end
puts "lint-portable: no platform form outside the layer (#{files.length} files)"
RUBY
