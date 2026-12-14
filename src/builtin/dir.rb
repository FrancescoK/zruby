# frozen_string_literal: true

class File
  module Constants
    FNM_NOESCAPE = 0x01
    FNM_PATHNAME = 0x02
    FNM_DOTMATCH = 0x04
    FNM_CASEFOLD = 0x08
    FNM_EXTGLOB = 0x10
    FNM_SHORTNAME = 0
  end

  # @frozen
  #: (String, untyped, ?Integer) -> bool
  def self.fnmatch pattern, path, flags = 0
    pattern = Primitive.coerce_to(pattern, :str)
    raise ArgumentError, "string contains null byte" if pattern.include?("\0")
    path = File.path(path)
    flags = Primitive.coerce_to(flags, :int)
    return Primitive.rb_file_fnmatch(pattern, path, flags) if flags & FNM_EXTGLOB == 0
    Primitive.send(Dir, :brace_expand, pattern, flags, []).any? do |pat|
      Primitive.rb_file_fnmatch(pat, path, flags)
    end
  end

  # @frozen
  #: (String, untyped, ?Integer) -> bool
  def self.fnmatch? pattern, path, flags = 0
    fnmatch pattern, path, flags
  end
end

class Dir
  include Enumerable

  # @frozen
  #: () -> String
  def self.pwd
    Primitive.rb_dir_getwd
  end

  class << self
    alias getwd pwd
  end

  # @frozen
  #: (String) -> Integer
  def self.rmdir dirname
    Primitive.rb_dir_rmdir(File.path(dirname))
  end

  class << self
    alias delete rmdir
    alias unlink rmdir
  end

  # @frozen
  #: (String) -> bool
  def self.empty? dirname
    children(dirname).empty?
  rescue Errno::ENOTDIR
    false
  end

  # @frozen
  #: (?String) -> Integer
  #: (?String) { (String) -> untyped } -> untyped
  def self.chdir path = nil
    if path.nil?
      path = ENV["HOME"] || raise(ArgumentError, "HOME/LOGDIR not set")
    else
      path = File.path(path)
    end
    if block_given?
      prev = pwd
      Primitive.rb_dir_chdir(path)
      begin
        yield path
      ensure
        Primitive.rb_dir_chdir(prev)
      end
    else
      Primitive.rb_dir_chdir(path)
    end
  end

  # @frozen
  #: (Integer) -> Integer
  #: (Integer) { () -> untyped } -> untyped
  def self.fchdir fd
    fd = Primitive.coerce_to(fd, :long)
    return Primitive.rb_dir_chdir(fd) unless block_given?
    prev = allocate
    prev_fd = Primitive.rb_dir_open(prev, ".")
    done = false
    begin
      Primitive.rb_dir_chdir(fd)
      done = true
      yield
    ensure
      Primitive.rb_dir_chdir(prev_fd) if done
      Primitive.rb_dir_close(prev)
    end
  end

  # @frozen
  #: (untyped) -> Integer
  def self.chroot path
    Primitive.rb_dir_chroot(File.path(path))
  end

  # @frozen
  #: (?String) -> String
  def self.home user = nil
    if user.nil?
      h = ENV["HOME"]
      return h.dup if h
      login = Primitive.rb_etc_getlogin
      pw = login && Primitive.rb_etc_passwd(0, login)
      pw ||= Primitive.rb_etc_passwd(0, Process.uid)
      raise ArgumentError, "couldn't find HOME environment -- expanding '~'" if pw.nil?
      return pw[5]
    end
    user = Primitive.coerce_to(user, :str)
    pw = Primitive.rb_etc_passwd(0, user)
    raise ArgumentError, "user #{user} doesn't exist" if pw.nil?
    pw[5]
  end

  # @frozen
  #: (String) -> Dir
  #: (String) { (Dir) -> untyped } -> untyped
  def self.open dirname, encoding: nil
    dir = new(dirname, encoding: encoding)
    return dir unless block_given?
    begin
      yield dir
    ensure
      dir.close
    end
  end

  # @frozen
  #: (String) { (String) -> void } -> nil
  def self.foreach dirname, encoding: nil
    return to_enum(:foreach, dirname, encoding: encoding) unless block_given?
    open(dirname, encoding: encoding) { |dir| dir.each { |e| yield e } }
    nil
  end

  # @frozen
  #: (Integer) -> Dir
  def self.for_fd fd
    dir = allocate
    Primitive.send(dir, :init_fd, Primitive.rb_dir_open(dir, Primitive.coerce_to(fd, :long)), nil, false)
    dir
  end

  # @frozen
  #: (untyped, ?untyped) { (String, Symbol) -> void } -> nil
  #: (untyped, ?untyped) -> Array[[String, Symbol]]
  def self.scan dirname, encoding: nil, &block
    open(dirname, encoding: encoding) { |dir| dir.scan(&block) }
  end

  # @frozen
  #: (String, ?encoding: Encoding | String | nil) -> void
  def initialize dirname, encoding: nil
    path = File.path(dirname).dup
    binary = Primitive.send(Dir, :binary_encoding?, encoding)
    init_fd Primitive.rb_dir_open(self, path), path, binary
  end

  # @frozen
  #: () -> String?
  def read
    raise IOError, "closed directory" if @fd.nil?
    return nil if @pos >= @entries.size
    entry = @entries[@pos]
    @pos += 1
    entry
  end

  # @frozen
  #: () { (String) -> void } -> self
  def each
    return to_enum(:each) unless block_given?
    rewind
    while (entry = read)
      yield entry
    end
    self
  end

  # @frozen
  #: () { (String) -> void } -> self
  def each_child
    return to_enum(:each_child) unless block_given?
    rewind
    while (entry = read)
      next if entry == "." || entry == ".."
      yield entry
    end
    self
  end

  # @frozen
  #: () -> Array[String]
  def children
    rewind
    out = []
    while (entry = read)
      out << entry unless entry == "." || entry == ".."
    end
    out
  end

  # @frozen
  #: () { (String, Symbol) -> void } -> nil
  #: () -> Array[[String, Symbol]]
  def scan
    raise IOError, "closed directory" if @fd.nil?
    pairs = Primitive.rb_dir_entries(@fd, false, true)
    pairs.each { |pair| pair[0] = pair[0].b } if @binary
    return pairs unless block_given?
    pairs.each { |name, type| yield name, type }
    nil
  end

  # @frozen
  #: () -> Integer
  def fileno
    raise IOError, "closed directory" if @fd.nil?
    @fd
  end

  # @frozen
  #: () -> Integer
  #: () { () -> untyped } -> untyped
  def chdir
    return Dir.fchdir(fileno) unless block_given?
    Dir.fchdir(fileno) { yield }
  end

  # @frozen
  #: () -> nil
  def close
    return nil if @fd.nil?
    @fd = nil
    Primitive.rb_dir_close(self)
  end

  # @frozen
  #: () -> self
  def rewind
    raise IOError, "closed directory" if @fd.nil?
    @entries = read_entries
    @pos = 0
    self
  end

  # @frozen
  #: () -> Integer
  def tell
    raise IOError, "closed directory" if @fd.nil?
    @pos
  end

  alias pos tell

  # @frozen
  #: (Integer) -> self
  def seek pos
    raise IOError, "closed directory" if @fd.nil?
    p = Primitive.coerce_to(pos, :long)
    @pos = p < 0 ? 0 : (p > @entries.size ? @entries.size : p)
    self
  end

  # @frozen
  #: (Integer) -> Integer
  def pos= pos
    seek(pos)
    pos
  end

  # @frozen
  #: () -> String?
  def path
    @path
  end

  alias to_path path

  # @frozen
  #: () -> String
  def inspect
    return to_s if @path.nil?
    "#<#{self.class}:#{@path}>"
  end

  private

  # A copy doesn't own the descriptor, so it starts closed.
  # @frozen
  #: (Dir) -> void
  def initialize_copy other
    @fd = nil
  end

  # @frozen
  #: (Integer, String?, bool) -> void
  def init_fd fd, path, binary
    @fd = fd
    @path = path
    @binary = binary
    @entries = read_entries
    @pos = 0
  end

  # @frozen
  #: () -> Array[String]
  def read_entries
    names = Primitive.rb_dir_entries(@fd, false, false)
    @binary ? names.map(&:b) : names
  end

  public

  # @frozen
  #: (untyped, ?Integer) -> Integer
  def self.mkdir path, mode = 0777
    Primitive.rb_dir_mkdir(File.path(path), Primitive.coerce_to(mode, :long))
  end

  # @frozen
  #: (untyped, ?encoding: Encoding | String | nil) -> Array[String]
  def self.entries dirname, encoding: nil
    names = Primitive.rb_dir_entries(File.path(dirname), false, false)
    binary_encoding?(encoding) ? names.map(&:b) : names
  end

  # @frozen
  #: (untyped, ?encoding: Encoding | String | nil) -> Array[String]
  def self.children dirname, encoding: nil
    entries(dirname, encoding: encoding).reject { |name| name == "." || name == ".." }
  end

  # @frozen
  #: (untyped, ?encoding: Encoding | String | nil) { (String) -> void } -> nil
  def self.each_child dirname, encoding: nil
    return to_enum(:each_child, dirname, encoding: encoding) unless block_given?
    children(dirname, encoding: encoding).each { |name| yield name }
    nil
  end

  # @frozen
  #: (untyped) -> bool
  def self.exist? path
    File.directory?(path)
  end

  # Matches are sorted whatever `sort:` says: directories are always read in order.
  # @frozen
  #: (untyped, ?Integer, ?flags: Integer?, ?base: untyped, ?sort: bool) ?{ (String) -> void } -> Array[String]?
  def self.glob pattern, positional_flags = 0, flags: nil, base: nil, sort: true
    raise ArgumentError, "expected true or false as sort: #{sort.inspect}" unless sort == true || sort == false
    flags = Primitive.coerce_to(flags.nil? ? positional_flags : flags, :int)
    if Primitive.rb_builtin_is_array(pattern)
      patterns = pattern
    else
      pattern = Primitive.coerce_to(pattern, :str) unless Primitive.rb_respond_to(pattern, :to_path)
      raise ArgumentError, "nul-separated glob pattern is deprecated" if Primitive.rb_builtin_is_string(pattern) && pattern.include?("\0")
      patterns = [pattern]
    end
    base = File.path(base) unless base.nil?
    base = nil if base && base.empty?
    out = []
    patterns.each do |pat|
      pat = File.path(pat)
      brace_expand(pat, flags, []).each { |one| glob_pattern one, flags, base, out }
    end
    return out unless block_given?
    out.each { |path| yield path }
    nil
  end

  # @frozen
  #: (*untyped, ?base: untyped, ?sort: bool) -> Array[String]
  def self.[] *patterns, base: nil, sort: true
    glob patterns.size == 1 ? patterns[0] : patterns, 0, base: base, sort: sort
  end

  class << self
    private

    # Strings are only UTF-8 or binary, so any encoding but binary leaves names UTF-8.
    # @frozen
    #: (untyped) -> bool
    def binary_encoding? encoding
      !encoding.nil? && Encoding.find(encoding) == Encoding::BINARY
    end

    # Each `{a,b}` alternative, outermost brace first. An unclosed brace expands to
    # nothing.
    # @frozen
    #: (String, Integer, Array[String]) -> Array[String]
    def brace_expand pattern, flags, out
      escape = flags & File::FNM_NOESCAPE == 0
      len = pattern.bytesize
      lbrace = nil
      rbrace = nil
      nest = 0
      i = 0
      while i < len
        c = pattern.getbyte(i)
        if c == 123
          lbrace = i if nest == 0
          nest += 1
        end
        if c == 125 && lbrace
          nest -= 1
          if nest == 0
            rbrace = i
            break
          end
        end
        if c == 92 && escape
          i += 1
          break if i >= len
        end
        i += 1
      end

      if lbrace && rbrace
        prefix = pattern.byteslice(0, lbrace)
        suffix = pattern.byteslice(rbrace + 1, len - rbrace - 1)
        j = lbrace
        while j < rbrace
          j += 1
          start = j
          nest = 0
          while j < rbrace && !(pattern.getbyte(j) == 44 && nest == 0)
            c = pattern.getbyte(j)
            nest += 1 if c == 123
            nest -= 1 if c == 125
            if c == 92 && escape
              j += 1
              break if j == rbrace
            end
            j += 1
          end
          brace_expand prefix + pattern.byteslice(start, j - start) + suffix, flags, out
        end
      elsif lbrace.nil?
        out << pattern
      end
      out
    end

    # @frozen
    #: (String, Integer, String?, Array[String]) -> void
    def glob_pattern pattern, flags, base, out
      return if pattern.empty?
      len = pattern.bytesize
      i = 0
      i += 1 while i < len && pattern.getbyte(i) == 47
      root = pattern.byteslice(0, i)
      segments = glob_segments(pattern.byteslice(i, len - i), flags)
      glob_walk root, false, [segments], flags, base, false, out
    end

    # A pattern's path components as `[kind, text, separator before it]`, kind one of
    # `:plain`, `:magic`, `:recursive` (a `**/`), or `:dir` for a trailing slash.
    # @frozen
    #: (String, Integer) -> Array[Array[untyped]]
    def glob_segments rest, flags
      segments = []
      sep = ""
      len = rest.bytesize
      i = 0
      while i < len
        j = i
        j += 1 while j < len && rest.getbyte(j) != 47
        text = rest.byteslice(i, j - i)
        k = j
        k += 1 while k < len && rest.getbyte(k) == 47
        following = rest.byteslice(j, k - j)
        if text == "**" && !following.empty?
          segments << [:recursive, text, sep] unless segments.last&.first == :recursive
        elsif glob_magic?(text, flags)
          segments << [:magic, text, sep]
        else
          segments << [:plain, glob_unescape(text, flags), sep]
        end
        sep = following
        i = k
      end
      segments << [:dir, nil, sep] unless sep.empty?
      segments
    end

    # @frozen
    #: (String, Integer) -> bool
    def glob_magic? text, flags
      escape = flags & File::FNM_NOESCAPE == 0
      casefold = flags & File::FNM_CASEFOLD != 0
      len = text.bytesize
      i = 0
      while i < len
        c = text.getbyte(i)
        return true if c == 42 || c == 63 || c == 91
        return true if casefold && ((c >= 65 && c <= 90) || (c >= 97 && c <= 122))
        i += 1 if c == 92 && escape
        i += 1
      end
      false
    end

    # @frozen
    #: (String, Integer) -> String
    def glob_unescape text, flags
      return text if flags & File::FNM_NOESCAPE != 0 || !text.include?("\\")
      out = +""
      len = text.bytesize
      i = 0
      while i < len
        i += 1 if text.getbyte(i) == 92 && i + 1 < len
        out << text.byteslice(i, 1)
        i += 1
      end
      out
    end

    # Matches every pattern in `lists` against what's under `path` at once, so two
    # patterns that reach the same directory read it once and can't both report it.
    # Below one directory read, `.` is never a match.
    # @frozen
    #: (String, bool, Array[Array[untyped]], Integer, String?, bool, Array[String]) -> void
    def glob_walk path, known, lists, flags, base, skipdot, out
      expanded = []
      lists.each do |segments|
        expanded << segments
        # A `**/` matches no directories too, joined by the separator before the `**`.
        if segments.first&.first == :recursive
          rest = segments[1, segments.size - 1]
          sep = segments[0][2]
          rest[0] = [rest[0][0], rest[0][1], sep] unless sep.empty? || rest.empty?
          expanded << rest
        end
      end

      match_all = false
      dir_sep = nil
      magic = false
      recursive = false
      plain = nil
      expanded.each do |segments|
        if segments.empty?
          match_all = true
        else
          case segments[0][0]
          when :dir then dir_sep = segments[0][2]
          when :recursive then recursive = true
          when :magic then magic = true
          else (plain ||= []) << segments
          end
        end
      end

      unless path.empty?
        out << path if match_all && (known || !Primitive.rb_file_stat_mode(glob_fs(path, base), false).nil?)
        out << path + dir_sep if dir_sep && File.directory?(glob_fs(path, base))
      else
        out << dir_sep if dir_sep && base
      end

      if magic || recursive
        names = Primitive.rb_dir_entries(path.empty? ? (base || ".") : glob_fs(path, base), true, false)
        return if names.nil?
        dotmatch = flags & File::FNM_DOTMATCH != 0
        names.each do |name|
          next if name == ".."
          next if name == "." && (skipdot || (recursive && !dotmatch))
          dot = name.getbyte(0) == 46
          sub = []
          sep = nil
          real_dir = nil
          expanded.each do |segments|
            next if segments.empty?
            kind, text, seg_sep = segments[0]
            if kind == :recursive
              next if name == "." || (dot && !dotmatch)
              if real_dir.nil?
                mode = Primitive.rb_file_stat_mode(glob_fs(glob_join(path, "/", name), base), false)
                real_dir = !mode.nil? && (mode & File::Stat::S_IFMT) == File::Stat::S_IFDIR
              end
              next unless real_dir
              # Only the first level below keeps the separator written before the `**`.
              sub << (seg_sep == "/" ? segments : [[kind, text, "/"]] + segments[1, segments.size - 1])
              sep ||= seg_sep.empty? ? "/" : seg_sep
            elsif (kind == :magic && Primitive.rb_file_fnmatch(text, name, flags)) || (kind == :plain && text == name)
              sub << segments[1, segments.size - 1]
              sep ||= seg_sep
            end
          end
          glob_walk glob_join(path, sep, name), true, sub, flags, base, true, out unless sub.empty?
        end
      elsif plain
        seen = []
        plain.each do |segments|
          _, name, sep = segments[0]
          next if seen.include?(name)
          seen << name
          sub = plain.select { |other| other[0][1] == name }.map { |other| other[1, other.size - 1] }
          glob_walk glob_join(path, sep, name), false, sub, flags, base, skipdot, out
        end
      end
    end

    # @frozen
    #: (String, String, String) -> String
    def glob_join path, sep, name
      return name if path.empty?
      return path + name if path.end_with?("/")
      path + sep + name
    end

    # @frozen
    #: (String, String?) -> String
    def glob_fs path, base
      return path if base.nil? || path.start_with?("/")
      File.join(base, path)
    end
  end
end
