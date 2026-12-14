require_relative "../../helper"

class TestStringMatch < ZRuby::TestCase
  def test_match_coerces_pattern_via_respond_to_and_method_missing
    obj = Object.new
    def obj.respond_to? name, *rest
      name == :to_str
    end
    def obj.method_missing name, *rest
      name == :to_str ? "." : super
    end

    m = "hello".match(obj)
    assert_equal "h", m[0]
  end

  def test_match_dispatches_to_regexp_subclass_match
    calls = []
    sub = Class.new(Regexp) do
      define_method(:match) do |*args|
        calls << [:match, *args]
        super(*args)
      end
    end

    re = sub.new(".")
    m = "hello".match(re)
    assert_equal "h", m[0]
    assert_equal [[:match, "hello"]], calls

    res = "hello".match(re, 2) { |md| md[0].upcase }
    assert_equal "L", res
    assert_equal [[:match, "hello"], [:match, "hello", 2]], calls
  end

  def test_match_with_block_yields_once
    calls = []
    res = "abc".match(/./) do |m|
      calls << m
      [:got, m[0]]
    end
    assert_equal 1, calls.length
    assert_instance_of MatchData, calls[0]
    assert_equal [:got, "a"], res
  end
end
