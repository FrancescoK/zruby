# frozen_string_literal: true

require_relative "../../helper"

class TestProcessDaemon < ZRuby::TestCase
  # The last expression of the block, as seen by the daemon it started.
  def in_child
    r, w = IO.pipe
    pid = fork do
      r.close
      result = begin
        yield w
      rescue Exception => e
        [e.class, e.message]
      end
      w.write Marshal.dump(result)
      w.flush
      exit! 7
    end
    w.close
    Process.wait pid
    # The parent of the daemon leaves without running the rest.
    @status = $?.exitstatus
    Marshal.load(r.read)
  ensure
    r.close
  end

  def null_descriptors
    null = File.stat(File::NULL)
    (0..2).select { |fd| IO.for_fd(fd, autoclose: false).stat.then { |s| s.chardev? && s.rdev == null.rdev } }
  end

  def test_detaches
    result, before, pid, group, session = in_child do
      before = Process.pid
      [Process.daemon, before, $$, Process.getpgrp, Process.getsid]
    end
    assert_equal 0, result
    assert_equal 0, @status
    refute_equal before, pid
    assert_equal [pid, pid], [group, session]
  end

  def test_directory
    here = Dir.pwd
    assert_equal "/", in_child { Process.daemon; Dir.pwd }
    assert_equal "/", in_child { Process.daemon(false); Dir.pwd }
    assert_equal here, in_child { Process.daemon(true); Dir.pwd }
  end

  def test_stdio
    assert_equal [0, 1, 2], in_child { Process.daemon; null_descriptors }
    before, after = in_child do
      STDIN.reopen(__FILE__)
      STDOUT.reopen(IO.pipe[1])
      before = null_descriptors
      Process.daemon(nil, true)
      [before, null_descriptors]
    end
    assert_equal before, after
    assert_equal [], after & [0, 1]
  end

  def test_buffered_output_is_written_once
    output, w = IO.pipe
    in_child do
      STDOUT.reopen(w)
      STDOUT.sync = false
      $stdout = STDOUT
      print "before,"
      Process.daemon(true, true)
      print "after"
      STDOUT.flush
      nil
    end
    w.close
    assert_equal "before,after", output.read
  ensure
    output.close
  end

  def test_other_files_and_threads
    line, threads = in_child do
      file = File.open(__FILE__)
      Thread.new { sleep }
      Process.daemon
      [file.gets, Thread.list.size]
    end
    assert_equal "# frozen_string_literal: true\n", line
    assert_equal 1, threads
  end

  def test_without_null_device
    result = in_child do
      Process.setrlimit(:NOFILE, 40)
      files = []
      begin
        loop { files << File.open(__FILE__) }
      rescue Errno::EMFILE
      end
      Process.daemon
    end
    assert_equal 0, result
  end

  def test_errors
    lying = Class.new { def ==(_) = true; def nil? = true }.new
    assert_raise(ArgumentError) { Process.daemon(lying) }
    assert_equal "expected true or false as nochdir: 0", assert_raise(ArgumentError) { Process.daemon(0) }.message
    assert_equal "expected true or false as noclose: :a", assert_raise(ArgumentError) { Process.daemon(true, :a) }.message
    assert_raise(ArgumentError) { Process.daemon(true, true, true) }
    error = Ractor.new { begin; Process.daemon; rescue => e; e.class; end }.value
    assert_equal Ractor::IsolationError, error
  end
end
