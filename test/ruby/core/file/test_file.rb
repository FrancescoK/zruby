require_relative "../../helper"
require "tempfile"
require "tmpdir"

class TestFile < ZRuby::TestCase
  def test_size_flushes_writable_and_preserves_readonly_read_buffer
    # Non-regular fd buffers when sync = false; File#size must flush wbuf before fstat.
    r, w = IO.pipe
    fw = File.new(w.fileno, "w", autoclose: false)
    begin
      fw.sync = false
      fw.write "hello"
      assert_equal :wait_readable, r.read_nonblock(5, exception: false)
      fw.size
      assert_equal "hello", r.read_nonblock(5)
    ensure
      fw.close unless fw.closed?
      r.close unless r.closed?
      w.close unless w.closed?
    end

    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample")
      File.write path, "line1\nline2\n"

      # Read-only File#size must not clear BUF_READ.
      fr = File.open(path, "r")
      begin
        assert_equal "line1\n", fr.gets
        assert_equal 12, fr.size
        assert_raise(IOError) { fr.sysread 1 }
        assert_raise(IOError) { fr.sysseek 0 }
      ensure
        fr.close
      end
      assert_raise(IOError) { fr.size }

      # File#size calls fstat directly without dispatching to overridden #stat/#flush.
      sub = Class.new(File) do
        def stat = raise("should not call stat")
        def flush = raise("should not call flush")
      end
      sf = sub.open(path, "r+")
      begin
        assert_equal 12, sf.size
      ensure
        sf.close
      end
    end
  end

  def test_new_for_fd_path_option_and_autoclose_cleanup
    r, w = IO.pipe
    begin
      orig = +"/tmp/custom"
      f = File.new(r.fileno, mode: "r", path: orig, autoclose: false)
      orig << "_mutated"
      assert_equal "/tmp/custom", f.path
      refute f.path.frozen?
      f.path << "_local"
      assert_equal "/tmp/custom", f.path
      f.close

      f_nil = File.new(r.fileno, mode: "r", path: nil, autoclose: false)
      assert_nil f_nil.path
      f_nil.close

      to_str_obj = Object.new
      def to_str_obj.to_str = "/tmp/from_to_str"
      f_str = File.new(r.fileno, mode: "r", path: to_str_obj, autoclose: false)
      assert_equal "/tmp/from_to_str", f_str.path
      f_str.close

      to_path_only = Object.new
      def to_path_only.to_path = "/tmp/from_to_path"
      assert_raise(TypeError) { File.new(r.fileno, mode: "r", path: to_path_only, autoclose: false) }
      assert_raise(TypeError) { File.new(r.fileno, mode: "r", path: false, autoclose: false) }
      assert_raise(Errno::EBADF) { File.new(-1, mode: "r", path: 123) }

      # Failed File.new(fd, autoclose: true) must not close the underlying kernel fd on GC.
      assert_raise(TypeError) { File.new(r.fileno, mode: "r", path: 123, autoclose: true) }
      assert_raise(ArgumentError) { File.new(r.fileno, mode: "r", binmode: true, textmode: true, autoclose: true) }
      GC.start
      w.write "ok"
      assert_equal "ok", r.read(2)
    ensure
      r.close unless r.closed?
      w.close unless w.closed?
    end
  end

  def test_tempfile_anonymous_and_size
    Tempfile.create(anonymous: true) do |f|
      assert_equal File.join(Dir.tmpdir, ""), f.path
      f.write "abc"
      assert_equal 3, f.size
    end
  end

  def test_extname
    assert_equal ".rb", File.extname("lib/a.b/c.rb")
    assert_equal "", File.extname(".bashrc")
    assert_equal ".conf", File.extname("..app.conf")
    assert_equal ".", File.extname("foo.")
    refute_predicate File.extname("noext"), :frozen?
  end

  def test_truncate_flushes_buffered_writes_first
    Dir.mktmpdir do |dir|
      path = File.join(dir, "t")
      File.open(path, "w") do |f|
        f.sync = false
        f.write "hello world"
        assert_equal 0, f.truncate(5)
      end
      assert_equal "hello", File.read(path)
      assert_equal 0, File.truncate(path, 2)
      assert_equal "he", File.read(path)
    end
  end

  def test_truncate_errors
    Dir.mktmpdir do |dir|
      missing = File.join(dir, "missing")
      e = assert_raise(Errno::ENOENT) { File.truncate(missing, 0) }
      assert_match(/rb_file_s_truncate - #{Regexp.escape(missing)}/, e.message)

      path = File.join(dir, "t")
      File.write(path, "abc")
      File.open(path, "r+") do |f|
        assert_raise(Errno::EINVAL) { f.truncate(-1) }
      end
    end
  end

  def test_lstat_is_of_the_link_itself
    Dir.mktmpdir do |dir|
      target = File.join(dir, "target")
      link = File.join(dir, "link")
      File.write(target, "x")
      File.symlink(target, link)
      File.open(link) do |f|
        assert_predicate f.lstat, :symlink?
        refute_predicate f.stat, :symlink?
      end
      f = File.open(target)
      f.close
      assert_raise(IOError) { f.lstat }
    end
  end

  def test_realdirpath_allows_only_a_missing_last_component
    Dir.mktmpdir do |dir|
      dir = File.realpath(dir)
      Dir.chdir(dir) do
        Dir.mkdir "real"
        File.symlink "missing", "dangling"
        File.symlink "dangling", "via_dangling"
        assert_equal "#{dir}/real/missing", File.realdirpath("real/missing")
        assert_equal "#{dir}/missing", File.realdirpath("dangling")
        assert_equal "#{dir}/missing/x", File.realdirpath("via_dangling/x")
        assert_raise(Errno::ENOENT) { File.realdirpath("real/missing/") }
        assert_raise(Errno::ENOENT) { File.realdirpath("real/missing/x") }
        assert_raise(Errno::ENOENT) { File.realdirpath("dangling/x") }
      end
    end
  end

  def test_truncate_converts_the_length
    Tempfile.create("truncate") do |f|
      f.write "abcdef"
      f.flush
      len = Object.new
      def len.to_int = 3
      File.truncate(f.path, len)
      assert_equal 3, File.size(f.path)
      File.truncate(f.path, 1.9)
      assert_equal 1, File.size(f.path)
    end
  end

  def test_lchown_does_not_follow_the_link
    Dir.mktmpdir do |dir|
      link = File.join(dir, "link")
      File.symlink "missing", link
      st = File.lstat(link)
      assert_equal 1, File.lchown(st.uid, st.gid, link)
      assert_equal 1, File.lchown(nil, -1, link)
      assert_raise(Errno::ENOENT) { File.chown(nil, nil, link) }
    end
  end
end
