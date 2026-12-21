require_relative "../../helper"

class TestRegexpEquality < ZRuby::TestCase
  def test_separately_built_regexps
    a = Regexp.new("(.)")
    b = Regexp.new("(.)")
    assert_equal a, b
    assert a.eql?(b)
    assert_equal a.hash, b.hash
    assert_equal 1, { a => 1 }[b]
    refute_equal a, Regexp.new("(.)", Regexp::IGNORECASE)
    refute_equal a, Regexp.new("(..)")
    refute_equal Regexp.new("a", Regexp::FIXEDENCODING), Regexp.new("a".b, Regexp::FIXEDENCODING)
    assert_equal Regexp.new("a", Regexp::FIXEDENCODING), Regexp.new("a", Regexp::FIXEDENCODING)
  end
end
