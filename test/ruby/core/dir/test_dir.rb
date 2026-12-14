require_relative "../../helper"
require "tmpdir"
require "fileutils"
require "etc"

class TestDir < ZRuby::TestCase
  def setup
    @tmp = Dir.mktmpdir
    @root = File.realpath(@tmp)
    Dir.mkdir File.join(@root, "sub")
    File.write File.join(@root, "file"), ""
    File.symlink "file", File.join(@root, "link")
    @pwd = Dir.pwd
  end

  def teardown
    Dir.chdir @pwd
    FileUtils.rm_rf @tmp
  end

  def test_scan_returns_names_with_their_types
    assert_equal [["file", :file], ["link", :link], ["sub", :directory]], Dir.scan(@root).sort
    seen = []
    assert_nil Dir.new(@root).scan { |name, type| seen << [name, type] }
    assert_equal [["file", :file], ["link", :link], ["sub", :directory]], seen.sort
  end

  def test_fileno_is_a_close_on_exec_directory_descriptor
    dir = Dir.new(@root)
    io = IO.for_fd(dir.fileno, autoclose: false)
    assert io.close_on_exec?
    dir.close
    assert_raise(IOError) { dir.fileno }
    assert_nil dir.close
  end

  def test_for_fd_shares_the_descriptor
    dir = Dir.new(@root)
    other = Dir.for_fd(dir.fileno)
    assert_nil other.path
    assert_equal ["file", "link", "sub"], dir.children.sort
    assert_equal ["file", "link", "sub"], other.children.sort
    dir.close
    assert_raise(Errno::EBADF) { other.close }
  end

  def test_fchdir_and_chdir_restore_the_working_directory
    dir = Dir.new(@root)
    assert_equal @root, Dir.fchdir(dir.fileno) { Dir.pwd }
    assert_equal @pwd, Dir.pwd
    assert_equal :ok, dir.chdir { :ok }
    assert_equal 0, dir.chdir
    assert_equal @root, Dir.pwd
    assert_raise(Errno::EBADF) { Dir.fchdir(-1) }
  ensure
    dir.close
  end

  def test_chdir_block_returns_even_when_the_original_directory_is_gone
    gone = File.join(@root, "gone")
    Dir.mkdir gone
    sub = Dir.new(File.join(@root, "sub"))
    Dir.chdir(@root) do
      Dir.chdir(gone) { sub.chdir { Dir.rmdir gone } }
    end
    assert_equal @pwd, Dir.pwd
  ensure
    sub.close
  end

  def test_each_rewinds_so_it_sees_new_entries
    dir = Dir.new(@root)
    first = dir.each.to_a
    File.write File.join(@root, "later"), ""
    assert_equal first.size + 1, dir.each.to_a.size
    assert_equal dir.children, dir.children
  ensure
    dir.close
  end

  def test_home_falls_back_to_the_user_database
    login = Etc.getlogin
    expected = (login && Etc.getpwnam(login)&.dir) || Etc.getpwuid.dir
    home = ENV.delete("HOME")
    assert_equal expected, Dir.home
    assert_equal expected, Dir.home(login) if login
  ensure
    ENV["HOME"] = home
  end

  def test_glob_flags_keyword_and_sort_check
    assert_equal [".", "file", "link", "sub"], Dir.glob("*", :ignored, flags: File::FNM_DOTMATCH, base: @root).sort
    assert_raise(ArgumentError) { Dir.glob("*", sort: nil) }
  end

  def test_glob_keeps_the_separator_written_before_a_double_star
    Dir.mkdir File.join(@root, "sub", "deep")
    Dir.chdir(@root) do
      assert_equal ["sub//deep", "sub//deep/"], (Dir.glob("sub//**/deep") + Dir.glob("sub//**/deep/")).sort
      assert_equal ["/", "deep/"], Dir.glob("**/", base: "sub").sort
    end
  end

  def test_for_fd_on_a_non_directory_leaves_the_descriptor_alone
    r, w = IO.pipe
    assert_raise(Errno::ENOTDIR) { Dir.for_fd(r.fileno) }
    GC.start
    w.write "x"
    assert_equal "x", r.read(1)
  ensure
    r&.close
    w&.close
  end

  def test_a_failed_reinitialize_keeps_fileno_on_the_owned_descriptor
    dir = Dir.new(@root)
    assert_raise(TypeError) { dir.send(:initialize, @root, encoding: 1) }
    assert_equal ["file", "link", "sub"], dir.scan.map(&:first).sort
    assert_kind_of File::Stat, IO.for_fd(dir.fileno, autoclose: false).stat
  ensure
    dir.close
  end

  def test_a_copy_does_not_share_the_descriptor
    dir = Dir.new(@root)
    copy = dir.dup
    assert_raise(IOError) { copy.fileno }
    assert_nil copy.close
    assert_kind_of Integer, dir.fileno
  ensure
    dir.close
  end

  def test_dropped_dirs_close_their_descriptors
    2000.times { Dir.new(@root) }
    assert_raise(RangeError) { Dir.fchdir(2**32) }
  end

  def test_mkdir_converts_the_mode_with_to_int
    mode = Object.new
    def mode.to_int = 0o755
    assert_equal 0, Dir.mkdir(File.join(@root, "made"), mode)
  end
end
