# frozen_string_literal: true

require_relative "../../helper"

class TestSignal < ZRuby::TestCase
  class IntLike
    def initialize value
      @value = value
    end

    def to_int
      @value
    end
  end

  class StrLike
    def initialize value
      @value = value
    end

    def to_str
      @value
    end
  end

  def test_list_and_signame_aliases
    list = Signal.list
    assert_equal 0, list["EXIT"]
    if list["CHLD"]
      assert_equal list["CHLD"], list["CLD"]
      assert_equal "CHLD", Signal.signame(list["CHLD"])
    end
    assert_equal "ABRT", Signal.signame(list["ABRT"])
    assert_equal "EXIT", Signal.signame(IntLike.new(0))
    assert_nil Signal.signame(-1)
    assert_raise(TypeError) { Signal.signame "EXIT" }
    assert_raise(TypeError) { Signal.signame IntLike.new("nope") }
  end

  def test_trap_symbol_and_to_str_commands
    saved = Signal.trap(:USR1, :IGNORE)
    begin
      assert_equal "IGNORE", Signal.trap(:USR1, :SIG_IGN)
      assert_equal "IGNORE", Signal.trap(:USR1, :"")
      assert_equal "IGNORE", Signal.trap(:USR1, :DEFAULT)
      assert_equal "DEFAULT", Signal.trap(:USR1, :SIG_DFL)
      assert_equal "DEFAULT", Signal.trap(:USR1, :SYSTEM_DEFAULT)
      assert_equal "SYSTEM_DEFAULT", Signal.trap(:USR1, :EXIT)
      assert_equal "EXIT", Signal.trap(:USR1, StrLike.new("IGNORE"))
      assert_equal "IGNORE", Signal.trap(:USR1, :"$zruby_test_signal_sym = 42")

      $zruby_test_signal_sym = nil
      Process.kill :USR1, Process.pid
      assert_equal 42, $zruby_test_signal_sym
      assert_equal "$zruby_test_signal_sym = 42", Signal.trap(:USR1, saved)

      assert_raise(TypeError) { Signal.trap :USR1, StrLike.new(123) }
    ensure
      Signal.trap :USR1, saved
    end
  end

  def test_negative_and_reserved_signal_names
    err = assert_raise(ArgumentError) { Signal.trap("-HUP") {} }
    assert_equal "negative signal name: -HUP", err.message

    err = assert_raise(ArgumentError) { Signal.trap(:"-HUP") {} }
    assert_equal "negative signal name: -HUP", err.message

    err = assert_raise(ArgumentError) { Signal.trap("-SIGHUP") {} }
    assert_equal "negative signal name: -SIGHUP", err.message

    err = assert_raise(ArgumentError) { Signal.trap("-") {} }
    assert_equal "negative signal name: -", err.message

    err = assert_raise(ArgumentError) { SignalException.new "-HUP" }
    assert_equal "negative signal name: -HUP", err.message

    err = assert_raise(ArgumentError) { Process.kill "--HUP", Process.pid }
    assert_equal "unsupported signal 'SIG-HUP'", err.message

    err = assert_raise(ArgumentError) { Signal.trap :PROF, "DEFAULT" }
    assert_equal "can't trap reserved signal: SIGPROF", err.message
  end

  def test_io_popen_direct_exec_and_empty_command
    assert_raise(Errno::ENOENT) { IO.popen("") {} }
    assert_raise(Errno::ENOENT) { IO.popen("   ") {} }
    assert_equal "hello\n", IO.popen("echo hello", &:read)
    assert_equal "hi\n", IO.popen("echo hi | cat", &:read)
  end
end
