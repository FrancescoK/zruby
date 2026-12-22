# frozen_string_literal: true

require_relative "../../helper"

class TestEnumerableFind < ZRuby::TestCase
  class Each
    include Enumerable

    def initialize *items
      @items = items
    end

    def each
      @items.each { |item| yield item }
    end
  end

  def test_ifnone_is_called_when_nothing_matches
    assert_equal :none, Each.new(1, 2).find(-> { :none }) { |x| x > 2 }
    assert_equal :none, Each.new.find(-> { :none }) { true }
    assert_equal :none, Each.new(1, 2).detect(-> { :none }) { |x| x > 2 }
    assert_equal :none, {a: 1}.find(-> { :none }) { false }
  end

  def test_ifnone_is_not_called_on_a_match
    ifnone = -> { raise "called ifnone" }
    assert_equal 2, Each.new(1, 2).find(ifnone) { |x| x > 1 }
    assert_nil Each.new(1, nil).find(ifnone) { |x| x.nil? }
  end

  def test_nil_ifnone
    assert_nil Each.new(1).find(nil) { false }
    assert_nil Each.new(1).find { false }
  end

  def test_ifnone_is_only_skipped_for_nil_itself
    nilish = Class.new do
      def nil? = true
      def call = :none
    end
    assert_equal :none, Each.new(1).find(nilish.new) { false }

    basic = Class.new(BasicObject) { def call = :none }
    assert_equal :none, Each.new(1).find(basic.new) { false }
  end

  def test_ifnone_without_call
    assert_raise(NoMethodError) { Each.new(1).find(:none) { false } }
  end

  def test_enumerator_keeps_ifnone
    assert_equal :none, Each.new(1).find(-> { :none }).each { false }
    assert Each.new(1).find.inspect.end_with?(":find>")
    assert Each.new(1).find(nil).inspect.end_with?(":find(nil)>")
  end
end
