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
#   ruby lib/platform.rb mount-entry <path>         "<type> <option,...>" of the mount point <path> (exit 1: none)
#   ruby lib/platform.rb ram                        "<bytes> <source>" of this host's RAM (exit 1: cannot be read)
# and, for the e2e's unit cases only (the decisions above always read this host's own table and
# platform; these take a file or a platform so each platform's answer can be checked on either):
#   ruby lib/platform.rb parse-mountinfo <file>     the mount points of a mountinfo file, decoded
#   ruby lib/platform.rb parse-mount-entry <file> <path> [os]  mount-entry, from a mountinfo (linux) or mount (macos) file
#   ruby lib/platform.rb lock-dir <home> [os]       Platform.lock_dir
#   ruby lib/platform.rb removable-root <path> [os] Platform.removable_root (exit 1 when there is none)
#   ruby lib/platform.rb fold <path>                Platform.fold
#   ruby lib/platform.rb parse-meminfo <file>       MemTotal of a /proc/meminfo file, in bytes (exit 1: none)
#   ruby lib/platform.rb parse-acl <file> <os> <owner>[,<user>...] [folder|parent|file]
#                                                   Platform.parse_acl of an ACL's text, one entry a line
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

  # The file-system type and the mount options of the mount point <path> (as written, or on Linux as its
  # real path), as [type, [option, ...]], or nil when it is not a mount point. For `check` (#379): the
  # warnings a volume's type and options call for. Where one folder is mounted more than once, the last
  # entry is the mount on top, the one a path there reaches.
  # Linux: /proc/self/mountinfo, its own per-mount options (field 6, where noexec is) and the type after
  # the " - " separator. macOS: `mount`, whose parenthesis starts with the type ("(apfs, local, ...)").
  def mount_entry(path, text = nil, on = os)
    p = path.to_s.b
    want = [p]
    want << File.realpath(path).b if on == :linux && text.nil? && File.exist?(path)
    entries = if on == :macos
                text ||= IO.popen(['mount'], err: File::NULL, &:read).to_s
                parse_mount_entries(text)
              else
                parse_mountinfo_entries(text || File.binread('/proc/self/mountinfo'))
              end
    entries.reverse_each { |m, type, opts| return [type, opts] if want.include?(m) }
    nil
  rescue SystemCallError
    nil
  end

  # [mount point, type, options] for each line of `mount` on macOS.
  def parse_mount_entries(text)
    text.b.each_line.map { |l| l.chomp.match(/\A.*? on (.*) \(([^()]*)\)\z/n) }.compact.map do |m|
      type, *opts = m[2].split(', ')
      [m[1], type.to_s, opts]
    end
  end

  # [mount point, type, options] for each line of a mountinfo file: the mount point decoded as
  # parse_mountinfo does, the per-mount options of field 6, and the type, the first field after " - ".
  def parse_mountinfo_entries(text)
    text.b.each_line.map do |l|
      f = l.chomp.split(' ')
      sep = f.index('-')
      next if f.length < 6 || sep.nil? || sep < 6 || f[sep + 1].nil?

      m = f[4].gsub(/\\([0-7]{3})/n) { [Regexp.last_match(1).to_i(8)].pack('C') }
      [m, f[sep + 1], f[5].split(',')]
    end.compact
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

  # ACLs (#405). What lets a user other than the folder's owner change its entries: for the lock's own
  # folder (:folder), add, remove or rename any entry in it; for the folder it is in (:parent), add or remove
  # a folder there, which is enough to move the lock folder aside or put another in its place. On both,
  # changing the ACL itself or the owner counts, since that grants the rest. macOS names the rights; Linux
  # has only w, and a named entry's w counts only where the mask has w too. For the lock file (:file),
  # removing it, which macOS's delete right on a file allows with no write on its folder, or changing
  # its ACL or owner. On Linux only the folder's w lets a user remove a file, so a file's ACL counts for
  # nothing there.
  MAC_ACL_OPENS = {
    folder: %w[add_file add_subdirectory delete_child delete writesecurity chown write append],
    parent: %w[add_subdirectory delete_child writesecurity chown],
    file: %w[delete writesecurity chown]
  }.freeze

  # The ACL of <path> as its tool prints it, as bytes: [text, nil], or [nil, why it was not read]. macOS:
  # ls -lde (its first line is the folder's own; each entry is a line of its own). Linux: getfacl, which a
  # minimal host may not have (the acl package). LC_ALL=C, so neither tool translates or re-encodes a name,
  # and the path is an argument, never a shell word: a name that is not UTF-8 (#404) reaches it whole.
  def acl_text(path, on = os)
    cmd = on == :macos ? ['/bin/ls', '-lde', '--', path] : ['getfacl', '--omit-header', '--absolute-names', '--', path]
    text = IO.popen({ 'LC_ALL' => 'C' }, cmd, err: File::NULL) { |io| io.binmode.read }
    $?.success? ? [text, nil] : [nil, "#{cmd[0]} failed"]
  rescue SystemCallError
    [nil, "#{File.basename(cmd[0])} was not found"]
  end

  # The entries of an ACL's text (as acl_text gives it) that open the folder to users other than <owners>
  # (user names: the owner, and the user who runs the lock, who is no threat to it), as the tool writes
  # them, bytes: allow entries only, since a deny entry takes rights away.
  # An entry that only a folder made later inherits (only_inherit) counts too: the lock file is made later.
  # macOS prints an inherited entry as "<name> inherited allow ...": the owner's own is still the owner's.
  def parse_acl(text, on, owners, kind = :folder)
    text = text.to_s.b
    own = Array(owners).map { |o| "user:#{o}".b }
    if on == :macos
      opens = MAC_ACL_OPENS.fetch(kind)
      text.each_line.map { |l| l.chomp.match(/\A *\d+: (.+) (allow|deny) ([a-z_,]+)\z/n) }.compact.select do |m|
        m[2] == 'allow' && !own.include?(m[1].sub(/ inherited\z/n, '')) && !(m[3].split(',') & opens).empty?
      end.map { |m| "#{m[1]} #{m[2]} #{m[3]}".b }
    elsif kind == :file
      []
    else
      # One entry a line, type:qualifier:rwx, then a #effective: comment when the mask takes rights away
      # (worked out here from the mask, not read from the comment). default: entries are for what is made
      # in the folder later, not the folder. user:: and other:: are the mode's own bits, read by the caller.
      ents = text.each_line.map { |l| l.sub(/#.*/n, '').strip }.reject { |l| l.empty? || l.start_with?('default:') }
      mask = ents.map { |e| e.match(/\Amask::([r-][w-][x-])\z/n) }.compact.first
      return [] unless mask
      mask_w = mask[1][1] == 'w'
      ents.select do |e|
        m = e.match(/\A(user|group):([^:]*):([r-][w-][x-])\z/n)
        # The owners, as user:: or by name, are not someone else; group:: (the folder's group) is.
        m && !(m[1] == 'user' && (m[2].empty? || own.include?("user:#{m[2]}".b))) && m[3][1] == 'w' && mask_w
      end
    end
  end

  # The entries of <path>'s ACL that open it to others: [entries, nil], or [nil, why the ACL was not read].
  # A file's ACL is not read on Linux, where it counts for nothing (see MAC_ACL_OPENS).
  def acl_opening(path, owners, kind = :folder, on = os)
    return [[], nil] if kind == :file && on != :macos
    text, why = acl_text(path, on)
    text ? [parse_acl(text, on, owners, kind), nil] : [nil, why]
  end

  # Where ram reads the host's memory, for a message (#422).
  def ram_source(on = os)
    on == :macos ? 'sysctl hw.memsize' : 'MemTotal in /proc/meminfo'
  end

  # The host's physical memory in bytes, and where it was read (#422); nil when it cannot be read.
  # macOS: sysctl hw.memsize. Linux: MemTotal in /proc/meminfo, which is the whole host's memory even in
  # a container with a cgroup limit (memory C may read that limit; B only adds up the teams' limits).
  def ram(on = os)
    if on == :macos
      out = begin
        IO.popen(['/usr/sbin/sysctl', '-n', 'hw.memsize'], err: File::NULL, &:read)
      rescue SystemCallError
        nil
      end
      n = out.to_s.strip
      n =~ /\A[1-9][0-9]*\z/ ? [n.to_i, ram_source(on)] : nil
    else
      text = begin
        File.read('/proc/meminfo')
      rescue SystemCallError
        nil
      end
      (b = parse_meminfo(text.to_s)) ? [b, ram_source(on)] : nil
    end
  end

  # MemTotal of a /proc/meminfo text, in bytes (the file gives kB, meaning KiB); nil when it has none.
  def parse_meminfo(text)
    m = text.to_s.match(/^MemTotal:\s+([1-9][0-9]*) kB$/)
    m && m[1].to_i * 1024
  end

  # The command that removes a folder's whole ACL, for a message. On macOS it clears the files in it too,
  # the lock file's included, since a file's own ACL can let others remove it.
  def acl_clear(on = os)
    on == :macos ? 'chmod -R -N' : 'setfacl -b'
  end
end

if $PROGRAM_NAME == __FILE__
  usage = lambda do
    warn 'usage: ruby lib/platform.rb os | mounted <path> | mount-points | mount-entry <path> | ram | parse-mountinfo <file> | parse-meminfo <file> | ' \
         'parse-mount-entry <file> <path> [os] | lock-dir <home> [os] | removable-root <path> [os] | fold <path> | ' \
         'parse-acl <file> <os> <owner>[,<user>...] [folder|parent|file]'
    exit 64
  end
  on = lambda do |name|
    next Platform.os if name.nil?

    Platform::UNAME.value?(name.to_sym) ? name.to_sym : usage.call
  end
  $stdout.binmode
  cmd, a, b, c, d = ARGV
  case cmd
  when 'os' then puts Platform.os
  when 'mounted' then exit(a && Platform.mounted?(a) ? 0 : 1)
  when 'mount-points' then Platform.mount_points.each { |p| $stdout.write(p, "\n") }
  when 'parse-mountinfo'
    usage.call unless a
    Platform.parse_mountinfo(File.binread(a)).each { |p| $stdout.write(p, "\n") }
  when 'mount-entry', 'parse-mount-entry'
    # mount-entry <path>: this host's table. parse-mount-entry <file> <path> [os]: a table from a file.
    usage.call unless a
    e = if cmd == 'mount-entry' then Platform.mount_entry(a)
        else
          usage.call unless b
          Platform.mount_entry(b, File.binread(a), on.call(ARGV[3]))
        end
    exit 1 unless e
    $stdout.write(e[0], ' ', e[1].join(','), "\n")
  when 'ram'
    r = Platform.ram
    r ? puts("#{r[0]} #{r[1]}") : exit(1)
  when 'parse-meminfo'
    usage.call unless a
    (b = Platform.parse_meminfo(File.read(a))) ? puts(b) : exit(1)
  when 'lock-dir' then a ? puts(Platform.lock_dir(a, on.call(b))) : usage.call
  when 'removable-root'
    usage.call unless a
    r = Platform.removable_root(a, on.call(b))
    r ? puts(r) : exit(1)
  # An argument comes in the locale's encoding, which is ASCII where LANG is unset (CI): a path is UTF-8.
  when 'fold' then a ? puts(Platform.fold(a.dup.force_encoding(Encoding::UTF_8))) : usage.call
  when 'parse-acl'
    usage.call unless a && b && c && %w[folder parent file].include?(d || 'folder')
    Platform.parse_acl(File.binread(a), on.call(b), c.split(','), (d || 'folder').to_sym).each { |e| $stdout.write(e, "\n") }
  else usage.call
  end
end
