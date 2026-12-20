# frozen_string_literal: true

require_relative "../helper"

class TestNoKeywords < ZRuby::TestCase
  def yield_with_empty_kwsplat arg
    yield(arg, **{})
  end

  def yield_with_kwsplat arg, kw
    yield(arg, **kw)
  end

  def test_yield_empty_kwsplat_to_no_keywords_block
    assert_equal 1, yield_with_empty_kwsplat(1) { |a, **nil| a }
    assert_equal({ a: 1 }, yield_with_empty_kwsplat({ a: 1 }) { |a, **nil| a })
    assert_raise(ArgumentError) { yield_with_kwsplat(1, { a: 1 }) { |a, **nil| a } }
  end
end
