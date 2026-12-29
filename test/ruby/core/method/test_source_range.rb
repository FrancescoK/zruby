# frozen_string_literal: true

require_relative "../../helper"

class TestSourceRange < ZRuby::TestCase
  def values(range) = [range.start_line, range.start_column, range.end_line, range.end_column]

  def ranges_in(source, line = 1) = values(eval(source, nil, "file", line).source_range)

  class Methods
    attr_accessor :accessor
    def plain(a,
              b = 2) = a
    alias aliased plain
    define_method(:from_block) { 1 }
    define_method(:from_method, instance_method(:plain))
    define_method(:from_symbol, &:to_s)
    private def after_private; end
  end

  def test_methods
    plain = Methods.new.method(:plain)
    line = plain.source_location[1]
    assert_equal [line, 4, line + 1, 24], values(plain.source_range)
    assert_equal [line + 3, 31, line + 3, 36], values(Methods.instance_method(:from_block).source_range)
    assert_equal [line + 6, 12, line + 6, 34], values(Methods.instance_method(:after_private).source_range)
    %i[aliased from_method].each { |name| assert_equal values(plain.source_range), values(Methods.instance_method(name).source_range) }
    %i[accessor accessor= from_symbol to_s].each { |name| assert_nil Methods.instance_method(name).source_range }
  end

  def test_procs
    assert_equal [1, 5, 1, 10], ranges_in("proc { 1 }")
    assert_equal [2, 1, 4, 5], ranges_in("\n\t->(a) do\n  a\n \tend")
    assert_equal [1, 7, 3, 1], ranges_in("lambda {\r\n  1\r\n}")
    assert_equal [1, 5, 1, 13], ranges_in('proc { "é" }')
    assert_equal [1, 5, 1, 16], ranges_in("proc { _1 + _2 }")
    assert_nil :upcase.to_proc.source_range
    assert_nil 1.method(:+).to_proc.source_range
    assert_equal values(Methods.instance_method(:plain).source_range), values(Methods.new.method(:plain).to_proc.source_range)
  end

  def test_eval_lines
    assert_equal [100, 5, 101, 4], ranges_in("proc {\n 1 }", 100)
    assert_equal [0, 5, 1, 4], ranges_in("proc {\n 1 }", 0)
    assert_equal [-5, 5, -5, 10], ranges_in("proc { 1 }", -5)
  end

  # The line of the block, rather than of the first thing it does.
  def test_source_location_line
    assert_equal ["file", 2], eval("\nproc do\n\n  puts\nend", nil, "file").source_location
    assert_equal ["file", 1], eval("def self.late\n\n  puts\nend\nmethod(:late)", nil, "file").source_location
  end

  def test_paths
    range = proc {}.source_range
    assert_equal __FILE__, range.path
    assert_equal File.realpath(__FILE__), range.absolute_path
    assert range.path.frozen?
    # An `eval` isn't from the file that it is given.
    range = eval("proc {}", nil, __FILE__).source_range
    assert_equal __FILE__, range.path
    assert_nil range.absolute_path
    range = eval("proc { -> {} }").call.source_range
    assert range.path.start_with?("(eval at #{__FILE__}:")
    assert_nil range.absolute_path
    assert_nil Methods.class_eval("def evaled; end; instance_method(:evaled)", "/path").source_range.absolute_path
  end

  # The first symbol there is.
  def test_file_named_initialize
    block = eval("proc { 1 }", nil, "initialize", 5)
    assert_equal ["initialize", 5], block.source_location
    assert_equal "initialize", block.source_range.path
    eval("NAMED_INITIALIZE = 1", binding, "initialize", 7)
    assert_equal ["initialize", 7], self.class.const_source_location(:NAMED_INITIALIZE)
  end

  def test_object
    range = eval("proc { 1 }", nil, "file").source_range
    assert_equal "#<Ruby::SourceRange file:(1,5)-(1,10)>", range.inspect
    assert_equal [], range.instance_variables
    refute range.frozen?
    refute Ruby::SourceRange.respond_to?(:new)
    assert_raise(TypeError) { Ruby::SourceRange.allocate }
    assert_raise(TypeError) { range.dup }
    assert_raise(TypeError) { Marshal.dump(range) }
  end
end
