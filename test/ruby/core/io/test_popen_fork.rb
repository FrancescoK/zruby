require_relative "../../helper"

# IO.popen("-") forks, and the child gets nil instead of an IO.
class TestIOPopenFork < ZRuby::TestCase
  # What the child prints in the block, its status, and what it reports if it goes on after it.
  def popen_child
    parent = Process.pid
    went_on, report = IO.pipe
    begin
      output = IO.popen("-") { |io| io ? io.read : yield }
      report.write "went on" unless Process.pid == parent
    ensure
      unless Process.pid == parent
        report.write "ensure"
        report.close
        exit!(9)
      end
    end
    report.close
    [output, $?.exitstatus, went_on.read]
  ensure
    went_on&.close
  end

  def test_the_child_ends_with_its_block
    assert_equal ["hi\n", 0, ""], popen_child { puts "hi" }
  end

  def test_what_the_child_printed_is_flushed
    assert_equal ["no newline", 0, ""], popen_child { $stdout.sync = false; print "no newline" }
  end

  def test_the_ways_to_leave_the_block
    assert_equal ["a", 0, ""], popen_child { print "a"; raise "unseen" }
    assert_equal ["b", 0, ""], popen_child { print "b"; exit 3 }
    assert_equal ["c", 4, ""], popen_child { $stdout.syswrite "c"; exit! 4 }
    assert_equal ["d", 0, ""], catch(:out) { popen_child { print "d"; throw :out } }
  end

  def test_an_ensure_inside_the_block_runs
    assert_equal ["ab", 0, ""], popen_child { begin; print "a"; ensure; print "b"; end }
  end

  def test_the_child_goes_on_without_a_block
    io = IO.popen("-")
    if io.nil?
      $stdout.syswrite "child"
      exit! 5
    end
    assert_equal "child", io.read
    io.close
    assert_equal 5, $?.exitstatus
  end
end
