# frozen_string_literal: true

require_relative "../../helper"
require "stringio"

class TestThreadAbortAndReportOnException < ZRuby::TestCase
  def setup
    @saved_abort = Thread.abort_on_exception
    @saved_report = Thread.report_on_exception
    @saved_stderr = $stderr
  end

  def teardown
    Thread.abort_on_exception = @saved_abort
    Thread.report_on_exception = @saved_report
    $stderr = @saved_stderr
  end

  def test_class_abort_on_exception_defaults_to_false_and_coerces_to_bool
    assert_equal false, Thread.abort_on_exception
    assert_equal 1, (Thread.abort_on_exception = 1)
    assert_equal true, Thread.abort_on_exception
    assert_nil(Thread.abort_on_exception = nil)
    assert_equal false, Thread.abort_on_exception
  end

  def test_class_abort_on_exception_is_shared_with_subclasses
    sub = Class.new(Thread)
    Thread.abort_on_exception = true
    assert_equal true, sub.abort_on_exception
    sub.abort_on_exception = false
    assert_equal false, Thread.abort_on_exception
  end

  def test_instance_abort_on_exception_defaults_to_false_and_returns_assigned_value
    q = Thread::Queue.new
    t = Thread.new { q.pop }
    assert_equal false, t.abort_on_exception
    assert_equal :yes, (t.abort_on_exception = :yes)
    assert_equal true, t.abort_on_exception
    assert_nil(t.abort_on_exception = nil)
    assert_equal false, t.abort_on_exception
    q.push(:done)
    t.join
  end

  def test_instance_abort_on_exception_raises_in_main_thread
    $stderr = StringIO.new(+"")
    q = Thread::Queue.new
    t = Thread.new do
      q.pop
      raise RuntimeError, "from worker"
    end
    t.abort_on_exception = true
    err = assert_raise(RuntimeError) do
      q.push(:go)
      sleep(2)
    end
    assert_equal "from worker", err.message
    assert_raise(RuntimeError) { t.join }
  end

  def test_class_abort_on_exception_raises_in_main_thread
    $stderr = StringIO.new(+"")
    Thread.abort_on_exception = true
    q = Thread::Queue.new
    t = Thread.new do
      q.pop
      raise RuntimeError, "from global abort"
    end
    err = assert_raise(RuntimeError) do
      q.push(:go)
      sleep(2)
    end
    assert_equal "from global abort", err.message
    assert_raise(RuntimeError) { t.join }
  end

  def test_report_on_exception_defaults_and_inheritance
    assert_equal true, Thread.report_on_exception
    assert_equal true, Thread.main.report_on_exception

    Thread.report_on_exception = false
    assert_equal false, Thread.report_on_exception
    assert_equal true, Thread.main.report_on_exception

    t = Thread.new { Thread.current.report_on_exception }
    assert_equal false, t.value
    assert_equal false, t.report_on_exception
  end

  def test_report_on_exception_writes_backtrace_to_stderr_when_true
    buf = StringIO.new(+"")
    $stderr = buf
    t = Thread.new do
      Thread.current.report_on_exception = true
      raise RuntimeError, "reported failure"
    end
    Thread.pass while t.alive?
    assert_match(/terminated with exception \(report_on_exception is true\):/, buf.string)
    assert_match(/#{Regexp.escape(__FILE__)}:\d+:.*reported failure \(RuntimeError\)/, buf.string)
    assert_raise(RuntimeError) { t.join }
  end

  def test_abort_on_exception_still_propagates_when_stderr_write_fails
    broken = Object.new
    def broken.write _
      raise IOError, "closed stream"
    end
    $stderr = broken
    q = Thread::Queue.new
    t = Thread.new do
      q.pop
      raise RuntimeError, "must still abort"
    end
    t.abort_on_exception = true
    err = assert_raise(RuntimeError) do
      q.push(:go)
      sleep(2)
    end
    assert_equal "must still abort", err.message
    assert_raise(RuntimeError) { t.join }
  end

  def test_report_on_exception_stays_silent_when_false
    buf = StringIO.new(+"")
    $stderr = buf
    t = Thread.new do
      Thread.current.report_on_exception = false
      raise RuntimeError, "silent failure"
    end
    Thread.pass while t.alive?
    assert_equal "", buf.string
    assert_raise(RuntimeError) { t.join }
  end
end
