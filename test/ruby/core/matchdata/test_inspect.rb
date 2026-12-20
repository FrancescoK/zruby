require_relative "../../helper"

class TestMatchDataInspect < ZRuby::TestCase
  def test_inspect
    assert_equal '#<MatchData "xy" a:"x" b:"y">', /(?<a>.)(?<b>.)/.match("xy").inspect
    assert_equal '#<MatchData "x" 1:"x" 2:nil>', /(.)(.)?/.match("x").inspect
  end

  def test_equal_and_hash
    m = /(.)/.match("xy")
    n = /(.)/.match("xy")
    assert_equal m, n
    assert m.eql?(n)
    assert_equal m.hash, n.hash
    refute_equal m, /(.)/.match("ay")
    refute_equal m, /(.)/i.match("xy")
  end
end
