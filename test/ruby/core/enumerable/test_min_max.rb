# frozen_string_literal: true

require_relative "../../helper"

class TestEnumerableMinMax < ZRuby::TestCase
  class Each
    include Enumerable

    def initialize *items
      @items = items
    end

    def each
      @items.each { |item| yield item }
    end
  end

  class Pairs
    include Enumerable

    def each
      yield 3, 1
      yield 1, 2
      yield 2, 3
    end
  end

  def test_min_n
    assert_equal [1, 2], Each.new(3, 1, 2).min(2)
    assert_equal [1, 2, 3], Each.new(3, 1, 2).min(5)
    assert_equal [], Each.new(3, 1, 2).min(0)
    assert_equal [], Each.new.min(2)
    assert_equal ["a", "bb"], Each.new("ccc", "a", "bb").min(2) { |a, b| a.size <=> b.size }
  end

  def test_max_n
    assert_equal [3, 2], Each.new(3, 1, 2).max(2)
    assert_equal [3, 2, 1], Each.new(3, 1, 2).max(5)
    assert_equal [], Each.new(3, 1, 2).max(0)
    assert_equal [], Each.new.max(2)
    assert_equal ["ccc", "bb"], Each.new("ccc", "a", "bb").max(2) { |a, b| a.size <=> b.size }
  end

  def test_n_on_builtin_collections
    assert_equal [1, 2], [3, 1, 2].min(2)
    assert_equal [3, 2], [3, 1, 2].max(2)
    assert_equal [[:a, 2]], {b: 1, a: 2}.min(1)
    assert_equal [[:b, 1]], {b: 1, a: 2}.max(1)
  end

  def test_n_gathers_multiple_yields
    assert_equal [[1, 2], [2, 3]], Pairs.new.min(2)
    assert_equal [[3, 1], [2, 3]], Pairs.new.max(2)
  end

  def test_n_ignores_an_overridden_sort
    [Class.new(Each), Class.new(Array)].each do |klass|
      klass.define_method(:sort) { |*| raise "called sort" }
      items = klass < Array ? klass[3, 1, 2] : klass.new(3, 1, 2)
      assert_equal [1, 2], items.min(2)
      assert_equal [3, 2], items.max(2)
      assert_equal [3, 2], items.min(2) { |a, b| b <=> a }
      assert_equal [1, 2], items.max(2) { |a, b| b <=> a }
    end
  end

  def test_min_by_and_max_by_n_ignore_an_overridden_sort_by
    [Class.new(Each), Class.new(Array)].each do |klass|
      klass.define_method(:sort_by) { |*| raise "called sort_by" }
      items = klass < Array ? klass[3, 1, 2] : klass.new(3, 1, 2)
      assert_equal [1, 2], items.min_by(2) { |x| x }
      assert_equal [3, 2], items.max_by(2) { |x| x }
    end
  end

  def test_n_is_converted_and_checked
    assert_equal [1, 2], Each.new(3, 1, 2).min(2.9)
    assert_equal "negative size (-1)", assert_raise(ArgumentError) { Each.new(1).min(-1) }.message
    assert_equal "negative size (-1)", assert_raise(ArgumentError) { Each.new(1).max(-1) }.message
    assert_raise(TypeError) { Each.new(1).min("1") }
    assert_raise(ArgumentError) { Each.new(1, "a").max(1) }
  end

  def test_minmax_by
    assert_equal ["a", "ccc"], Each.new("bb", "ccc", "a").minmax_by(&:size)
    assert_equal [3, 1], [3, 1, 2].minmax_by { |x| -x }
    assert_equal [nil, nil], Each.new.minmax_by { |x| x }
    assert_equal [[1, 2], [3, 1]], Pairs.new.minmax_by { |a| a.first }
  end

  def test_minmax_by_keeps_the_first_of_a_tie
    assert_equal ["aa", "aa"], Each.new("aa", "bb").minmax_by(&:size)
  end

  def test_minmax_by_calls_the_block_once_per_item
    seen = []
    Each.new(2, 3, 1).minmax_by { |x| seen << x; x }
    assert_equal [2, 3, 1], seen
  end

  def test_minmax_by_without_a_block
    enum = [3, 1, 2].minmax_by
    assert_equal 3, enum.size
    assert_equal [3, 1], enum.each { |x| -x }
  end

  def test_minmax_by_incomparable_keys
    assert_raise(ArgumentError) { Each.new(1, "a").minmax_by { |x| x } }
  end
end
