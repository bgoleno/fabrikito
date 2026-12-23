# Runs one heavy command (a full gate, an e2e run) at a time across every seat of every team on this
# host, and anyone's shell (#214). fabrikito run-exclusive execs this before it reads a team file:
#
#   ruby lib/run_exclusive.rb [--] <command> [args...]
#
# The command is an argument list, never a shell string (a pipeline is `bash -c '...'`), and the exit
# status is the command's (128 + the signal when a signal ended it). While another run holds the lock,
# this waits, however long it takes, and says who holds it and since when; it never fails for a busy
# lock. Ctrl-C or TERM while waiting exits 130 or 143 without running the command.
#
# The lock is a flock on one file per user, outside every team's state folder and checkout:
# <lock folder>/run-exclusive.lock under the home folder from the user database (Platform.lock_dir, #378:
# <home>/Library/Application Support/fabrikito on macOS, <home>/.local/state/fabrikito on Linux),
# not $HOME, so every seat, team and checkout of this user finds the same file. Not the per-user T/
# folder: macOS removes files there that have not been used for some days, and a lock whose name is
# removed while a run holds it no longer makes the next run wait (tl on #214). FABRIKITO_RUN_LOCK names
# another file instead (the e2e uses its own).
#
# The old names (#273): before the rename the folder was software-factory/ and the variables
# FACTORY_RUN_LOCK and FACTORY_RUN_EXCLUSIVE_HELD. In 0.4.0 the old variables are still read
# (the new one wins when both are set), and a run on the default lock also holds the old default lock
# and writes the old holder record and variable, so that a checkout that still has the old names
# excludes this one, and the other way round, and nests with it. It takes the old lock through the old
# lock's own queue, after the new one, so no run of either version is passed there. Remove the
# fallback, and the old folder with it, in the release after 0.4.0 (docs/gate.md). The old folder is
# macOS's only (Platform.legacy_lock_dir): no Linux host ever had a lock there (#378).
#
# A host may let more than one run hold the lock at once (#559): run-exclusive.slots in the lock's folder
# holds the number (1 when absent), and FABRIKITO_RUN_SLOTS may only lower it. Each place is a lock file
# of its own: the lock itself and <lock>.2 ... <lock>.N (slots_in_force, wait_for).
#
# Waiting runs get the lock in the order they arrived (#283). Each takes a ticket, a file named by its
# arrival time in <lock>.queue/, flocked for as long as the run waits; only the earliest live ticket
# tries the lock. The system drops a flock when its process ends however it ends (even SIGKILL), so a
# killed waiter's ticket is found stale by the next poll and removed: its place is never stuck.
#
# System ruby 2.6: no gems, no endless methods.
require "json"
require "etc"
require "fileutils"
require "shellwords"
# platform.rb is required by a path relative to this file's folder, made the working folder for that
# require only (#465). On macOS, Ruby 2.6's File.expand_path drops U+200C (and the other characters #442
# names) from an absolute path, and require_relative, require and load all expand the path they get: an
# install folder whose name holds one failed to load here. A relative path is expanded against the working
# folder as getcwd returns it, which keeps every character. Dir.chdir changes the process's folder for the
# block (it warns when nested and is not thread-safe): this file is run only as a script, never required
# from inside another chdir block, and no thread is started before this line.
Dir.chdir(__dir__) { require "./platform" }

HOST_ID = Platform.host_id # this host's id, beside the pid in a holder record (#704)
LOCK_POLL = 2       # seconds between tries while the lock is busy
TICKET_STALE = 10   # seconds: a waiting run touches its ticket every poll; one untouched this long is not waiting (#283)
# Seconds between "still waiting" lines. A test's stand-in that loads this file can set it lower first
# (test/e2e/exclusive.sh, #390): at 300 no case would see one.
REMIND = 300 unless defined?(REMIND)

def say(msg)
  $stderr.puts "run-exclusive: #{msg}"
end

def die(msg, code = 1)
  say "error: #{msg}"
  exit code
end

# Paths, arguments and variables are bytes. Under LC_ALL=C ruby reads them as ASCII, so one that is not
# would fail the JSON of the record, a regexp or the joining of two strings, and a run that only has to
# wait or run a command would end in a stack trace instead. The bytes stay as they are.
def utf8(s)
  s.dup.force_encoding("UTF-8")
end

args = ARGV.dup
# `ruby lib/run_exclusive.rb --slots` prints the number of runs at once in force and where it came from,
# and runs nothing (fabrikito check, #559).
show_slots = args == ["--slots"]
# `ruby lib/run_exclusive.rb --holders` prints each run that holds a slot of the lock now, and runs nothing
# (fabrikito pause, #704). See the block after --slots's below.
show_holders = args == ["--holders"]
# `ruby lib/run_exclusive.rb --try [--] <command> [args...]` (#236) takes the lock only if it can at once, for a
# caller that must not wait: the stop gate, whose wait would count against its own time limit. A run that
# takes it runs the command as any run does: the same holder record, the same nesting, the lock released when
# it ends. Otherwise it runs nothing and exits with TRY_BUSY, saying on stderr who holds the lock and since
# when. It never passes a run already waiting in the queue (#283): a live ticket there counts as busy,
# however free a slot is between that run's polls. try_for below.
try = args.first == "--try"
args.shift if try
args.shift if args.first == "--"
die("usage: fabrikito run-exclusive [--try] -- <command> [args...]", 64) if args.empty?
# 75 is EX_TEMPFAIL of sysexits.h, "a temporary failure; the user is invited to retry": the lock is busy now,
# and the same call may succeed later. No other way out of this file uses it (64 usage, 1 a refusal, 127 a
# command that cannot be run, 128 + a signal). A command can exit 75 itself, so a caller that must tell the
# two apart has the command mark that it started (lib/stop_gate.sh does).
TRY_BUSY = 75

lock_var = ENV["FABRIKITO_RUN_LOCK"].to_s.empty? ? "FACTORY_RUN_LOCK" : "FABRIKITO_RUN_LOCK"
lock = ENV[lock_var].to_s
# A relative path would name a different lock in each caller's folder (tl on #240).
die("#{lock_var} must be an absolute path, not #{lock}", 64) unless lock.empty? || lock.start_with?("/")
legacy = nil
default_lock = lock.empty?
if default_lock
  home = (Etc.getpwuid(Process.uid).dir rescue nil).to_s
  die("cannot find this user's home folder in the user database, so there is no place for the lock") if home.empty?
  lock = File.join(Platform.lock_dir(home), "run-exclusive.lock")
  # Its normal path, like the new lock's below and like an older checkout's own name for it: the nesting
  # check compares the two as strings, and a home folder given with a "." or a doubled slash inside
  # would otherwise make an old-name run inside this one wait for its parent for good (tl on #361).
  old = Platform.legacy_lock_dir(home)
  legacy = utf8(File.expand_path(File.join(old, "run-exclusive.lock"))) if old
end
# File.expand_path, not the Pathname spelling team_config.rb uses for configured paths (#442): on macOS it
# leaves some invisible characters (U+200C-U+200F, U+202A-U+202E, U+FEFF) out of a FABRIKITO_RUN_LOCK that
# holds one, but every fabrikito, an older checkout too, spells the lock this way, and one lock is shared only
# when all of them name it alike. The home folder of the legacy lock above comes from the user database.
lock = utf8(File.expand_path(lock))
legacy_holder = legacy && "#{legacy}.holder"
slots_file = File.join(File.dirname(lock), "run-exclusive.slots")

# How many runs may hold the lock at once (#559). The host file run-exclusive.slots in the lock's folder
# holds the number, 1 when it is absent; FABRIKITO_RUN_SLOTS may only lower it (the smaller of the two
# holds), so a variable that reaches a seat's or a job's environment cannot raise it for every team on the
# host (tl on #559). No team file sets it. A number that is not a whole number from 1 to this host's
# core count is refused, naming it and where it came from, and nothing runs. The file is read only as
# a regular file of this user's that its group and others cannot write: the lock folder's own checks
# (lock_dir!) make the folder this user's alone, and these keep a link or another's file out of it too.
# Returns [number, where it came from], or raises SlotsError with the refusal.
class SlotsError < StandardError; end

def slots_value(v, where, cores)
  return v.to_i if v =~ /\A[1-9][0-9]*\z/ && v.to_i <= cores
  raise SlotsError, "#{where} '#{shown(v)}', not a whole number from 1 to this host's #{cores} cores, so nothing was run: give a number in that range#{where.start_with?("FABRIKITO") ? ", or unset it" : ", or remove the file for 1"}"
end

def slots_in_force(file)
  cores = Etc.nprocessors
  host = 1
  from = "the default: there is no #{file}"
  begin
    st = File.lstat(file)
    if st.symlink? || !st.file? || st.nlink > 1
      raise SlotsError, "#{file} is a symlink, a hard link or not a regular file, and the number of runs at once is never read through one, so nothing was run: remove that exact path"
    end
    if st.uid != Process.uid || (st.mode & 0o022) != 0
      raise SlotsError, format("%s is owned by another user or can be written by its group or others (mode %o), and the number of runs at once is never read from it, so nothing was run: make it yours alone (chmod go-w), or remove it", file, st.mode & 0o777)
    end
    # The file opened is checked again, as open_lock does: what the name led to at the lstat may have
    # been replaced before the open (sec on #568).
    v = File.open(file, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |f|
      fs = f.stat
      unless fs.file? && fs.nlink == 1 && fs.uid == Process.uid && (fs.mode & 0o022) == 0 && fs.dev == st.dev && fs.ino == st.ino
        raise SlotsError, "#{file} changed while it was read, so nothing was run: run again"
      end
      f.read(64).to_s
    end
    v = utf8(v).scrub.sub(/\n\z/, "")
    host = slots_value(v, "#{file} holds", cores)
    from = "from #{file}"
  rescue Errno::ENOENT
    nil
  rescue SystemCallError => e
    raise SlotsError, "cannot read #{file} (#{e.message}), so nothing was run"
  end
  env = ENV["FABRIKITO_RUN_SLOTS"].to_s
  return [host, from] if env.empty?
  low = slots_value(utf8(env).scrub, "FABRIKITO_RUN_SLOTS is", cores)
  return [host, from] if low >= host
  [low, "FABRIKITO_RUN_SLOTS=#{low}, lowering #{host} in #{file}"]
end

def alive?(pid)
  return false unless pid.is_a?(Integer) && pid > 0
  Process.kill(0, pid)
  true
rescue Errno::ESRCH
  false
rescue Errno::EPERM
  true
end

# The holder record: who took the lock, written by the holder just after it took it. A waiter can read
# the record of a run that has ended (it is removed at the end, but a killed run leaves it), or none.
def record(holder)
  j = File.open(holder, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) { |f| f.stat.file? ? f.read(65_536) : nil }
  j && JSON.parse(j)
rescue StandardError
  nil
end

# The record's fields come from another run (its folder, its command), so these characters in them are
# shown escaped, as their bytes, never sent to the terminal that reads this (sec on #240): the control
# characters (C0, DEL, C1); Unicode's format characters (\p{Cf}: the bidi controls, the zero-width ones,
# the BOM, the soft hyphen), which would reorder or hide part of the line; and its line and paragraph
# separators (\p{Zl}, \p{Zp}), which would split it (#443). Ruby 2.6's [[:cntrl:]] matches none of the
# Unicode ones. A zero-width joiner inside an emoji in a folder name is escaped too: acceptable for a
# diagnostic line. Other text (é, ✓, CJK) is shown as it is.
def shown(x)
  x.to_s.gsub(/[[:cntrl:]\u007f-\u009f\p{Cf}\p{Zl}\p{Zp}]/) { |c| c.bytes.map { |b| format("\\x%02X", b) }.join }
rescue StandardError
  "?"
end

# Whether a holder record names a live run of this host. A record holds this host's id beside its pid (#704):
# a lock a team keeps in its state folder (FABRIKITO_RUN_LOCK) can be carried to another host with it, and
# a pid recorded there may be a live process here. One from another host names no holder here: the flock
# itself is the host's own, so a lock carried with the folder is free on arrival.
def holder_alive?(rec)
  rec.is_a?(Hash) && !Platform.foreign_host?(rec["host"], HOST_ID) && alive?(rec["pid"])
end

def who(rec)
  return "an unknown holder" unless holder_alive?(rec)
  "#{shown(rec["who"])} (pid #{rec["pid"]}, in #{shown(rec["cwd"])}), holding since #{shown(rec["since"])}: #{shown(rec["cmd"])}"
end

# The holder of a lock as a waiting run reports it. In 0.4.0 the holder of the new default lock also
# takes the old-name lock (#273), and while it waits for that one its record says so: it holds the new
# lock but has not started its command, which can take a whole run of an older checkout. A waiting run
# then says so and names who holds the old-name lock, rather than reporting a plain holder that seems
# hung (#390). old_lock: the old-name lock, on the default lock only (nil for a lock named by a
# variable, whose holder never takes the old one). This part goes with the old names after 0.4.0.
def holder_shown(holder, old_lock)
  rec = record(holder)
  plain = who(rec)
  return plain unless old_lock && holder_alive?(rec) && rec["waiting_for_old_lock"] == true
  old = record("#{old_lock}.holder")
  # The two records are read one after the other. If the holder took the old lock and wrote both in
  # between, the old record is its own: it is not waiting any more, so it reads as a plain holder (tl on #441).
  return plain if old.is_a?(Hash) && old["pid"] == rec["pid"]
  "#{plain}. It has not started its command yet: it is waiting for the old-name lock (#{old_lock}, the lock of a checkout from before the rename), held by #{who(old)}"
end

# Nesting: a run-exclusive inside the command of another (a gate script that calls it again) would wait
# for itself forever. The holder hands its command FABRIKITO_RUN_EXCLUSIVE_HELD=<lock>:<its pid>, and an
# inner call on the same lock runs its command directly, but only while the record names that pid and
# that pid is alive. The variable alone is not enough: anything the command leaves running (a tmux
# server started under the lock) keeps it for every shell it starts later, and those would then skip
# the lock for good (tl on #214). The old variable FACTORY_RUN_EXCLUSIVE_HELD counts too (#273), for a
# holder that has the old names: its lock is this one when FACTORY_RUN_LOCK named it, or the old default.
# With more than one run at once (#559) the parent may hold any slot of the lock: the lock file itself
# (slot 1) or <lock>.<n> (slot n), so the variable may name either (tl on #559). slots: whether a slot
# file counts; the old-name lock has none.
# A slot file is matched as bytes, not by a pattern made from the lock's path: ruby 2.6 cannot build one
# from a path that is not valid UTF-8, and would end the run in a stack trace before lock_dir! could
# refuse the folder with its message (tl on #568).
def slot_file_of?(name, lk)
  pre = lk.b + ".".b
  b = name.b
  b.start_with?(pre) && b[pre.size..-1].match?(/\A[1-9][0-9]*\z/n)
end

def held_by_parent?(value, lk, slots = false)
  m = utf8(value.to_s).scrub.match(/\A(.+):(\d+)\z/)
  return false unless m && (m[1] == lk || (slots && slot_file_of?(m[1], lk)))
  rec = record("#{m[1]}.holder")
  holder_alive?(rec) && rec["pid"] == m[2].to_i
end

# --slots and --holders run nothing, so they never nest: they go on to the folder's checks below (sec on #717).
if !show_slots && !show_holders && [[ENV["FABRIKITO_RUN_EXCLUSIVE_HELD"], lock, true], [ENV["FACTORY_RUN_EXCLUSIVE_HELD"], lock, true], [ENV["FACTORY_RUN_EXCLUSIVE_HELD"], legacy, false]]
   .any? { |value, lk, s| lk && held_by_parent?(value, lk, s) }
  begin
    exec([args[0], args[0]], *args[1..-1])
  rescue SystemCallError => e
    die("cannot run #{args[0]}: #{e.message}", 127)
  end
end

# The folder is made owner-only. Neither it nor the lock may be a link, or anything but a folder and a
# regular file with one name: the lock would then be taken on some other file (#194's checks).
# parents: the folders on the way to it are made too, owner-only, for the default lock only (#378): a
# Linux home has no .local/state until something makes it. A lock named by the variable is not: a
# mistyped folder there would make a lock that no other run finds.
# Each folder is made with an explicit mode, which a umask can only narrow (Ubuntu's 0002 included).
def lock_dir!(dir, parents = false)
  begin
    FileUtils.mkdir_p(File.dirname(dir), mode: 0o700) if parents
  rescue SystemCallError => e
    die("cannot make #{File.dirname(dir)}: #{e.message}")
  end
  begin
    Dir.mkdir(dir, 0o700)
  rescue Errno::EEXIST
    nil
  rescue SystemCallError => e
    die("cannot make #{dir}: #{e.message}")
  end
  st = File.lstat(dir)
  die("#{dir} is a symlink or not a folder, and the lock is never taken through one: remove that exact path") if st.symlink? || !st.directory?
  # The user's own and closed to others, as the queue is (#392): whoever can write in the folder can
  # replace the lock file with another, and a run that opened the new one would not wait for a run that
  # holds the old one. Checked for every lock folder this run takes a lock in: the variable's, the
  # default one and the old-name one. A folder made above is owner-only and passes.
  if st.uid != Process.uid
    die("#{dir} is owned by another user, and the lock is never taken in it: name a lock in a folder of your own with FABRIKITO_RUN_LOCK, or have that folder moved aside")
  end
  # Its ACL too (#405), which can let others write in a folder whose mode bits are owner-only. Read through
  # the platform layer; where its tool is missing or fails, the other checks still hold and a refusal says
  # the ACL was not read, and the mode below is read as it shows.
  ents, acl_why, group = Platform.acl_opening(dir, [st.uid], :folder)
  if ents && !ents.empty?
    die(format("%s has an ACL that lets others write in it (%s), and the lock is never taken in it: remove the ACL (%s %s), or move it aside", dir, acl_shown(ents), Platform.acl_clear, quoted(dir)))
  end
  if open_bits(st, group) != 0
    die(format("%s can be written by its group or by others (mode %o), and the lock is never taken in it: make it yours alone (chmod go-w %s), or move it aside%s", dir, st.mode & 0o777, quoted(dir), acl_unread(acl_why)))
  end
  parent_dir!(dir)
end

# The folder the lock folder is in (#405): whoever can add or remove a folder there can move the lock folder
# aside and make another in its place, and the next run would take a lock in that one. Refused when it is
# owned by a user other than this one and root, when its ACL lets others add or remove a folder, or when its
# group or others can write it without the sticky bit (which keeps each name to its owner, as /tmp's).
# Only that one folder is read: a folder above it that others can write could still move it aside, and
# that is not checked. Read at its real path, so the ACL tool reads the folder and not a link to it.
def parent_dir!(dir)
  parent = File.dirname(dir)
  real = File.realpath(parent)
  pst = File.stat(real)
  if pst.uid != Process.uid && pst.uid != 0
    die("#{dir} is in #{parent}, which another user owns, and the lock is never taken there: that user could move the lock folder aside. Name a lock in a folder of your own with FABRIKITO_RUN_LOCK")
  end
  # The user who runs the lock is no threat to it: an entry for that user in a root-owned folder's ACL
  # (Finder's Sharing & Permissions writes one) does not count.
  ents, acl_why, group = Platform.acl_opening(real, [pst.uid, Process.uid].uniq, :parent)
  if ents && !ents.empty?
    die(format("%s is in %s, whose ACL lets others add or remove a folder there (%s), and the lock is never taken there: they could move the lock folder aside. Remove those entries from it, or name a lock in another folder with FABRIKITO_RUN_LOCK", dir, parent, acl_shown(ents)))
  end
  if open_bits(pst, group) != 0 && (pst.mode & 0o1000).zero?
    die(format("%s is in %s, which its group or others can write (mode %o) without the sticky bit, and the lock is never taken there: they could move the lock folder aside. Close it (chmod go-w %s) or make it sticky (chmod +t %s), or name a lock in another folder with FABRIKITO_RUN_LOCK%s", dir, parent, pst.mode & 0o777, quoted(parent), quoted(parent), acl_unread(acl_why)))
  end
rescue SystemCallError => e
  die("cannot read #{File.dirname(dir)}: #{e.message}")
end

# The group and other write bits of a folder's mode (0o022 at most), with its group's own write taken from
# <group>, Platform.acl_group's answer, when there is one. Under a Linux ACL the mode's group bits are the
# ACL's mask (#430, #459), not the group's own rights; every other entry the mask lets write is refused by
# the ACL check before this. Where the ACL was not read, or the mode's bits are the group's own, group is
# nil and the mode is read as it shows.
def open_bits(st, group)
  bits = st.mode & 0o022
  group ? (bits & 0o002) | (group[1] == 'w' ? 0o020 : 0) : bits
end

# A folder for a command in a message, quoted for a shell, to be pasted: macOS's default and old-name
# folders are under "Application Support". Shellwords.escape raises on a name that is not UTF-8 (a Linux
# filesystem takes one), and the refusal would end in a stack trace (see utf8 above), so such a name is
# quoted as bytes. A valid name is not: quoting a letter's bytes one by one splits it on the screen, and
# what the screen shows is what gets pasted.
def quoted(path)
  path.valid_encoding? ? Shellwords.escape(path) : Shellwords.escape(path.b).force_encoding(path.encoding)
end

# An ACL's entries as the tool wrote them (bytes), for a message: as UTF-8, with anything that is not
# shown as "?", so a name in an entry neither breaks the message nor reaches the terminal raw.
def acl_shown(ents)
  ents.map { |e| shown(utf8(e).scrub("?")) }.join("; ")
end

def acl_unread(why)
  why ? "; its ACL was not read (#{why})" : ""
end

# The lock file's owner and its own ACL, when the file is there (#405): a file another user owns is refused.
# On macOS a file's delete right lets a user remove
# it with no write on its folder, and the next run would take a lock on a new file while this one is
# held. Entries for the user who runs the lock do not count. A link or a file that is not regular is left
# to open_lock, which refuses it by name; where the ACL tool fails, the folder's checks still hold.
def lock_file!(lock)
  st = File.lstat(lock)
  return if st.symlink? || !st.file?
  # A file's owner can always change its ACL, and so give itself the right to remove the file.
  if st.uid != Process.uid
    die("#{lock} is owned by another user, and the lock is never taken through it: that user could remove it, or let others do so. Move it aside, or name a lock in a folder of your own with FABRIKITO_RUN_LOCK")
  end
  ents, = Platform.acl_opening(lock, [Process.uid], :file)
  if ents && !ents.empty?
    die(format("%s has an ACL that lets others remove or replace it (%s), and the lock is never taken through it: remove the ACL (%s %s), or move it aside", lock, acl_shown(ents), Platform.acl_clear, quoted(File.dirname(lock))))
  end
rescue Errno::ENOENT
  nil
rescue SystemCallError => e
  die("cannot read #{lock}: #{e.message}")
end
# fabrikito check (#559): the number of runs at once in force, and where it came from. The folder's checks
# come first, as a run's do, so check never shows a number from a folder that every run refuses (sec on
# #568); a refusal is printed as a run prints it. A folder that is not there yet is not made: the first
# run makes it, and until then the number is the default.
if show_slots
  lock_dir!(File.dirname(lock)) if (File.lstat(File.dirname(lock)) rescue nil)
  begin
    n, from = slots_in_force(slots_file)
    puts "#{n} at once (#{from})"
    exit 0
  rescue SlotsError => e
    puts "error: #{e.message}"
    exit 1
  end
end
# fabrikito pause (#704): each run that holds a slot of the lock now, one line each, "<pid>\t<slot file>\t<who>",
# with "-" for the pid when its record names none. Nothing is made: a folder that is not there has no holder.
# A slot counts as held by the lock, not by its record: each slot file there is tried with a flock that does
# not wait and that is let go at once, and only one that cannot be taken is held. A record left by a run that
# has ended can name a pid the system has since given to another process (sec on #712). Every slot file
# there is tried, not only the slots in force: a run that took slot 5 under a higher number keeps it after the
# number is lowered. The number is still read through slots_in_force, so a file it refuses is refused here
# too. On the default lock the old-name lock (#273) is tried as well, since an older checkout's run holds only
# that one: whether or not the new folder is there, and with its own folder checked as the run checks it (sec on
# #717). Each file is opened for writing, as the run opens it: where flock is emulated with POSIX locks (Linux on
# NFS), an exclusive lock needs that (tl on #717). Exits 1 with the error on stderr when it cannot tell.
if show_holders
  files = []
  dir = File.dirname(lock)
  if (File.lstat(dir) rescue nil)
    lock_dir!(dir)
    begin
      slots_in_force(slots_file)
    rescue SlotsError => e
      die(e.message)
    end
    names = begin
      Dir.children(dir).map { |n| File.join(dir, n) }.select { |p| slot_file_of?(p, lock) }.sort
    rescue SystemCallError => e
      die("cannot list #{dir}: #{e.message}")
    end
    files = [lock] + names
  end
  if legacy && (File.lstat(File.dirname(legacy)) rescue nil)
    lock_dir!(File.dirname(legacy))
    files << legacy
  end
  files.each do |s|
    begin
      st = File.lstat(s)
    rescue Errno::ENOENT
      next
    rescue SystemCallError => e
      die("cannot read #{s}: #{e.message}")
    end
    die("#{s} is a symlink, a hard link or not a regular file, so whether a run holds it cannot be told") if st.symlink? || !st.file? || st.nlink > 1
    free = begin
      File.open(s, File::RDWR | File::NOFOLLOW | File::NONBLOCK) do |f|
        got = f.flock(File::LOCK_EX | File::LOCK_NB)
        f.flock(File::LOCK_UN) if got
        got
      end
    rescue Errno::ENOENT
      true
    rescue SystemCallError => e
      die("cannot open #{s}: #{e.message}")
    end
    next if free
    rec = record("#{s}.holder")
    pid = rec.is_a?(Hash) && rec["pid"].is_a?(Integer) ? rec["pid"] : "-"
    puts "#{pid}\t#{shown(s)}\t#{who(rec)}"
  end
  exit 0
end
lock_dir!(File.dirname(lock), default_lock)
# The slots (#559): slot 1 is the lock file itself, slots 2..N are <lock>.2 ... <lock>.N, each a lock of
# its own with a holder record next to it. Read after the folder's checks, as the file is in that folder.
# A waiting run tries slots 2..N before slot 1 (tl on #559): on the default lock slot 1's holder also
# takes the old-name lock (below), so it is the slot that can wait on an older checkout's run. Taken
# last, it is not left holding up a free slot 2 while it waits there. With 1 the list is the lock alone,
# and everything runs as before. A slot above a lowered number is not tried; a run that took it under a
# higher number keeps it until it ends.
begin
  slots, = slots_in_force(slots_file)
rescue SlotsError => e
  die(e.message)
end
slot_files = (2..slots).map { |k| "#{lock}.#{k}" } + [lock]
slot_files.each { |s| lock_file!(s) }

def unsafe?(path)
  st = File.lstat(path)
  st.symlink? || !st.file? || st.nlink > 1
rescue Errno::ENOENT
  false
end

def open_lock(lock)
  die("#{lock} is a symlink, a hard link or not a regular file, and the lock is never taken through one. Do not delete this file: it may be the real one, with a second name made elsewhere. Remove the other name, or move this file aside") if unsafe?(lock)
  # NOFOLLOW: a link made after the check fails the open. NONBLOCK: a FIFO does not hang it. Ruby opens
  # every file close-on-exec, so the command never holds the lock: anything it leaves running would
  # hold it otherwise, as with lockf(1), which hands it on (the e2e's tmux server outlives the run).
  f = File.open(lock, File::RDWR | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600)
  st = f.stat
  unless st.file? && st.nlink == 1
    f.close
    die("#{lock} is not a regular file with one name, and the lock is never taken through one. Do not delete this file: it may be the real one, with a second name made elsewhere. Remove the other name, or move this file aside")
  end
  f
rescue Errno::ELOOP
  die("#{lock} is a symlink, and the lock is never taken through one: remove that exact path")
rescue SystemCallError => e
  die("cannot open #{lock}: #{e.message}")
end

# The queue (#283). Tickets are named <arrival time in ns, 20 digits>-<pid>, so a sorted listing is the
# order of arrival. A ticket is made under a temporary name, flocked, and then renamed (the lock stays
# with the file), so a name that looks like a ticket is always already locked by its run.
QUEUE_RE = /\A\d{20}-\d{1,10}\z/
TMP_RE = /\A\.tmp-\d{1,10}\z/

def queue_dir!(qdir)
  begin
    Dir.mkdir(qdir, 0o700)
  rescue Errno::EEXIST
    nil
  rescue SystemCallError => e
    die("cannot make #{qdir}: #{e.message}")
  end
  st = File.lstat(qdir)
  die("#{qdir} is a symlink or not a folder, and the queue is never kept in one: remove that exact path") if st.symlink? || !st.directory?
  die("#{qdir} is owned by another user or open to others, and the queue is never kept in one: move it aside") if st.uid != Process.uid || (st.mode & 0o022) != 0
end

# Returns [open file, path]. The file's flock is the ticket's life: it ends with this run.
def take_ticket(qdir)
  3.times do
    name = format("%020d-%d", Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond), Process.pid)
    tmp = File.join(qdir, ".tmp-#{Process.pid}")
    begin
      # Inside the retry: the last run to leave may remove the folder between the mkdir and the lstat in
      # queue_dir!, or between it and the open below (tl on #284).
      queue_dir!(qdir)
      File.unlink(tmp) if File.symlink?(tmp) || File.exist?(tmp)
      f = File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600)
      f.flock(File::LOCK_EX)
      path = File.join(qdir, name)
      File.rename(tmp, path)
      return [f, path]
    rescue Errno::ENOENT
      next # the last run left and removed the empty folder between the mkdir and the open: make it again
    rescue SystemCallError => e
      (File.unlink(tmp) rescue nil)
      die("cannot take a place in the queue #{qdir}: #{e.message}")
    end
  end
  die("cannot take a place in the queue #{qdir}")
end

# Whether the run that made this ticket is alive: its flock is still held. A ticket nobody holds is
# stale (its run was killed) and is removed. Anything that is not a regular file with one name is not a
# ticket: only its name is removed, never what it leads to. A ticket that cannot be read counts as
# stale: a place in line is not worth a wait that never ends.
def live_ticket?(path)
  st = File.lstat(path)
  unless st.file? && st.nlink == 1
    (File.unlink(path) rescue nil)
    return false
  end
  f = File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK)
  begin
    # Held, and touched lately: a run that is waiting. Held but not touched for TICKET_STALE seconds: its
    # run is stopped (Ctrl-Z, kill -STOP) or hung, and a ticket like that must not hold up the line while
    # the lock is free. Its run finds the ticket gone when it continues and takes a new place at the end.
    return true if !f.flock(File::LOCK_SH | File::LOCK_NB) && Time.now - f.stat.mtime <= TICKET_STALE
    cur = (File.lstat(path) rescue nil)
    fs = f.stat
    File.unlink(path) if cur && cur.dev == fs.dev && cur.ino == fs.ino
    false
  ensure
    f.close
  end
rescue SystemCallError
  false
end

# How many live runs arrived before the one whose ticket is named name.
def ahead(qdir, name)
  names = (Dir.children(qdir) rescue [])
  # A run killed between its create and its rename leaves a .tmp-<pid>. One younger than a few seconds may be
  # a run about to lock it, so it is left alone (its probe would call it stale and the run would lose its place).
  names.each { |n| live_ticket?(File.join(qdir, n)) if n =~ TMP_RE && (Time.now - (File.lstat(File.join(qdir, n)).mtime rescue Time.now)) > 5 }
  names.select { |n| n =~ QUEUE_RE && n < name }.count { |n| live_ticket?(File.join(qdir, n)) }
end

# Until the command is about to start, a signal ends this run (130, 143, 129) without running it. From
# then on it is passed on to the command, and the command's own end decides the exit status. A signal
# that arrives while the command is being started is held and passed on once its pid is known. CONT
# follows it: a stopped command (a background job that touched the terminal) acts on no signal until it
# is continued, and it would keep the lock for the whole host (qa on #240).
child = nil
spawning = false
pending = nil
pass_on = lambda do |s|
  begin
    Process.kill(s, child)
    Process.kill("CONT", child)
  rescue SystemCallError
    nil
  end
end
{ "INT" => 130, "TERM" => 143, "HUP" => 129 }.each do |s, code|
  trap(s) do
    if child then pass_on.call(s)
    elsif spawning then pending ||= s
    else exit(code)
    end
  end
end

# Tries each slot file in turn, once, without waiting, and returns [the open file with the lock on it, the
# slot file it holds, whether a slot's name had moved]; [nil, nil, moved] when none was taken.
def try_slots(files)
  moved = false
  files.each do |s|
    f = open_lock(s)
    if f.flock(File::LOCK_EX | File::LOCK_NB)
      # The lock is on the open file, not the name. A waiter can open the file, have its name removed
      # and made again by another run, then lock the old file once its holder ends: it would hold a
      # lock nobody else takes, and overlap the run on the new file. So the name must still lead to
      # the file locked; if not, it tries again, on what the name leads to now (tl on #214).
      cur = (File.lstat(s) rescue nil)
      fs = f.stat
      return [f, s, moved] if cur && cur.file? && !cur.symlink? && cur.dev == fs.dev && cur.ino == fs.ino
      moved = true
    end
    f.close
  end
  [nil, nil, moved]
end

# --try (#236): takes a slot of the lock now or not at all, and returns [the open file with the lock on it,
# the slot file it holds, the number of runs waiting]; [nil, nil, n] when the lock is busy. A run that waits
# in the queue (#283) is never passed: while one is there, alive, the lock counts as busy, even between its
# polls, when a slot is free (every ticket's name sorts before "~", so ahead counts them all). No ticket is
# taken: this run is not in line, and leaves none behind. A slot whose name moved is tried again, as a
# waiting run does, a few times only.
def try_for(lock, files)
  qdir = "#{lock}.queue"
  3.times do
    queued = ahead(qdir, "~")
    return [nil, nil, queued] if queued > 0
    f, got, moved = try_slots(files)
    return [f, got, 0] if got
    break unless moved
  end
  [nil, nil, 0]
end

# Says why a --try run did not take the lock, and ends it with TRY_BUSY, having run nothing.
def try_busy(what, lock, files, old_lock, queued)
  held = files.reverse.map { |s| holder_shown("#{s}.holder", s == lock ? old_lock : nil) }.join("; and by ")
  line = queued.zero? ? "held by #{held}" : "#{queued} run#{queued == 1 ? " is" : "s are"} waiting for it, and it is held by #{held}"
  say "busy: #{what} (#{lock}) is not free now: #{line}. The command was not run"
  exit TRY_BUSY
end

# Waits for one lock in the order of its queue (#283), and returns the open file with the lock on it,
# whether this run had to wait, and the file it holds. files: the lock's slot files in the order they
# are tried (#559), the lock itself alone when there is one slot; the queue is the lock's own, one for
# all its slots. old_name: the lock is the old default lock (#273), and the messages say so. old_lock:
# the old-name lock that the holder of the lock itself (slot 1) may still be waiting for (holder_shown),
# or nil. on_wait: called once, when this run finds it must wait, before its first "waiting for" line.
def wait_for(lock, files, started, old_name, old_lock = nil, on_wait = nil)
  what = old_name ? "the old-name lock" : "the lock"
  at_once = files.size > 1 ? ", #{files.size} runs at once" : ""
  held_by = lambda do
    files.reverse.map { |s| holder_shown("#{s}.holder", s == lock ? old_lock : nil) }.join("; and by ")
  end
  waited = false
  reminded = Time.now
  f = nil
  got = nil
  qdir = "#{lock}.queue"
  tf, tpath = take_ticket(qdir)
  tname = File.basename(tpath)
  # However this run ends (a signal, a refusal, the end of its command) its ticket goes, and the folder
  # with it when it is the last (a leftover folder would change nothing but the listing).
  at_exit do
    (File.unlink(tpath) rescue nil)
    (tf.close rescue nil)
    (Dir.rmdir(qdir) rescue nil)
  end
  loop do
    # Show the line this run is alive (its flock does not tell a stopped run from a running one). If the
    # ticket is gone, the others took this run for stopped (it was, or the machine stalled it for
    # TICKET_STALE seconds): it takes a new place at the end. Mutual exclusion is the main lock, not this.
    begin
      File.utime(nil, nil, tpath)
    rescue SystemCallError
      (tf.close rescue nil)
      tf, tpath = take_ticket(qdir)
      tname = File.basename(tpath)
    end
    n = ahead(qdir, tname)
    # Only the earliest waiting run tries the lock, each of its slots in turn; the others wait their
    # turn, however free a slot is.
    got = nil
    moved = false
    f, got, moved = try_slots(files) if n == 0
    break if got
    # A slot whose name had moved is tried again at once, on what the name leads to now, as before #559.
    next if moved
    now = Time.now
    line = n.zero? ? "" : "; #{n} earlier run#{n == 1 ? " is" : "s are"} waiting ahead of this one"
    if !waited
      on_wait.call if on_wait
      say "waiting for #{what} (#{lock}#{at_once}), held by #{held_by.call}#{line}#{old_name ? " (the lock of a checkout from before the rename)" : ""}"
      waited = true
    elsif now - reminded >= REMIND
      say "still waiting#{old_name ? " for #{what}" : ""}, since #{started.strftime("%H:%M:%S")} (#{(now - started).round}s), for #{held_by.call}#{line}"
      reminded = now
    end
    sleep LOCK_POLL
  end
  # This run's turn is over: its ticket goes, and the next in line may try the lock.
  (File.unlink(tpath) rescue nil)
  [f, waited, got]
end

started = Time.now
if try
  f, mine, queued = try_for(lock, slot_files)
  try_busy("the lock", lock, slot_files, legacy, queued) unless mine
  waited = false
else
  f, waited, mine = wait_for(lock, slot_files, started, false, legacy)
end
holder = "#{mine}.holder"
# Only slot 1's holder, the lock file itself, takes the old-name lock (tl on #559): at most one run of
# this version is in the old queue, as before, and an older checkout's run, which knows only the old lock,
# stands in slot 1's place. So at most the set number of runs run at once on a host with both versions.
legacy = nil unless mine == lock
legacy_holder = legacy && "#{legacy}.holder"
legacy_f = nil

me = Process.pid
rec = {
  "pid" => me,
  "host" => HOST_ID,
  "who" => utf8([ENV["TEAM_ROLE"].to_s.empty? ? "a shell" : ENV["TEAM_ROLE"],
                 (ENV["TEAM_CONFIG"].to_s.empty? ? nil : File.basename(ENV["TEAM_CONFIG"], ".*"))].compact.join(" of ")).scrub,
  "since" => Time.now.strftime("%Y-%m-%dT%H:%M:%S"),
  "cwd" => utf8(Dir.pwd).scrub,
  "cmd" => utf8(args.join(" ")).scrub[0, 300],
}
# Each record is written as soon as its lock is held. The new one therefore exists while this run still
# waits for the old lock, which can be a whole run of an older checkout: a run of this version that
# waits for the new lock meanwhile is told who holds it, not "an unknown holder" (tl on #361).
# Written to a temporary name and renamed: rename replaces a link at the record's name rather than
# writing through it, and a waiter never reads half a record. The old record (#273) is the same record:
# an old-name run nested in this command, and an old-name waiter, read it at the old name.
recorded = []
write_record = lambda do |path|
  tmp = "#{path}.#{me}"
  begin
    File.unlink(tmp) if File.symlink?(tmp) || File.exist?(tmp)
    File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) { |o| o.write(JSON.generate(rec)) }
    File.rename(tmp, path)
    recorded << path unless recorded.include?(path)
  rescue SystemCallError => e
    # Without the record, a run-exclusive inside this command could not tell that its parent holds the
    # lock, and would wait for it forever, with every other run on the host behind it (tl on #240). So
    # nothing runs: the lock is released and the run fails, saying why.
    (File.unlink(tmp) rescue nil)
    recorded.each { |h| File.unlink(h) rescue nil }
    recorded.clear
    f.close
    legacy_f.close if legacy_f
    die("could not write the holder record #{path} (#{e.message}), so the command was not run: remove that exact path if it is not a regular file, or make room, then run again")
  end
end
# A run that ends before its command started (a signal while it waits for the old lock, a refusal of
# the old folder) takes its record with it. It still holds the lock the record is for, so the record at
# that name can only be its own. At the normal end the records are removed further down, under the lock.
at_exit { recorded.each { |h| File.unlink(h) rescue nil } }
write_record.call(holder)

# In 0.4.0 (#273; the release after 0.4.0 is to remove it) a run on the default lock also holds the old
# default lock, taken after the new one, so that a checkout with the old names, which knows only the old
# file, waits for this run and this run waits for it. The old file has a queue of its own, the older
# checkout's (#283), and this run takes a place in it like any run of that checkout: it passes none of
# them, and those that come later wait behind it. Its place dates from now, not from its arrival: runs
# of an older checkout that came in while it waited for the new lock go first.
# The place in the old queue is taken only once the new lock is held, never before (tl on #273). A run
# with a place in the old queue while it still waited for the new lock could stand there ahead of the
# run that holds the new lock: each would wait for the other for good, with every run on the host
# behind them. This way only one run of this version is ever in the old queue, and runs of an older
# checkout never wait for the new lock, so there is no cycle. Waiting here keeps the new lock: no other
# run of this version gets past it, and that includes a run stopped here (Ctrl-Z), which a waiter
# elsewhere in a queue would not hold up (docs/gate.md).
if legacy
  lock_dir!(File.dirname(legacy), true)
  lock_file!(legacy)
  # While this run waits for the old lock it holds the new one but has not started its command, and the
  # new record says so for the runs waiting for the new lock (holder_shown, #390). The record says it only
  # once the old lock is found busy, from wait_for: a run that takes a free old lock is never reported as
  # waiting for it, however long its checks of the old folder above take (tl on #441). Goes with the old
  # names after 0.4.0.
  mark_waiting = lambda do
    rec["waiting_for_old_lock"] = true
    write_record.call(holder)
  end
  if try
    # --try (#236) takes the old-name lock as it took the new one, now or not at all, and passes no run in
    # the old queue either. Busy: the new record goes while the new lock is still held, so it can only be
    # this run's, and then the new lock is let go. Nothing has run.
    legacy_f, got_old, queued = try_for(legacy, [legacy])
    unless got_old
      recorded.each { |h| File.unlink(h) rescue nil }
      recorded.clear
      f.close
      try_busy("the old-name lock", legacy, [legacy], nil, queued)
    end
  else
    legacy_f, legacy_waited, = wait_for(legacy, [legacy], started, true, nil, mark_waiting)
    waited ||= legacy_waited
  end
  # Both locks are held: the new record no longer says this run waits. It is rewritten before the old
  # record is written, so the two are not both on disk with the new one still saying it waits (a waiting
  # run that reads them in between can still pair them: holder_shown leaves that out).
  write_record.call(holder) if rec.delete("waiting_for_old_lock")
  write_record.call(legacy_holder)
end
say "got the lock after #{(Time.now - started).round}s" if waited
locked = f.stat

# The command runs in this run's process group, the caller's. Whoever stops work by process group (the
# stop gate's time limit sends TERM, then KILL, to the gate's group) then reaches the command and this
# run alike. In a group of its own, a KILL to the caller's group would end only this run: the lock would
# drop while the command ran on, beside the next run (tl on #240). It also stays in the terminal's
# foreground group, so a pager or a prompt works and Ctrl-C reaches it (qa on #240). A signal sent to this
# run alone is passed on to the command. One sent to the whole group therefore reaches the command twice:
# this run cannot tell the two apart. A command that cleans up on a signal must not let the second one
# cut its cleanup short (test/e2e.sh's on_exit ignores them).
env = { "FABRIKITO_RUN_EXCLUSIVE_HELD" => "#{mine}:#{me}" }
# The old variable too (#273), naming the old lock: a command that runs a checkout with the old names
# finds its parent through it.
env["FACTORY_RUN_EXCLUSIVE_HELD"] = "#{legacy || mine}:#{me}"
# A background job that touches the terminal gets TTIN or TTOU sent to its whole group, and this run
# stops with its command. It must: the shell would otherwise see a job still running, and fg would hand
# over the terminal without continuing the command. So it stays an ordinary stopped job, and from another
# shell it takes TERM and then CONT (docs/gate.md).
begin
  spawning = true
  pid = Process.spawn(env, [args[0], args[0]], *args[1..-1])
  child = pid
  spawning = false
  pass_on.call(pending) if pending
rescue SystemCallError => e
  [holder, legacy_holder].compact.each { |h| File.unlink(h) rescue nil }
  die("cannot run #{args[0]}: #{e.message}", 127)
end
status = nil
loop do
  begin
    _, status = Process.wait2(child)
    break
  rescue Errno::EINTR
    next
  end
end
# The name must also have lasted while this run held the lock: once it is gone, a run that starts makes
# a new file and does not wait for this one, and nothing can see that in time (a holder cannot give its
# open file the name back). So it is only reported, at the end, for whoever reads this run's output.
cur = (File.lstat(mine) rescue nil)
unless cur && cur.dev == locked.dev && cur.ino == locked.ino
  say "warning: #{mine} was removed or replaced while this run held the lock, so a run that started meanwhile may have overlapped it"
end
# Removed while the lock is still held, so it can only be this run's record.
recorded.each { |h| File.unlink(h) rescue nil }
recorded.clear
f.close
legacy_f.close if legacy_f
exit(status.exited? ? status.exitstatus : 128 + (status.termsig || 0))
