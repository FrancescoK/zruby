require_relative "../../helper"

class TestMatchDataIntegerAt < ZRuby::TestCase
  def test_nil_when_no_number_starts_the_capture
    m = /(?<x>.*)/
    assert_nil m.match("ff").integer_at(0)
    assert_nil m.match("-").integer_at(0)
    assert_nil m.match("0x").integer_at(0, 16)
    assert_equal 0, m.match("0b2").integer_at(0, 0)
    assert_equal 255, m.match("ff").integer_at(:x, 16)
  end

  def test_index_and_base
    m = /(\d)(\d)/.match("12")
    assert_equal 2, m.integer_at(-1)
    assert_nil m.integer_at(-3)
    assert_nil m.integer_at(5)
    assert_equal 1, m.integer_at(0, 2.9)
    assert_raise(ArgumentError) { m.integer_at(0, 37) }
    assert_raise(IndexError) { /(?<a>\d)/.match("1").integer_at(:missing, -1) }
  end
end
