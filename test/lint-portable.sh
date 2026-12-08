#!/usr/bin/env bash
# The portability lint (docs/design-linux.md, section 2; #380): fails on a platform's own form outside the
# platform layer, so a BSD or GNU form cannot come back into shared code unseen.
#
#   test/lint-portable.sh [tree]     the tree to lint; this one if not given
#
# It reads fabrikito, every file under lib/ and test/ (test/guard/tmux among them), and leaves out
# lib/platform.sh and lib/platform.rb, where these forms belong. A line that is only a comment is skipped:
# one starting with # in any file, and in a .js or .c file one starting with //, /* or *. Any other line
# with one of the forms below is either converted to a helper of the layer, or ends with a marker that a
# reviewer sees in the diff:
#
#   x=$(stat -f %z "$f") # portable-ok: <why this line may name the form>
#
# (// portable-ok: in a .js or .c file). That covers a message that names a tool, a stand-in such as the
# e2e's osascript, and a case that proves a helper matches the raw form. A form the lint does not know
# still fails the Linux CI job, which runs the whole gate there.
#
# Prints one line for each line found, file:line: form: text, and exits 1; exits 0 when there is none,
# 64 on a wrong call. Ruby, as the gate already needs it: one regular expression dialect on every host,
# where grep's differs between BSD and GNU.
set -u
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[ $# -le 1 ] || { echo "usage: test/lint-portable.sh [tree]" >&2; exit 64; }
tree=${1:-$SRC}
[ -d "$tree" ] && [ -f "$tree/fabrikito" ] || { echo "lint-portable: $tree is not a tree with fabrikito in it" >&2; exit 64; }
exec ruby - "$tree" <<'RUBY'
require "find"
tree = ARGV[0]
# The forms of section 2, each with the name it is reported by. A flag may come after others (stat -L -c).
FORMS = [
  ["stat -f", /\bstat(\s+-[A-Za-z]+)*\s+-f\b/], # portable-ok: the lint's own list
  ["stat -c", /\bstat(\s+-[A-Za-z]+)*\s+-c\b/], # portable-ok: the lint's own list
  ["date -r", /\bdate\s+-r/], # portable-ok: the lint's own list
  ["date -d", /\bdate\s+-d/], # portable-ok: the lint's own list
  ["sed -i", /\bsed(\s+-[A-Za-z]+)*\s+(-[A-Za-z]*i|--in-place)/], # portable-ok: the lint's own list
  ["mv -n", /\bmv(\s+-[A-Za-z]+)*\s+-n\b/], # portable-ok: the lint's own list
  ["cp -c", /\bcp(\s+-[A-Za-z]+)*\s+-c\b/], # portable-ok: the lint's own list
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
MARK = %r{(#|//)\s*portable-ok:\s*\S}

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
  File.binread(File.join(tree, rel)).each_line.with_index(1) do |line, n|
    line = line.chomp
    next if line =~ /\A\s*#/ && !rel.end_with?(".c")
    next if slashes && line =~ %r{\A\s*(//|/\*|\*)}
    next if line =~ MARK
    hits = FORMS.select { |_, re| line =~ re }.map(&:first)
    next if hits.empty?
    found += 1
    puts "#{rel}:#{n}: #{hits.join(", ")}: #{line.strip[0, 160]}"
  end
end
if found > 0
  puts "lint-portable: #{found} line(s) name a platform's own form outside lib/platform.sh and lib/platform.rb: use the layer's helper, or end the line with # portable-ok: <reason>"
  exit 1
end
puts "lint-portable: no platform form outside the layer (#{files.length} files)"
RUBY
