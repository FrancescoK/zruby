require_relative "../../helper"

class TestMatchDataDuplicateNames < ZRuby::TestCase
  # A name used by several groups refers to the last of them that took part.
  def test_alternation_picks_the_group_that_matched
    m = /(?<a>1)|(?<a>2)/.match("1")
    assert_equal "1", m[:a]
    assert_equal 0, m.begin(:a)
    assert_equal [0, 1], m.offset("a")
  end

  def test_backreference_in_replacement
    assert_equal "[1]", "1".sub(/(?<a>1)|(?<a>2)/, '[\k<a>]')
    assert_equal "[2]", "12".gsub(/(?<a>1)(?<a>2)/, '[\k<a>]')
  end

  def test_both_groups_match
    m = /(?<a>1)(?<a>2)/.match("12")
    assert_equal "2", m[:a]
    assert_equal [1, 2], m.byteoffset(:a)
  end
end
