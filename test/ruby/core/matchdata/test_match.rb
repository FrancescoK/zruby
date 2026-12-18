require_relative "../../helper"

class TestMatchDataMatch < ZRuby::TestCase
  def test_match_length_counts_characters
    m = /(é)(ñ+)/.match("aéññb")
    assert_equal "ññ", m.match(2)
    assert_equal 2, m.match_length(2)
  end

  def test_out_of_range_raises
    m = /(?<a>.)/.match("q")
    assert_raise(IndexError) { m.match(2) }
    assert_raise(IndexError) { m.match_length(:zz) }
  end

  def test_array_pattern
    case /(\d+)-(\d+)/.match("12-34")
    in [x, y] then assert_equal ["12", "34"], [x, y]
    end
  end
end
