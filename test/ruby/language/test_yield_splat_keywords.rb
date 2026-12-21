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

  def accept_only_a a: 1
    a
  end

  def test_kwsplat_ignores_overridden_hash_keys_and_merge
    sub = Class.new(Hash) do
      def keys
        :not_an_array
      end

      def merge _other
        raise "should not dispatch Hash#merge"
      end
    end

    h = sub.new
    h["bad"] = 1

    err = assert_raise(ArgumentError) { accept_only_a(**h) }
    assert_equal 'unknown keyword: "bad"', err.message

    err = assert_raise(ArgumentError) { accept_only_a(a: 2, **h) }
    assert_equal 'unknown keyword: "bad"', err.message
  end
end
