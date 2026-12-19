#!/usr/bin/env bash
# The scan of the e2e's removes (#760): no rm, rmdir or git worktree remove in the files named takes an
# expansion without quotes. Such a remove takes whatever that expansion is cut or globbed into. The refusal
# of odd paths at entry (test/e2e-entry.sh) is what protects; this is the second line.
#
#   test/e2e-removes.sh <file>...
#
# Prints one line per such remove, `test/<file>:<line>: <command> <word>`, and exits 1 when there is one,
# 0 when there is none, 2 when it cannot read a file. It reads the files only, and runs nothing of them.
# Two callers: test/e2e-entry.sh, which the live area runs in every whole run, scans test/e2e.sh and every
# area file; and test/e2e.sh itself, in a run narrowed by E2E_AREAS, scans the same files as one case of
# its own, so a defect in a test file shows at the author's narrowed run too, not first in the whole run.
# The reader below splits a line into words as a shell would, as far as that needs: quotes, $'...',
# $(...) and comments.
set -u
[ $# -ge 1 ] || { echo "usage: test/e2e-removes.sh <file>..." >&2; exit 64; }
for xr_f in "$@"; do [ -f "$xr_f" ] && [ -r "$xr_f" ] || { echo "test/e2e-removes.sh: cannot read $xr_f" >&2; exit 2; }; done
# The program goes to ruby on stdin (ruby -), so no shell quoting touches it.
xr_out=$(ruby - "$@" 2>&1 <<'RUBY'
def words(line)
  out = []; i = 0; n = line.length; q = nil; start = nil; unq = false
  push = lambda { |e| out << [line[start...e], unq] if start; start = nil; unq = false }
  while i < n
    c = line[i]
    if q == "'" then q = nil if c == "'"; i += 1; next end
    if q == '"'
      if c == '\\' && i + 1 < n then i += 2; next end
      q = nil if c == '"'; i += 1; next
    end
    if c == '\\' && i + 1 < n then start ||= i; i += 2; next end
    if c == "'" || c == '"' then start ||= i; q = c; i += 1; next end
    break if c == '#' && start.nil?
    if c == '$'
      start ||= i
      if line[i, 2] == "$'"
        j = i + 2; j += (line[j] == '\\' ? 2 : 1) while j < n && line[j] != "'"
        i = j + 1; next
      end
      if line[i, 2] == '$('
        depth = 0; j = i + 1
        while j < n
          depth += 1 if line[j] == '('
          if line[j] == ')' then depth -= 1; break if depth.zero? end
          j += 1
        end
        unq = true; i = j + 1; next
      end
      unq = true; i += 1; next
    end
    if c == ' ' || c == "\t" then push.call(i); i += 1; next end
    if ';&|(){}<>'.include?(c) then push.call(i); out << [c, nil]; i += 1; next end
    start ||= i; i += 1
  end
  push.call(n); out
end
ARGV.each do |f|
  File.read(f, encoding: 'UTF-8').each_line.with_index(1) do |line, ln|
    cmd = nil; atcmd = true; prev = nil
    words(line.chomp).each do |w, u|
      if u.nil? then next if w == '<' || w == '>'; cmd = nil; atcmd = true; next end
      if atcmd
        next if w =~ /\A[A-Za-z_][A-Za-z0-9_]*=/ || %w[if then else elif do ! while until env command exec].include?(w)
        cmd = %w[rm rmdir].include?(w) ? w : (w == 'git' ? :git : nil); prev = nil; atcmd = false; next
      end
      # git ... worktree remove <path>: from `remove` on, its arguments are removes too
      if cmd == :git then cmd = 'git worktree remove' if prev == 'worktree' && w == 'remove'; prev = w; next end
      puts "#{f.sub(%r{\A.*/test/}, 'test/')}:#{ln}: #{cmd} #{w}" if cmd && u && !w.start_with?('-')
    end
  end
end
RUBY
) || { printf '%s\n' "$xr_out" >&2; echo "test/e2e-removes.sh: the scan did not run to its end" >&2; exit 2; }
[ -z "$xr_out" ] && exit 0
printf '%s\n' "$xr_out"
exit 1
