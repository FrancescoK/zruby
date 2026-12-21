# frozen_string_literal: true

require_relative "../helper"

class TestYieldSplatKeywords < ZRuby::TestCase
  def yield_splat_with_kw ary
    yield(*ary, k: 3)
  end

  def test_yield_splat_with_keywords_does_not_mutate_array
    ary = [1, 2]
    got = yield_splat_with_kw(ary) { |*args| args }
    assert_equal [1, 2, { k: 3 }], got
    assert_equal [1, 2], ary

    frozen_ary = [1, 2].freeze
    got = yield_splat_with_kw(frozen_ary) { |*args| args }
    assert_equal [1, 2, { k: 3 }], got
  end
end
