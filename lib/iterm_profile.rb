#!/usr/bin/env ruby
# frozen_string_literal: true

# The writer of a team's iTerm2 Dynamic Profile (#427).
#
# iTerm2 keeps unlimited scrollback where a profile says so, and each pane of the view is a session of some
# profile, so the view's panes could grow without bound. A team has a profile of its own with bounded
# scrollback, which `fabrikito view` writes before it opens the panes and names in each of them. It is one JSON
# file in iTerm2's DynamicProfiles folder, which iTerm2 reads at its start and again whenever the folder changes.
#
# That folder is the user's live iTerm2 configuration, and a profile can carry a command to run and text to
# send when a session starts. So:
#   - the file holds a fixed set of keys (the profile's name and guid, and the two scrollback keys) and
#     nothing from a team file but the team's id and a number of lines, each checked here too;
#   - it is written whole each time, as a new file renamed into place, so a file someone edited is replaced
#     and never read or merged, and iTerm2 never sees half a file (one malformed file stops it loading any);
#   - the folder is refused when it is a link or is not the user's own, and the profile's path when it is a
#     link or anything but a regular file; every step after the check is made from inside the checked folder,
#     so a folder put in its place meanwhile is not the one written;
#   - a folder that is not there is never made: iTerm2 makes it, and where there is none there is no iTerm2
#     to read a profile;
#   - remove names the one exact file, never a pattern, and no other file of the folder is opened or changed.
#
# The folder is an argument, so the tests write throwaway folders and never the user's own.
#
#   ruby lib/iterm_profile.rb show <folder> <team id> <lines>    the profile's name, its file's path and the
#                                                                 content a write would give, one line each;
#                                                                 writes nothing
#   ruby lib/iterm_profile.rb write <folder> <team id> <lines>   writes the file, prints the profile's name
#   ruby lib/iterm_profile.rb remove <folder> <team id>          removes the file, if it is there
# Exit 0: done. 3: the folder is not there, nothing was done and nothing is said. 1: refused, with the reason
# on stderr (it names no path: the caller knows the folder and says it). 64: usage.
# Written for Ruby 2.6 (macOS's system Ruby), and runs under 3.2.

require 'json'
require 'digest'

module ItermProfile
  # A team's id as a team file can hold it (lib/team_config.rb: PREFIX_RE checks it there). It goes into a
  # file name and into the AppleScript the view runs, so it is checked here as well, whoever calls.
  TEAM_RE = /\A[a-z0-9][a-z0-9-]*\z/.freeze
  # A whole number, written as one: no sign, no exponent, no space, nothing after it.
  LINES_RE = /\A(0|[1-9][0-9]{0,8})\z/.freeze
  ABSENT = 3

  class Refused < StandardError; end

  module_function

  def profile_name(team)
    "fabrikito-#{team}"
  end

  def file_name(team)
    "#{profile_name(team)}.json"
  end

  # The team's own guid: iTerm2 tells profiles apart by it, so it is the same at every write, differs from team
  # to team, and has the form iTerm2's own guids have.
  def guid(team)
    h = Digest::SHA256.hexdigest("fabrikito iTerm2 profile of team #{team}")[0, 32].upcase
    [h[0, 8], h[8, 4], h[12, 4], h[16, 4], h[20, 12]].join('-')
  end

  # The file's whole content. Every key is named here: nothing is copied from a file or a team file, so the
  # profile has no command and no text to send, and inherits the rest from the user's default profile.
  def content(team, lines)
    JSON.generate('Profiles' => [{ 'Name' => profile_name(team), 'Guid' => guid(team),
                                   'Unlimited Scrollback' => false, 'Scrollback Lines' => lines }])
  end

  def team!(team)
    raise Refused, 'the team id is not one a team file can hold (lower-case letters, digits and -)' unless team.to_s =~ TEAM_RE

    team
  end

  def lines!(lines)
    raise Refused, 'the number of scrollback lines is not a whole number' unless lines.to_s =~ LINES_RE

    lines.to_i
  end

  # Enters the folder and yields, or returns ABSENT when it is not there. The folder is looked at without
  # following a link, refused unless it is a real folder of this user, and then entered; the folder entered is
  # compared with the one looked at, so every name used in the block is an entry of the folder that was checked.
  def in_folder(dir)
    st = begin
      File.lstat(dir)
    rescue Errno::ENOENT, Errno::ENOTDIR
      return ABSENT
    end
    raise Refused, 'the DynamicProfiles folder is a link' if st.symlink?
    raise Refused, 'the DynamicProfiles folder is not a folder' unless st.directory?
    raise Refused, "the DynamicProfiles folder is not yours (its owner is user id #{st.uid})" unless st.uid == Process.euid

    Dir.chdir(dir) do
      here = File.stat('.')
      raise Refused, 'the DynamicProfiles folder changed while it was checked' unless here.dev == st.dev && here.ino == st.ino

      yield
    end
  end

  # What is at the profile's name in the folder entered: nil when nothing, or its lstat when it is a regular
  # file. A link there is never followed, read, replaced or removed.
  def entry(name)
    st = begin
      File.lstat(name)
    rescue Errno::ENOENT
      return nil
    end
    raise Refused, "the profile's file is a link" if st.symlink?
    raise Refused, "the profile's file is not a regular file" unless st.file?

    st
  end

  def show(dir, team, lines)
    team!(team)
    n = lines!(lines)
    in_folder(dir) do
      entry(file_name(team))
      puts profile_name(team), File.join(dir, file_name(team)), content(team, n)
      0
    end
  end

  def write(dir, team, lines)
    team!(team)
    n = lines!(lines)
    in_folder(dir) do
      name = file_name(team)
      entry(name)
      # A new file of this run's own (EXCL: never one that is there; NOFOLLOW: never through a link), then a
      # rename, which replaces the name itself and follows nothing.
      tmp = ".#{name}.#{Process.pid}.tmp"
      # Whether this run made the file at that name: when the open fails because something is there already, it
      # is not this run's, and it is left as it is (sec on #843), so no file this run did not make is removed.
      made = false
      begin
        File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |f|
          made = true
          f.write(content(team, n), "\n")
        end
        File.rename(tmp, name)
      rescue SystemCallError
        begin
          File.unlink(tmp) if made
        rescue SystemCallError
          nil
        end
        raise
      end
      puts profile_name(team)
      0
    end
  end

  def remove(dir, team)
    team!(team)
    in_folder(dir) do
      name = file_name(team)
      File.unlink(name) if entry(name)
      0
    end
  end
end

if $PROGRAM_NAME == __FILE__
  usage = lambda do
    warn 'usage: ruby lib/iterm_profile.rb show <folder> <team id> <lines> | write <folder> <team id> <lines> | remove <folder> <team id>'
    exit 64
  end
  cmd, dir, team, lines = ARGV
  begin
    rc = case cmd
         when 'show' then ARGV.size == 4 ? ItermProfile.show(dir, team, lines) : usage.call
         when 'write' then ARGV.size == 4 ? ItermProfile.write(dir, team, lines) : usage.call
         when 'remove' then ARGV.size == 3 ? ItermProfile.remove(dir, team) : usage.call
         else usage.call
         end
    exit rc
  rescue ItermProfile::Refused => e
    warn e.message
    exit 1
  rescue SystemCallError => e
    # The error's own text names the path as it is; the caller names it escaped, so only the kind is said.
    warn "the DynamicProfiles folder or the profile's file could not be used (#{e.class.name.split('::').last})"
    exit 1
  end
end
