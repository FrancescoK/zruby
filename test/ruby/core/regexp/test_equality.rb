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

  def test_rindex_historical_binary_warns_once
    warnings = []
    capturing = true
    mod = Module.new do
      define_method(:warn) do |msg, **kw|
        if capturing
          warnings << msg
        else
          super(msg, **kw)
        end
      end
    end
    Warning.singleton_class.prepend(mod)
    begin
      assert_nil ("é" * 10).rindex(/x/n)
    ensure
      capturing = false
    end
    assert_equal 1, warnings.length
  end
end
