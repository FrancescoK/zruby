# frozen_string_literal: true

require_relative "../../helper"

# Each reader is one call site, called before and after a change.
class TestConstantCache < ZRuby::TestCase
  class Root
    TOP = :top
  end

  module Mixin; end

  module WithConst
    FROM_MIXIN = :mixin
  end

  class Base < Root
    FROM_MIXIN = :base
  end

  class Child < Base
    def self.top = TOP
    def self.mixin = FROM_MIXIN
    def self.late = LATE
    def self.hidden = Base::HIDDEN
  end

  def warm
    2.times { yield }
    yield
  end

  def test_a_closer_constant_shadows_a_cached_one
    read = -> { Child.top }
    assert_equal :top, warm(&read)
    Base.const_set(:TOP, :base)
    assert_equal :base, read.call
    Child.const_set(:TOP, :child)
    assert_equal :child, read.call
    Child.send(:remove_const, :TOP)
    assert_equal :base, read.call
    Base.send(:remove_const, :TOP)
    assert_equal :top, read.call
  end

  def test_include_brings_in_a_closer_constant
    read = -> { Child.mixin }
    assert_equal :base, warm(&read)
    Child.include(Mixin)
    assert_equal :base, read.call
    Mixin.include(WithConst)
    assert_equal :mixin, read.call
  end

  def test_removing_a_cached_constant
    Base.const_set(:LATE, 1)
    assert_equal 1, warm { Child.late }
    Base.send(:remove_const, :LATE)
    assert_raise(NameError) { Child.late }
    Base.const_set(:LATE, 2)
    assert_equal 2, Child.late
  end

  def test_making_a_cached_constant_private
    Base.const_set(:HIDDEN, 1)
    assert_equal 1, warm { Child.hidden }
    Base.send(:private_constant, :HIDDEN)
    assert_raise(NameError) { Child.hidden }
  end

  def test_a_module_changed_after_its_includer_was_copied
    mod = Module.new
    mod.const_set(:COPIED, 1)
    original = Class.new { include mod }
    copy = original.dup
    read = -> { copy::COPIED }
    assert_equal 1, warm(&read)
    mod.send(:remove_const, :COPIED)
    mod.const_set(:COPIED, 2)
    assert_equal 2, read.call
  end
end
