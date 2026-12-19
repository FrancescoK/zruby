require_relative "../../helper"

class TestMatchDataValuesAt < ZRuby::TestCase
  def test_names_mixed_with_indexes_and_ranges
    m = /(?<a>.)(?<b>.)(?<c>\d+)?/.match("xy")
    assert_equal ["xy", "x", "y", nil, "x", "y", nil], m.values_at(0, :a, "b", :c, 1..2, 5)
    assert_raise(IndexError) { m.values_at(:zz) }
  end
end
