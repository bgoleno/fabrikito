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
#   ruby lib/platform.rb name-twin <name> [<prefix>]  the first name on stdin that is a twin of <name>
#                                                   (Platform.name_twin; exit 3: <name> is not valid UTF-8)
# and, for the e2e's unit cases only (the decisions above always read this host's own table and
# platform; these take a file or a platform so each platform's answer can be checked on either):
#   ruby lib/platform.rb parse-mountinfo <file>     the mount points of a mountinfo file, decoded
#   ruby lib/platform.rb parse-mount-entry <file> <path> [os]  mount-entry, from a mountinfo (linux) or mount (macos) file
#   ruby lib/platform.rb lock-dir <home> [os]       Platform.lock_dir
#   ruby lib/platform.rb iterm-profiles-dir <home> [os]  Platform.iterm_profiles_dir (exit 1 when there is none)
#   ruby lib/platform.rb iterm-prefs <home> [os]    Platform.iterm_prefs (exit 1 when there is none)
#   ruby lib/platform.rb iterm-default-unlimited <file>  Platform.iterm_default_unlimited of a preferences file:
#                                                   true or false (exit 1: it cannot be told)
#   ruby lib/platform.rb removable-root <path> [os] Platform.removable_root (exit 1 when there is none)
#   ruby lib/platform.rb fold <path>                Platform.fold
#   ruby lib/platform.rb parse-meminfo <file>       MemTotal of a /proc/meminfo file, in bytes (exit 1: none)
#   ruby lib/platform.rb parse-acl <file> <os> <owner>[,<user>...] [folder|parent|file]
#                                                   Platform.parse_acl of an ACL's text, one entry a line
#                                                   (exit 2: a line of no known form, so not read)
#   ruby lib/platform.rb acl-group <file> <os>      Platform.acl_group of an ACL's text (exit 1: none)
# Written for Ruby 2.6 (macOS's system Ruby), and runs under 3.2.

require 'etc'
require 'digest'

module Platform
  UNAME = { 'Darwin' => :macos, 'Linux' => :linux }.freeze
  # The memory watcher's sampler cannot run on this ruby (libproc_fn).
  class SamplerUnavailable < StandardError; end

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

  # The code points HFS+ leaves out of a name when it compares names: the ones git's next_hfs_char (utf8.c) skips,
  # which spelled's comment in lib/team_config.rb lists too. Two names that differ only by these are one file on
  # HFS+ (#823). APFS keeps them (checked on #820).
  HFS_IGNORED = /[\u200c-\u200f\u202a-\u202e\u206a-\u206f\ufeff]/.freeze

  # A git ref name as a case-insensitive volume may compare it (#793, #823): canonical decomposition, the code points
  # HFS+ ignores left out, upper case, Unicode case folding (downcase(:fold), which folds letters outside ASCII and
  # takes a few to ASCII ones), then decomposition again, since folding can give a character that decomposes. The
  # upper-case step is for a volume that compares through an up-case table: it takes dotless i (U+0131) to I, so to
  # i, where folding alone keeps it apart (in Ruby 2.6's tables U+0131 is the one code point whose fold differs from
  # its upper case's fold). A volume folds by letter case (APFS, exFAT, HFS+) or by normalization (APFS) or both, so
  # this errs toward taking two names as one. No locale is read, unlike awk's tolower, which folds no letter outside
  # ASCII under LC_ALL=C and normalizes in no locale. nil for a name that is not valid UTF-8, which has no such form.
  # fold above stays as it is: the overlap checks compare paths with it.
  def name_fold(name)
    s = name.to_s.dup.force_encoding(Encoding::UTF_8)
    return nil unless s.valid_encoding?

    s.unicode_normalize(:nfd).gsub(HFS_IGNORED, '').upcase.downcase(:fold).unicode_normalize(:nfd)
  end

  # The first of <names> that is not <name> byte for byte and has its name_fold, or nil. A name of <names> that is
  # not valid UTF-8 is compared byte for byte, so it is never a twin. ArgumentError when <name> is not valid UTF-8:
  # what it may be a twin of cannot be told, so the caller refuses it.
  def name_twin(name, names)
    f = name_fold(name) or raise ArgumentError, 'not valid UTF-8'
    b = name.b
    names.find { |n| n.b != b && name_fold(n) == f }
  end

  # An example of a storage volume on this platform, for messages: a removable drive's mount point.
  def volume_example(on = os)
    on == :macos ? '/Volumes/MyDrive' : '/mnt/data'
  end

  # The folder of Claude Code's file-based managed settings: managed-settings.json and the managed-settings.d
  # folder beside it (https://code.claude.com/docs/en/managed-settings, "Where each mechanism stores the policy").
  # check reads crossSessionInbound there (#826).
  def managed_settings_dir(on = os)
    on == :macos ? '/Library/Application Support/ClaudeCode' : '/etc/claude-code'
  end

  # The folder of the host's run lock (lib/run_exclusive.rb) under a home folder.
  def lock_dir(home, on = os)
    if on == :macos
      File.join(home, 'Library', 'Application Support', 'fabrikito')
    else
      File.join(home, '.local', 'state', 'fabrikito')
    end
  end

  # iTerm2's folder of Dynamic Profiles under a home folder (#427): each file in it is one or more profiles,
  # which iTerm2 loads at its start and whenever the folder changes. nil on Linux: there is no iTerm2.
  def iterm_profiles_dir(home, on = os)
    on == :macos ? File.join(home, 'Library', 'Application Support', 'iTerm2', 'DynamicProfiles') : nil
  end

  # iTerm2's preferences file under a home folder (#427), or nil on Linux. Where the user keeps the
  # preferences in a folder of their own choosing, this file is not the one iTerm2 reads.
  def iterm_prefs(home, on = os)
    on == :macos ? File.join(home, 'Library', 'Preferences', 'com.googlecode.iterm2.plist') : nil
  end

  # One value of a property list, by plutil's key path, or nil when the file has none there or plutil cannot
  # be run. Read only: `-o -` writes the value to stdout and leaves the file as it is.
  def plist_value(file, key_path)
    out = IO.popen(['plutil', '-extract', key_path, 'raw', '-o', '-', file], err: File::NULL, &:read)
    $?.success? ? out.to_s.chomp : nil
  rescue SystemCallError
    nil
  end

  # Whether the default profile of the iTerm2 preferences file `prefs` keeps unlimited scrollback (#427): true,
  # false, or nil when that cannot be told (no file, no default profile in it, no such key, a plutil without
  # `raw`). It only reads the file. The profiles are the entries of `New Bookmarks`, the default one is the
  # entry whose Guid is `Default Bookmark Guid`.
  def iterm_default_unlimited(prefs)
    return nil unless prefs && File.file?(prefs)

    guid = plist_value(prefs, 'Default Bookmark Guid')
    count = plist_value(prefs, 'New Bookmarks')
    return nil unless guid && !guid.empty? && count =~ /\A[0-9]{1,4}\z/

    count.to_i.times do |i|
      next unless plist_value(prefs, "New Bookmarks.#{i}.Guid") == guid

      v = plist_value(prefs, "New Bookmarks.#{i}.Unlimited Scrollback")
      return { 'true' => true, 'false' => false }[v]
    end
    nil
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
  # minimal host may not have (the acl package), with --numeric: users and groups by number, so no name
  # (a directory service's may hold any character) reaches the parser, and owners are compared by uid
  # (#430). LC_ALL=C, so neither tool translates or re-encodes a name, and the path is an argument, never
  # a shell word: a name that is not UTF-8 (#404) reaches it whole.
  def acl_text(path, on = os)
    cmd = if on == :macos then ['/bin/ls', '-lde', '--', path]
          else ['getfacl', '--omit-header', '--absolute-names', '--numeric', '--', path]
          end
    text = IO.popen({ 'LC_ALL' => 'C' }, cmd, err: File::NULL) { |io| io.binmode.read }
    $?.success? ? [text, nil] : [nil, "#{cmd[0]} failed"]
  rescue SystemCallError
    [nil, "#{File.basename(cmd[0])} was not found"]
  end

  # The entries of an ACL's text (as acl_text gives it) that open the folder to users other than <owners>
  # (the owner, and the user who runs the lock, who is no threat to it: names on macOS, uids on Linux), as
  # the tool writes them, bytes: allow entries only, since a deny entry takes rights away. nil on Linux
  # when the ACL has a mask and a line of no known form: the ACL then counts as not read (#430).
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
      ents = linux_acl_entries(text)
      mask = ents.map { |e| e.match(/\Amask::([r-][w-][x-])\z/n) }.compact.first
      return [] unless mask
      return nil unless ents.all? { |e| e.match?(LINUX_ACL_ENTRY) }

      mask_w = mask[1][1] == 'w'
      ents.select do |e|
        m = e.match(/\A(user|group):([^:]*):([r-][w-][x-])\z/n)
        # The owners, as user:: or by uid (getfacl --numeric), are not someone else; group:: (the folder's
        # group) is.
        m && !(m[1] == 'user' && (m[2].empty? || own.include?("user:#{m[2]}".b))) && m[3][1] == 'w' && mask_w
      end
    end
  end

  # A Linux ACL entry, type:qualifier:rwx: a user or a group (by number, or the owner's with none), the mask
  # or others.
  LINUX_ACL_ENTRY = /\A(?:(?:user|group):[^:]*|mask:|other:):[r-][w-][x-]\z/n.freeze

  # The lines of a Linux ACL's text that are entries of the folder's own ACL: a comment taken off (getfacl's
  # #effective:, after whitespace, or a line that starts with #), and the default: entries left out, which
  # are for what is made in the folder later. Only a # at a line's start or after whitespace starts a
  # comment: a name may hold one, and getfacl escapes whitespace in names, not #.
  def linux_acl_entries(text)
    text.to_s.b.each_line.map { |l| l.sub(/(?:\A|[ \t])#.*/n, '').strip }
        .reject { |l| l.empty? || l.start_with?('default:') }
  end

  # The rights of a folder's own group under its ACL (#430), as the mask lets them through ('r-x'), or nil
  # when the mode's group bits are the group's own: on macOS, and on Linux where the ACL has no mask (no
  # entry beyond the mode's). On Linux a folder with an ACL shows the mask in its mode's group bits, so a
  # folder whose ACL gives write to its owner alone reads as group-writable there; its group:: entry,
  # limited by the mask, is what the group can do.
  def acl_group(text, on)
    return nil if on == :macos

    ents = linux_acl_entries(text)
    mask = ents.map { |e| e.match(/\Amask::([r-][w-][x-])\z/n) }.compact.first
    grp = ents.map { |e| e.match(/\Agroup::([r-][w-][x-])\z/n) }.compact.first
    return nil unless mask && grp && ents.all? { |e| e.match?(LINUX_ACL_ENTRY) }

    grp[1].chars.zip(mask[1].chars).map { |g, m| m == '-' ? '-' : g }.join
  end

  # The entries of <path>'s ACL that open it to users other than <owner uids>: [entries, nil, group], or
  # [nil, why the ACL was not read, nil]. group is acl_group's answer for the same text. The owners are
  # compared by name on macOS (ls -le prints names) and by uid on Linux (getfacl --numeric). A file's ACL
  # is not read on Linux, where it counts for nothing (see MAC_ACL_OPENS).
  def acl_opening(path, owner_uids, kind = :folder, on = os)
    return [[], nil, nil] if kind == :file && on != :macos
    text, why = acl_text(path, on)
    return [nil, why, nil] unless text

    owners = owner_uids.map { |u| on == :macos ? user_name(u) : u.to_s }
    ents = parse_acl(text, on, owners, kind)
    return [nil, 'getfacl printed a line of no known form', nil] unless ents

    [ents, nil, acl_group(text, on)]
  end

  # A uid's user name, or the uid itself where it has none.
  def user_name(uid)
    Etc.getpwuid(uid).name
  rescue StandardError
    uid.to_s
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

  # When this host last booted, in seconds since the epoch (#324); nil when it cannot be read.
  # macOS: sysctl kern.boottime ("{ sec = <n>, usec = <n> } ..."). Linux: btime in /proc/stat.
  def boot_time(on = os)
    if on == :macos
      out = begin
        IO.popen(['/usr/sbin/sysctl', '-n', 'kern.boottime'], err: File::NULL, &:read)
      rescue SystemCallError
        nil
      end
      m = out.to_s.match(/\bsec = ([1-9][0-9]*)/)
    else
      text = begin
        File.read('/proc/stat')
      rescue SystemCallError
        nil
      end
      m = text.to_s.match(/^btime ([1-9][0-9]*)$/)
    end
    m && m[1].to_i
  end

  # This host's id, written beside a pid in a record a team keeps (#704): a state folder can be carried to
  # another host, and a pid recorded there means nothing here. The machine's own id, stable across restarts
  # and changes of name or network: macOS's IOPlatformUUID, Linux's machine-id (systemd's, or D-Bus's where
  # there is none). Not the host name, which macOS changes with the network, nor the boot (a restart is the
  # same host). It is written as a digest, 16 hex digits of SHA-256 over a prefix of fabrikito's own and the
  # id, so no record holds the machine's id itself. nil when no id can be read: a record is then not told
  # from another host's (foreign_host?).
  def host_id(on = os)
    raw = if on == :macos
            out = begin
              IO.popen(['/usr/sbin/ioreg', '-rd1', '-c', 'IOPlatformExpertDevice'], err: File::NULL, &:read)
            rescue SystemCallError
              nil
            end
            m = out.to_s.match(/"IOPlatformUUID" = "([0-9A-Fa-f-]{36})"/)
            m && m[1].upcase
          else
            %w[/etc/machine-id /var/lib/dbus/machine-id].map do |f|
              begin
                File.read(f, 64).to_s.strip
              rescue SystemCallError
                ''
              end
            end.find { |v| v =~ /\A[0-9a-f]{32}\z/ }
          end
    raw && Digest::SHA256.hexdigest("fabrikito host id\0#{raw}")[0, 16]
  end

  # Whether a record's host: value names another host than this one: both known and different. A record
  # with none (written before #704) or a host whose id cannot be read counts as this host's, as before.
  def foreign_host?(recorded, here = host_id)
    v = recorded.to_s
    !v.empty? && !here.nil? && v != here
  end

  # A process's start time as ps prints it with lstart, in the C locale: an absolute time to the second,
  # the same on macOS and on Linux's procps ("Sat Dec 13 05:31:02 2026"), so a reused pid shows another one
  # (#324). nil when the process is not there or ps fails. In the caller's time zone, or in tz when given (a TZ
  # value, such as UTC0): ps prints the time in its TZ, so one pid gives another text under another (#648).
  def proc_start(pid, tz = nil)
    env = { 'LC_ALL' => 'C' }
    env['TZ'] = tz if tz
    out = begin
      IO.popen(env, ['ps', '-o', 'lstart=', '-p', pid.to_s], err: File::NULL, &:read)
    rescue SystemCallError
      nil
    end
    s = out.to_s.strip.squeeze(' ')
    s.empty? ? nil : s
  end

  # The memory watcher's reads of the host's processes (#423, docs/design-resources.md sections 4 and 8), with no
  # gem, no privilege and no ps: on macOS through libproc, which system Ruby 2.6 calls through Fiddle; on Linux
  # from /proc. A process this user may not read (another user's, or one that has exited) is left out, or its
  # value is nil, "not sampled": never 0.
  #
  # process_table: { pid => [ppid, pgid, uid, start] } of every process it can read. Not named processes: that is
  # the ps listing for the record of a server stop (#903, #325), which this replaces nowhere. start is the process's start
  # time as a string, compared only for equality: a reused pid has another one. macOS: proc_pidinfo's
  # PROC_PIDTBSDINFO (struct proc_bsdinfo: pid, ppid and uid among its first twelve 32-bit fields, pgid at byte
  # 100, the start time's seconds and microseconds at 120, 136 bytes in all). Linux: /proc/<pid>/stat (ppid,
  # pgrp and starttime, in clock ticks since boot, after the command's name, which is in parentheses and may hold
  # any character), and the owner of /proc/<pid>.
  def process_table(on = os)
    on == :macos ? mac_processes : linux_processes
  end

  # A process's physical footprint in bytes, or nil when it cannot be read. macOS: proc_pid_rusage's
  # ri_phys_footprint (RAM, compressed memory and swap the process uses, at byte 72 of rusage_info_v0), what
  # footprint(1) reports. Linux: Pss + SwapPss of /proc/<pid>/smaps_rollup (its share of RAM and of swap, so a
  # page shared by a seat's processes is counted once in all); nil when the file cannot be read or lacks either
  # field (tl on #423).
  # A process whose main thread has ended while another thread runs (sec on #885): its leader has no memory of its
  # own, so its smaps_rollup gives ESRCH while the other threads still hold the process's memory. The memory is
  # read then through another thread's task/<tid>/smaps_rollup: the threads share it, so the first that reads is
  # the process's.
  def footprint(pid, on = os)
    if on == :macos
      fn = libproc_fn(:rusage) # first: it loads Fiddle
      buf = libproc_buf(:rusage, 256)
      return nil unless fn.call(pid, 0, buf).zero?

      buf[72, 8].unpack1('Q')
    else
      pid = Integer(pid)
      size = smaps_rollup("/proc/#{pid}/smaps_rollup")
      return size if size

      linux_tids(pid).each do |t|
        next if t == pid

        size = smaps_rollup("/proc/#{pid}/task/#{t}/smaps_rollup")
        return size if size
      end
      nil
    end
  rescue SystemCallError, ArgumentError
    nil
  end

  # The bytes of Pss + SwapPss in a smaps_rollup file, or nil when it cannot be read or lacks either field.
  def smaps_rollup(path)
    text = File.read(path)
    pss = text[/^Pss:\s+(\d+) kB$/, 1]
    swap = text[/^SwapPss:\s+(\d+) kB$/, 1]
    pss && swap ? (pss.to_i + swap.to_i) * 1024 : nil
  rescue SystemCallError
    nil
  end

  # The thread ids of a Linux process (/proc/<pid>/task), or none when they cannot be read.
  def linux_tids(pid)
    Dir.children("/proc/#{Integer(pid)}/task").map { |t| Integer(t, 10) rescue nil }.compact
  rescue SystemCallError
    []
  end

  # Whether a process is ending or has ended but not been reaped yet (a zombie). Linux: every thread of it (its
  # task/<tid>/stat) has state Z or X, or flags (the 9th field) holding PF_EXITING (0x4). Either way it has no memory
  # left, so its smaps_rollup cannot be read (ESRCH) while kill -0 still finds it. The ending case lasts while the
  # kernel unmaps the process's memory, before it is a zombie: for a process with a large heap that is long enough
  # for a sample to fall in (CI's Linux gate, #885). PF_EXITING is set before the memory is dropped, so a read of
  # the stat after a failed read of smaps_rollup sees it.
  # Every thread, not the leader only: a leader whose main thread has ended reads as Z, with PF_EXITING, while its
  # other threads run and hold its memory (sec on #885). footprint, read first, tries each thread; a thread it could
  # not read has dropped the memory, so its flag is set, or it is gone, by the time this reads it. A process, or a
  # thread, with no /proc entry left (ENOENT, or ESRCH while it is removed) was reaped after kill -0 found it, and is
  # gone (tl on #885).
  # macOS: false, since proc_pidinfo fails for a zombie, so process_table never lists one, and proc_pid_rusage
  # reads it as 0.
  PF_EXITING = 0x4
  def exiting?(pid, on = os)
    return false if on == :macos

    pid = Integer(pid)
    Dir.children("/proc/#{pid}/task").all? { |t| task_exiting?(pid, t) }
  rescue Errno::ENOENT, Errno::ESRCH
    true
  rescue SystemCallError, ArgumentError, TypeError
    false
  end

  # Whether one thread of a process is ending or gone (exiting?).
  def task_exiting?(pid, tid)
    stat_exiting?(File.binread("/proc/#{pid}/task/#{tid}/stat"))
  rescue Errno::ENOENT, Errno::ESRCH
    true
  end

  # The reading of exiting? for the text of a /proc/<pid>/stat: the name, in parentheses, may hold ')' and spaces,
  # so the fields are those after its last ')'.
  def stat_exiting?(stat)
    f = stat[(stat.rindex(')') + 2)..-1].split(' ')
    %w[Z X].include?(f[0]) || (Integer(f[6], 10) & PF_EXITING) != 0
  rescue ArgumentError, TypeError, NoMethodError # NoMethodError: a stat with no ')' (tl on #885)
    false
  end

  # A process's executable name as bytes (binary), or nil: macOS proc_name (the program file's name, up to 32
  # bytes), Linux /proc/<pid>/comm (up to 15). It may hold any byte, a newline included: a caller escapes it.
  def exe_name(pid, on = os)
    if on == :macos
      fn = libproc_fn(:name)
      buf = libproc_buf(:name, 256)
      n = fn.call(pid, buf, 256)
      n.positive? ? buf[0, n].b : nil
    else
      s = File.binread("/proc/#{Integer(pid)}/comm")
      s.end_with?("\n") ? s[0..-2] : s
    end
  rescue SystemCallError, ArgumentError
    nil
  end

  # A process's executable path as bytes (binary), or nil: macOS proc_pidpath, Linux /proc/<pid>/exe.
  def exe_path(pid, on = os)
    if on == :macos
      fn = libproc_fn(:path)
      buf = libproc_buf(:path, 4096)
      n = fn.call(pid, buf, 4096)
      n.positive? ? buf[0, n].b : nil
    else
      File.readlink("/proc/#{Integer(pid)}/exe").b
    end
  rescue SystemCallError, ArgumentError
    nil
  end

  ENV_NAME = /\A[A-Za-z_][A-Za-z0-9_]*\z/.freeze

  # One variable of another process's environment, as bytes (binary, whatever they are), or nil: the process lacks
  # it, is gone, or is another user's, or its environment cannot be read (#423, part 5: the memory watcher reads a
  # process's FABRIKITO_SEAT, and nothing else, and sec reviews this read). The rest of the environment is looked
  # at only to find the name, never returned or logged, and not kept by the watcher beyond the call: the macOS
  # read's buffer, which lives as long as the watcher, is zeroed after it is copied (tl on #971). Ruby's own copies
  # stay until they are collected, and Ruby cannot wipe them reliably. A name that is not a variable's gives nil.
  # macOS: sysctl's KERN_PROCARGS2, the arguments and environment the process was started with, which macOS gives
  # the same user except for Apple's platform binaries (it leaves their environment out). Its layout: argc as a
  # 32-bit int, the executable's path, NULs to align, argc strings, then the environment's strings up to an empty
  # one. Linux: /proc/<pid>/environ, NUL-separated, readable by the same user. On both, a process that rewrote its
  # arguments in place to change its title can leave this read wrong or empty (docs/design-resources.md section 4
  # lists it among what the watcher cannot see).
  def env_var(pid, name, on = os)
    pid = Integer(pid)
    return nil unless pid.positive? && name.is_a?(String) && name =~ ENV_NAME

    key = "#{name}=".b
    words = on == :macos ? mac_env_words(pid) : File.binread("/proc/#{pid}/environ").split("\0")
    w = words&.find { |s| s.start_with?(key) }
    w && w[key.size..-1]
  rescue SystemCallError, ArgumentError, TypeError
    nil
  end

  # The environment's strings of a macOS process, from KERN_PROCARGS2 (env_var's comment has its layout), or nil.
  def mac_env_words(pid)
    fn = libproc_fn(:sysctl) # first: it loads Fiddle
    len = libproc_buf(:sysctl_len, 8) # sysctl writes the length it gave back here, a size_t
    # KERN_ARGMAX is read once, and kept only when the read gave a size: a failed read kept as 0 would leave every
    # later read nil for the watcher's life (tl on #971).
    max = @argmax || begin
      out = libproc_buf(:argmax, 8)
      len[0, 8] = [4].pack('Q')
      fn.call([1, 8].pack('l2'), 2, out, len, nil, 0).zero? ? out[0, 4].unpack1('l') : 0 # CTL_KERN, KERN_ARGMAX
    end
    return nil unless max.positive?

    @argmax = max
    buf = libproc_buf(:procargs, max)
    len[0, 8] = [max].pack('Q')
    return nil unless fn.call([1, 49, pid].pack('l3'), 3, buf, len, nil, 0).zero? # CTL_KERN, KERN_PROCARGS2

    n = [len[0, 8].unpack1('Q'), max].min
    return nil if n < 4

    s = buf[0, n]
    buf[0, n] = "\0".b * n # see env_var's comment: the buffer keeps no process's arguments or environment
    argc = s[0, 4].unpack1('l')
    i = s.index("\0", 4) or return nil
    # The NULs that align. An empty argv[0] is one NUL here too, skipped with them, so the first environment string
    # is then taken for an argument, and a variable that is first gives nil: that fails safe (sec and tl on #971).
    i += 1 while i < n && s.getbyte(i).zero?
    argc.times do
      j = s.index("\0", i) or return nil
      i = j + 1
    end
    words = []
    while i < n
      j = s.index("\0", i) || n
      break if j == i

      words << s[i...j]
      i = j + 1
    end
    words
  end

  # Whether a process with this parent has been taken by the system's first process: macOS launchd (pid 1); Linux
  # init (pid 1) or a user's systemd manager, which takes the orphans of that user's session as a subreaper. A
  # process whose parent ended is re-parented to one of them (section 4, rule 3; section 9, the kill guard).
  def first_process?(ppid, on = os)
    return true if ppid == 1
    return false if on == :macos

    File.basename(exe_path(ppid, on).to_s) == 'systemd'
  end

  # One process's row of process_table, [ppid, pgid, uid, start], read now; nil when it is not there or cannot be
  # read. The memory watcher's signalling function reads a pid's start time again with it just before each signal
  # (#423): a pid that exited or was reused since the sample has another start, or none.
  def process_info(pid, on = os)
    pid = Integer(pid)
    return nil unless pid.positive?

    on == :macos ? mac_info(pid) : linux_info(pid)
  rescue ArgumentError, TypeError
    nil
  end

  def mac_info(pid)
    fn = libproc_fn(:pidinfo) # first: it loads Fiddle
    info = libproc_buf(:pidinfo, 136)
    return nil unless fn.call(pid, 3, 0, info, 136) == 136

    s = info[0, 136]
    w = s.unpack('L12')
    return nil unless w[3] == pid

    sec, usec = s[120, 16].unpack('Q2')
    [w[4], s[100, 4].unpack1('L'), w[5], "#{sec}.#{format('%06d', usec)}"]
  end

  def linux_info(pid)
    stat = File.binread("/proc/#{pid}/stat")
    f = stat[(stat.rindex(')') + 2)..-1].split(' ')
    [f[1].to_i, f[2].to_i, File.stat("/proc/#{pid}").uid, f[19]]
  rescue SystemCallError, NoMethodError, TypeError
    nil
  end

  def mac_processes
    fn = libproc_fn(:listall)
    n = fn.call(nil, 0)
    return {} unless n.positive?

    size = (n + 256) * 4
    buf = libproc_buf(:listall, size)
    got = fn.call(buf, size)
    buf[0, [got, 0].max * 4].unpack('l*').each_with_object({}) do |pid, h|
      next unless pid.positive?

      row = mac_info(pid)
      h[pid] = row if row
    end
  end

  def linux_processes
    Dir.children('/proc').each_with_object({}) do |d, h|
      next unless d =~ /\A[1-9][0-9]*\z/

      row = linux_info(d.to_i)
      h[d.to_i] = row if row
    end
  rescue SystemCallError
    {}
  end

  # libproc's functions, made once (macOS only). A ruby that cannot load Fiddle raises SamplerUnavailable, a
  # StandardError, so the watcher logs it and stays up as for any failed setup (lib/resources.rb, watch): the
  # LoadError itself is a ScriptError, which its rescue does not catch, and the watcher ended with no line in its
  # log, to be started again by each up and end again (tl on #885). The watcher runs with --disable-gems, and a
  # ruby whose Fiddle is a gem (Homebrew's ruby 4.0) cannot load it then; macOS's own ruby can.
  def libproc_fn(which)
    @libproc ||= begin
      begin
        require 'fiddle'
      rescue LoadError => e
        require 'rbconfig' # not loaded with RubyGems off
        raise SamplerUnavailable, "Fiddle, which the sampler reads macOS's processes through, could not be loaded by #{RbConfig.ruby} " \
                                  "#{RUBY_VERSION} with RubyGems off (#{e.message}); macOS's own ruby, /usr/bin/ruby, loads it"
      end
      lib = Fiddle.dlopen('/usr/lib/libproc.dylib')
      i = Fiddle::TYPE_INT
      p = Fiddle::TYPE_VOIDP
      { listall: Fiddle::Function.new(lib['proc_listallpids'], [p, i], i),
        pidinfo: Fiddle::Function.new(lib['proc_pidinfo'], [i, i, Fiddle::TYPE_LONG_LONG, p, i], i),
        rusage: Fiddle::Function.new(lib['proc_pid_rusage'], [i, i, p], i),
        name: Fiddle::Function.new(lib['proc_name'], [i, p, i], i),
        path: Fiddle::Function.new(lib['proc_pidpath'], [i, p, i], i),
        # libc's sysctl, for env_var (sysctl(name, namelen, oldp, oldlenp, newp, newlen)).
        sysctl: Fiddle::Function.new(Fiddle.dlopen(nil)['sysctl'], [p, i, p, p, p, Fiddle::TYPE_SIZE_T], i) }
    end
    @libproc.fetch(which)
  end

  # A buffer of at least size bytes for one libproc function to write into, made once and reused (macOS only,
  # after libproc_fn has loaded Fiddle). Fiddle never frees what Fiddle::Pointer.malloc makes without a free
  # function, and one made per call grew the watcher by its size at each call, about 1 MB a sample for a team of
  # 12 seats (tl on #885); with Fiddle::RUBY_FREE it is freed only when the GC runs. The watcher has one thread,
  # so no buffer is in use twice at once, and each caller reads only what the call wrote. When a larger one is
  # needed (the pid list, as processes are started), the old one is freed and one of twice its size or more made.
  def libproc_buf(which, size)
    @libproc_bufs ||= {}
    b = @libproc_bufs[which]
    return b if b && b.size >= size

    Fiddle.free(b.to_i) if b
    @libproc_bufs[which] = Fiddle::Pointer.malloc(b ? [size, b.size * 2].max : size)
  end

  # A command's output, read for at most secs seconds and max bytes: nil when it could not start (or, with
  # check, ended with a status other than 0), :timeout when it had not ended by then. The command runs in a
  # process group of its own, and a KILL to that group stops it and whatever it started, so a listing that hangs
  # outlives no caller (#325). Its standard error is dropped.
  # Nothing here waits for the command after the deadline: Process.detach reaps it in a thread whenever it ends.
  # A process in uninterruptible sleep (a ps reading /proc of a process stuck on a dead mount) does not die on
  # the KILL until its kernel call returns, and closing a popen IO would wait for it with no limit (the pitfall
  # lib/log_message.sh's run_until notes; tl on #903). A detach thread does not hold the caller at its exit.
  def run_limited(env, argv, secs, max = 4 << 20, check: false)
    r, w = IO.pipe
    pid = Process.spawn(env, *argv, in: File::NULL, out: w, err: File::NULL, pgroup: true)
    w.close
    waiter = Process.detach(pid)
    out = String.new # binary, as read_nonblock gives each piece
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + secs
    stop = lambda do
      begin
        Process.kill('KILL', -pid)
      rescue SystemCallError
        nil
      end
      :timeout
    end
    loop do
      left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return stop.call if left <= 0 || !IO.select([r], nil, nil, left)

      c = r.read_nonblock(65_536, exception: false)
      break if c.nil?
      next if c == :wait_readable

      out << c
      out = out.byteslice(0, max) if out.bytesize > max
    end
    # The output has ended; the status comes within what is left of the limit, or the command is given up.
    left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return stop.call unless left.positive? && waiter.join(left)
    return nil if check && !waiter.value.success?

    out
  rescue SystemCallError, IOError
    nil
  ensure
    [r, w].each { |io| io.close if io && !io.closed? }
  end

  # The user's own processes as ps lists them, in the C locale with start times in UTC, for the snapshot in the
  # record of a stop (#325): [pid, parent pid, start, command line] each, the command line as ps gives it (-ww: not cut
  # to a width), never the environment. ps prints the same columns on macOS and on Linux's procps. nil when ps could not
  # run or failed, :timeout when it had not ended within secs.
  def processes(secs)
    out = run_limited({ 'LC_ALL' => 'C', 'TZ' => 'UTC0' }, ['ps', '-A', '-ww', '-o', 'uid=,pid=,ppid=,lstart=,args='], secs, check: true)
    return out unless out.is_a?(String)

    uid = Process.uid.to_s
    out.b.each_line.map do |l|
      # uid pid ppid, then lstart's five fields ("Sat Dec 13 05:31:02 2026"), then the command line as it is.
      f = l.chomp.sub(/\A\s+/, '').split(/\s+/, 9)
      next unless f.size == 9 && f[0] == uid && f[1] =~ /\A\d+\z/ && f[2] =~ /\A\d+\z/

      [f[1].to_i, f[2].to_i, "#{f[3..7].join(' ')} UTC", f[8]]
    end.compact
  end

  # Each process's working folder, a Hash of pid to path, for the pids given, within secs seconds; a pid whose folder
  # cannot be read is not in it. Linux: the /proc/<pid>/cwd link. macOS: lsof, one call for every pid (-F: p<pid> and
  # n<path> lines). Each within secs: on Linux the pids not reached by then are left out, and {} when lsof does not
  # end in time (#325).
  def proc_cwds(pids, secs, on = os)
    return {} if pids.empty?

    if on == :linux
      # One readlink each, with the deadline checked between them: a pid not reached in time is left out (#325).
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + secs
      return pids.each_with_object({}) do |p, h|
        break h if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

        begin
          h[p] = File.readlink("/proc/#{p}/cwd")
        rescue SystemCallError
          nil
        end
      end
    end
    lsof = File.executable?('/usr/sbin/lsof') ? '/usr/sbin/lsof' : 'lsof'
    out = run_limited({ 'LC_ALL' => 'C' }, [lsof, '-w', '-a', '-d', 'cwd', '-p', pids.join(','), '-Fn'], secs)
    return {} unless out.is_a?(String)

    cur = nil
    out.b.each_line.each_with_object({}) do |l, h|
      l = l.chomp
      if l.start_with?('p') then cur = l[1..-1].to_i
      elsif l.start_with?('n') && cur then h[cur] ||= l[1..-1]
      end
    end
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
         'iterm-profiles-dir <home> [os] | iterm-prefs <home> [os] | iterm-default-unlimited <file> | ' \
         'parse-acl <file> <os> <owner>[,<user>...] [folder|parent|file] | acl-group <file> <os> | host-id | ' \
         'name-twin <name> [<prefix>]'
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
  # host-id: this host's id as records hold it (#704), exit 1 when none can be read.
  when 'host-id'
    (h = Platform.host_id) ? puts(h) : exit(1)
  when 'ram'
    r = Platform.ram
    r ? puts("#{r[0]} #{r[1]}") : exit(1)
  when 'parse-meminfo'
    usage.call unless a
    (b = Platform.parse_meminfo(File.read(a))) ? puts(b) : exit(1)
  when 'lock-dir' then a ? puts(Platform.lock_dir(a, on.call(b))) : usage.call
  when 'iterm-profiles-dir', 'iterm-prefs'
    usage.call unless a
    r = cmd == 'iterm-prefs' ? Platform.iterm_prefs(a, on.call(b)) : Platform.iterm_profiles_dir(a, on.call(b))
    r ? puts(r) : exit(1)
  when 'iterm-default-unlimited'
    usage.call unless a
    r = Platform.iterm_default_unlimited(a)
    r.nil? ? exit(1) : puts(r)
  when 'removable-root'
    usage.call unless a
    r = Platform.removable_root(a, on.call(b))
    r ? puts(r) : exit(1)
  # An argument comes in the locale's encoding, which is ASCII where LANG is unset (CI): a path is UTF-8.
  when 'fold' then a ? puts(Platform.fold(a.dup.force_encoding(Encoding::UTF_8))) : usage.call
  # name-twin <name> [<prefix>]: the names on stdin, one a line (git prints a ref name on one line: it holds no
  # control character), taken only from the lines that start with <prefix> and without it. Prints the first that is
  # a twin of <name> (name_twin), and exits 3 when <name> is not valid UTF-8. All of stdin is read, so that the git
  # command writing it gets no SIGPIPE.
  when 'name-twin'
    usage.call unless a
    names = []
    $stdin.binmode.each_line do |l|
      l = l.chomp("\n")
      next if b && !l.start_with?(b)

      names << (b ? l.byteslice(b.bytesize..-1) : l)
    end
    begin
      t = Platform.name_twin(a.b, names)
    rescue ArgumentError
      exit 3
    end
    $stdout.write(t, "\n") if t
  when 'parse-acl'
    usage.call unless a && b && c && %w[folder parent file].include?(d || 'folder')
    ents = Platform.parse_acl(File.binread(a), on.call(b), c.split(','), (d || 'folder').to_sym)
    exit 2 unless ents
    ents.each { |e| $stdout.write(e, "\n") }
  when 'acl-group'
    usage.call unless a && b
    g = Platform.acl_group(File.binread(a), on.call(b))
    g ? $stdout.write(g, "\n") : exit(1)
  else usage.call
  end
end
