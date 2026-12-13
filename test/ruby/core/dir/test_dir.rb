require_relative "../../helper"
require "tmpdir"
require "fileutils"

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
    assert_equal dir.children.sort, other.children.sort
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
    home = ENV.delete("HOME")
    assert Dir.home.start_with?("/")
    assert_equal Dir.home, Dir.home(ENV["USER"] || Etc.getlogin)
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

  def test_mkdir_converts_the_mode_with_to_int
    mode = Object.new
    def mode.to_int = 0o755
    assert_equal 0, Dir.mkdir(File.join(@root, "made"), mode)
  end
end
