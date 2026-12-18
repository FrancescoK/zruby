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

  def test_nonblocking_lock_on_a_held_file_returns_false
    assert_equal 0, @holder.flock(File::LOCK_EX)
    File.open(@path, "w") do |f|
      assert_equal false, f.flock(File::LOCK_EX | File::LOCK_NB)
    end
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

  def test_kill_interrupts_a_thread_waiting_for_a_lock
    @holder.flock(File::LOCK_EX)
    waiter = Thread.new { File.open(@path, "w") { |f| f.flock(File::LOCK_EX) } }
    Thread.pass until waiter.status == "sleep" || !waiter.alive?
    assert_equal "sleep", waiter.status
    waiter.kill
    waiter.join
    assert_equal false, waiter.status
  end
end
