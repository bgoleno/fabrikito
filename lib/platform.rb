#!/usr/bin/env ruby
# frozen_string_literal: true

# The platform layer's Ruby half (#376, docs/design-linux.md section 2), beside lib/platform.sh. What
# differs between macOS and Linux for the Ruby code is a method here, and no other file tests the
# platform itself. The platform comes from Etc.uname, never RUBY_PLATFORM, so bash (uname -s) and Ruby
# read one source. There is no variable or key to force one.
#
# Required by the other Ruby files, and run as a command:
#   ruby lib/platform.rb os                         macos or linux
#   ruby lib/platform.rb mounted <path>             exit 0 when <path> is a mount point (volume_mounted)
#   ruby lib/platform.rb mount-points               this host's mount points, one a line
# and, for the e2e's unit cases only (the decisions above always read this host's own table and
# platform; these take a file or a platform so each platform's answer can be checked on either):
#   ruby lib/platform.rb parse-mountinfo <file>     the mount points of a mountinfo file, decoded
#   ruby lib/platform.rb lock-dir <home> [os]       Platform.lock_dir
#   ruby lib/platform.rb removable-root <path> [os] Platform.removable_root (exit 1 when there is none)
#   ruby lib/platform.rb fold <path>                Platform.fold
# Written for Ruby 2.6 (macOS's system Ruby), and runs under 3.2.

require 'etc'

module Platform
  UNAME = { 'Darwin' => :macos, 'Linux' => :linux }.freeze

  module_function

  # :macos or :linux. Any other platform stops here, with the message lib/platform.sh gives.
  def os
    @os ||= begin
      name = Etc.uname[:sysname].to_s
      UNAME.fetch(name) do
        warn "error: unsupported platform: #{name} (fabrikito runs on macOS and Linux)"
        exit 1
      end
    end
  end

  # The mount points of this host, as binary strings (a path's bytes, whatever its encoding).
  def mount_points
    if os == :macos
      # `mount` from PATH, as fabrikito finds it; /sbin/mount only when PATH has none. A command run with a
      # short PATH (/usr/bin:/bin, as an e2e case and some schedulers give) has no /sbin, and the folder
      # TEAM_STATE_DIR names is checked by every command, so a missing `mount` would read as an unmounted volume.
      table = begin
        IO.popen(['mount'], err: File::NULL, &:read)
      rescue Errno::ENOENT
        File.executable?('/sbin/mount') ? IO.popen(['/sbin/mount'], err: File::NULL, &:read) : ''
      end
      parse_mount(table.to_s)
    else
      parse_mountinfo(File.binread('/proc/self/mountinfo'))
    end
  rescue SystemCallError
    []
  end

  # `mount` on macOS: "<device> on <path> (<options>)". The options hold no parenthesis.
  def parse_mount(text)
    text.b.each_line.map { |l| l.chomp.match(/\A.*? on (.*) \([^()]*\)\z/n) }.compact.map { |m| m[1] }
  end

  # /proc/<pid>/mountinfo: the fifth field is the mount point, with a space, tab, newline and backslash
  # written as a backslash and three octal digits (\040, \011, \012, \134). Decoded to bytes, so a name
  # that is not valid UTF-8 comes back as it is on disk.
  def parse_mountinfo(text)
    text.b.each_line.map { |l| l.chomp.split(' ')[4] }.compact.map do |f|
      f.gsub(/\\([0-7]{3})/n) { [Regexp.last_match(1).to_i(8)].pack('C') }
    end
  end

  # Whether <path> is a mount point of this host. macOS: in the mount table as written, or a
  # /Volumes/<name> that links to the boot volume, which the table does not list (as team_config.rb has
  # done). That rule is for a link at /Volumes/<name> whose real path is / only (docs/design-linux.md
  # section 2): any other link (/tmp, a link to a home folder) is judged by the table.
  # Linux: in the table as written or as its real path.
  def mounted?(path)
    p = path.to_s.b
    points = mount_points
    if os == :macos
      return true if p.match?(%r{\A/Volumes/[^/]+\z}n) && File.symlink?(path) && File.realpath(path) == '/'

      points.include?(p)
    else
      points.include?(p) || points.include?(File.realpath(path).b)
    end
  rescue SystemCallError
    false
  end

  # The removable-volume folder <path> is on, or nil: where a drive that may be missing is mounted, so
  # that a path under it must not be made while it is not. macOS: /Volumes/<name>. Linux: udisks'
  # /media/<user>/<name> and /run/media/<user>/<name>, and /mnt/<name>.
  def removable_root(path, on = os)
    pats = if on == :macos
             [%r{\A/Volumes/[^/]+}]
           else
             [%r{\A/media/[^/]+/[^/]+}, %r{\A/run/media/[^/]+/[^/]+}, %r{\A/mnt/[^/]+}]
           end
    # Matched as bytes, so a path that is not valid UTF-8 is answered too, in the encoding it came in.
    pats.each { |re| (m = path.b.match(re)) && (return m[0].force_encoding(path.encoding)) }
    nil
  end

  # A path as the overlap checks compare it: NFC, lower case, on both platforms. A case-insensitive
  # drive (APFS by default, and exFAT or vfat on Linux) would let two spellings of one folder pass as
  # different; folding errs toward refusing two folders whose names differ only in case.
  # The path is read as UTF-8 whatever it is tagged (#378): with LANG unset, as on a minimal Linux host, an
  # argument comes in US-ASCII or binary, and unicode_normalize raises on both or leaves the first as it
  # is. A path that is not valid UTF-8 (a name a Linux disk holds) is folded around its invalid bytes,
  # which stay as they are: unicode_normalize and downcase raise on such a string as a whole.
  def fold(path)
    s = path.to_s.dup.force_encoding(Encoding::UTF_8)
    return s.unicode_normalize(:nfc).downcase if s.valid_encoding?

    s.chars.chunk(&:valid_encoding?).map { |ok, cs| ok ? cs.join.unicode_normalize(:nfc).downcase : cs.join }.join
  end

  # An example of a storage volume on this platform, for messages: a removable drive's mount point.
  def volume_example(on = os)
    on == :macos ? '/Volumes/MyDrive' : '/mnt/data'
  end

  # The folder of the host's run lock (lib/run_exclusive.rb) under a home folder.
  def lock_dir(home, on = os)
    if on == :macos
      File.join(home, 'Library', 'Application Support', 'fabrikito')
    else
      File.join(home, '.local', 'state', 'fabrikito')
    end
  end

  # The run lock's folder before the rename (#273), which lib/run_exclusive.rb also holds for one release,
  # or nil: macOS only, since no Linux host ever had a lock there (#378).
  def legacy_lock_dir(home, on = os)
    on == :macos ? File.join(home, 'Library', 'Application Support', 'software-factory') : nil
  end
end

if $PROGRAM_NAME == __FILE__
  usage = lambda do
    warn 'usage: ruby lib/platform.rb os | mounted <path> | mount-points | parse-mountinfo <file> | ' \
         'lock-dir <home> [os] | removable-root <path> [os] | fold <path>'
    exit 64
  end
  on = lambda do |name|
    next Platform.os if name.nil?

    Platform::UNAME.value?(name.to_sym) ? name.to_sym : usage.call
  end
  $stdout.binmode
  cmd, a, b = ARGV
  case cmd
  when 'os' then puts Platform.os
  when 'mounted' then exit(a && Platform.mounted?(a) ? 0 : 1)
  when 'mount-points' then Platform.mount_points.each { |p| $stdout.write(p, "\n") }
  when 'parse-mountinfo'
    usage.call unless a
    Platform.parse_mountinfo(File.binread(a)).each { |p| $stdout.write(p, "\n") }
  when 'lock-dir' then a ? puts(Platform.lock_dir(a, on.call(b))) : usage.call
  when 'removable-root'
    usage.call unless a
    r = Platform.removable_root(a, on.call(b))
    r ? puts(r) : exit(1)
  # An argument comes in the locale's encoding, which is ASCII where LANG is unset (CI): a path is UTF-8.
  when 'fold' then a ? puts(Platform.fold(a.dup.force_encoding(Encoding::UTF_8))) : usage.call
  else usage.call
  end
end
