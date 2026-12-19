require_relative "../../helper"
require "tmpdir"
require "fileutils"

class TestFlock < ZRuby::TestCase
  def setup
    @tmp = Dir.mktmpdir
    @path = File.join(@tmp, "lock")
    File.write @path, ""
    @holder = File.open(@path, "w")
  end

  def teardown
    @holder.close unless @holder.closed?
    FileUtils.rm_rf @tmp
  end

  def test_waiting_for_a_lock_lets_other_threads_run
    @holder.flock(File::LOCK_EX)
    waiter = Thread.new { File.open(@path, "w") { |f| f.flock(File::LOCK_EX) } }
    ticks = 0
    5.times { sleep 0.01; ticks += 1 }
    assert_equal 5, ticks
    assert_equal "sleep", waiter.status
    @holder.flock(File::LOCK_UN)
    assert_equal 0, waiter.value
  end

end
