# frozen_string_literal: true

require_relative "../../helper"

class TestLinenoGlobal < ZRuby::TestCase
  def read_lines n
    File.open(__FILE__) { |f| n.times { f.gets } }
  end

  def test_gets_sets_the_last_line_number
    File.open(__FILE__) do |f|
      f.gets
      f.gets
      assert_equal 2, $.
    end
  end

  def test_each_thread_has_its_own
    read_lines 1
    assert_equal 3, Thread.new { read_lines 3; $. }.value
    assert_equal 1, $.
  end

  def test_assignment_takes_an_integer
    $. = 7
    assert_equal 7, $.
    assert_raise(TypeError) { $. = "x" }
    assert_equal 7, $.
  end

  def test_assignment_takes_an_int
    assert_raise(RangeError) { $. = 2**31 }
    assert_raise(RangeError) { $. = 2**62 }
    assert_equal 7, ($. = 7)
  end

  def test_global_variables_lists_it
    assert global_variables.include?(:$.)
  end

  def test_a_ractor_has_its_own
    read_lines 1
    r = Ractor.new(__FILE__) do |path|
      File.open(path) { |f| f.gets; f.gets }
      $.
    end
    assert_equal 2, r.value
    assert_equal 1, $.
  end
end
