require_relative "../../helper"
require "erb"

class TestKernelPrint < ZRuby::TestCase
  def with_stdout(io)
    orig = $stdout
    $stdout = io
    yield
  ensure
    $stdout = orig
  end

  def quietly
    orig = $VERBOSE
    $VERBOSE = nil
    yield
  ensure
    $VERBOSE = orig
  end

  def test_kernel_print_calls_write_directly_on_stdout
    # String inherits private Kernel#print; Kernel#print must call $stdout.write, not $stdout.print.
    s = +""
    def s.write(arg)
      self << arg.to_s
    end
    with_stdout(s) do
      assert_nil print("hello ", "world")
      assert_nil Kernel.print("!")
      ERB.new("val=<%= 1 + 2 %>").run
    end
    assert_equal "hello world!val=3", s

    # Even when $stdout defines a public #print, Kernel#print dispatches to #write.
    seen = []
    out = Object.new
    out.define_singleton_method(:print) { |*a| seen << [:print, a] }
    out.define_singleton_method(:write) { |a| seen << [:write, a.class, a] }
    with_stdout(out) do
      print 123, nil, :sym
    end
    assert_equal [[:write, Integer, 123], [:write, NilClass, nil], [:write, Symbol, :sym]], seen
  end

  def test_kernel_print_separators_lastline_and_stdout_capture
    orig_fs = $,
    orig_rs = $\
    orig_last = $_
    seen = []
    out = Object.new
    out.define_singleton_method(:write) do |a|
      seen << a
      if a == "first"
        $, = ";"
        $\ = "?"
      end
    end
    begin
      with_stdout(out) do
        $_ = "from_last"
        print
        quietly do
          $, = ","
          $\ = "!"
          print "a", "b"
          print "first", "second", "third"
        end
      end
    ensure
      quietly do
        $, = orig_fs
        $\ = orig_rs
      end
      $_ = orig_last
    end
    assert_equal ["from_last", "a", ",", "b", "!", "first", ";", "second", ";", "third", "?"], seen

    # $stdout is captured once per print call, and private #write is still invoked.
    first_seen = []
    second_seen = []
    second = Object.new
    second.define_singleton_method(:write) { |a| second_seen << a }
    first = Object.new
    first.define_singleton_method(:write) do |a|
      first_seen << a
      $stdout = second
    end
    with_stdout(first) do
      first.singleton_class.send(:private, :write)
      print "one", "two"
    end
    assert_equal ["one", "two"], first_seen
    assert_equal [], second_seen
  end

  def test_io_print_raw_args_separators_and_non_string_to_s
    r, w = IO.pipe
    orig_fs = $,
    orig_rs = $\
    orig_last = $_
    begin
      seen = []
      w.define_singleton_method(:write) do |arg|
        seen << [arg.class, arg]
        arg.to_s.bytesize
      end
      quietly do
        $_ = "last"
        $, = ","
        $\ = "!"
        assert_nil w.print
        assert_nil w.print(123, nil, :sym)
      end
      assert_equal [
        [String, "last"], [String, "!"],
        [Integer, 123], [String, ","], [NilClass, nil], [String, ","], [Symbol, :sym], [String, "!"]
      ], seen
    ensure
      quietly do
        $, = orig_fs
        $\ = orig_rs
      end
      $_ = orig_last
      r.close
      w.close
    end

    # IO#write / IO#print fall back to #<Class:0x...> when obj#to_s returns a non-String.
    r2, w2 = IO.pipe
    begin
      o = Object.new
      def o.to_s
        123
      end
      b = Class.new(BasicObject) do
        def to_s
          123
        end
      end.new
      w2.print o, "\n", b
      w2.close
      lines = r2.read.split("\n")
      assert_match(/\A#<Object:0x[0-9a-f]+>\z/, lines[0])
      assert_match(/\A#<#<Class:0x[0-9a-f]+>:0x[0-9a-f]+>\z/, lines[1])
    ensure
      w2.close unless w2.closed?
      r2.close
    end
  end
end
