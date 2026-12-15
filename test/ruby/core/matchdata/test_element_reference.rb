require_relative "../../helper"

class TestMatchDataElementReference < ZRuby::TestCase
  class IntLike
    def initialize(value, gc: false)
      @value = value
      @gc = gc
    end

    def to_int
      GC.start if @gc
      @value
    end

    def <=>(other)
      @value <=> other.to_int
    end
  end

  class SubRange < Range; end

  def test_start_and_length_indexing
    md = /(.)(.)(\d+)(\d)/.match("THX1138.")
    assert_equal ["HX1138", "H"], md[0, 2]
    assert_equal ["H", "X"], md[1, 2]
    assert_equal ["X", "113"], md[-3, 2]
    assert_equal ["HX1138"], md[-5, 1]
    assert_equal [], md[-5, 0]
    assert_nil md[-6, 1]
    assert_nil md[-6, 0]
    assert_nil md[-(1 << 62), 1]
    assert_equal [], md[5, 0]
    assert_equal [], md[5, 2]
    assert_nil md[5, -1]
    assert_nil md[6, 0]
    assert_nil md[6, 1]
    assert_equal ["113", "8"], md[3, 10]
    assert_equal ["HX1138", "H", "X", "113", "8"], md[0, (1 << 62) - 1]
    assert_equal [], md[3, 0]
    assert_nil md[3, -1]
    assert_equal ["b", nil, "b"], /(a)?(b)/.match("b")[0, 3]
  end

  def test_nil_length_falls_back_to_single_arg
    md = /(?<first>.)(?<second>.)(?<num>\d+)(?<last>\d)/.match("THX1138.")
    assert_equal "H", md[1, nil]
    assert_equal "H", md[:first, nil]
    assert_equal "H", md["first", nil]
    assert_equal ["H", "X"], md[1..2, nil]
    assert_nil md[-5, nil]
    assert_nil md[5, nil]
  end

  def test_range_indexing
    md = /(.)(.)(\d+)(\d)/.match("THX1138.")
    assert_equal ["H", "X", "113"], md[1..3]
    assert_equal ["H", "X"], md[1...3]
    assert_equal ["HX1138", "H", "X", "113", "8"], md[0..-1]
    assert_equal ["HX1138", "H"], md[-5..1]
    assert_nil md[-6..1]
    assert_equal [], md[..-6]
    assert_equal ["113", "8"], md[3..10]
    assert_equal [], md[3..1]
    assert_equal [], md[5..5]
    assert_equal [], md[5..]
    assert_nil md[6..6]
    assert_nil md[6..]
    assert_equal ["113", "8"], md[3..]
    assert_equal ["HX1138", "H"], md[..1]
    assert_equal ["HX1138", "H", "X", "113", "8"], md[nil..nil]
    assert_equal ["HX1138", "H", "X", "113", "8"], md[nil...nil]
    assert_equal ["H", "X"], md[SubRange.new(1, 2)]
    assert_equal ["b", nil, "b"], /(a)?(b)/.match("b")[0..2]
  end

  def test_coercion_and_errors
    md = /(.)(.)(\d+)(\d)/.match("THX1138.")
    assert_nil md[-5]

    one = IntLike.new(1, gc: true)
    two = IntLike.new(2)
    assert_equal "H", md[one]
    assert_equal ["H", "X"], md[one, two]
    assert_equal ["H", "X"], md[one..two]
    assert_equal ["H", "X"], md[1.9, 2.9]

    assert_raise(ArgumentError) { md[] }
    assert_raise(ArgumentError) { md[0, 1, 2] }
    assert_raise(TypeError) { md[:a, 1] }
    assert_raise(TypeError) { md[0..1, 1] }
    assert_raise(TypeError) { md[100, "bad"] }
    assert_raise(TypeError) { Regexp.last_match(1..2) }
  end
end
