# frozen_string_literal: true

require_relative "../../helper"

# Each reader is one call site, called before and after a change.
class TestMethodCache < ZRuby::TestCase
  def assert_sees_change receiver
    read = -> { receiver.cached }
    3.times { assert_equal :old, read.call }
    yield
    assert_equal :new, read.call
  end

  def mixin
    Module.new { def cached = :old }
  end

  %i[dup clone].each do |copy|
    define_method :"test_redefining_a_method_included_before_#{copy}" do
      mod = mixin
      klass = Class.new { include mod }.public_send(copy)
      assert_sees_change(klass.new) { mod.define_method(:cached) { :new } }
    end
  end

  def test_redefining_through_a_module_copy
    mod = mixin
    outer = Module.new { include mod }.dup
    klass = Class.new { include outer }
    assert_sees_change(klass.new) { mod.define_method(:cached) { :new } }
  end

  def test_redefining_a_method_below_a_prepend
    mod = mixin
    klass = Class.new do
      include mod
      prepend Module.new
    end.dup
    assert_sees_change(klass.new) { mod.define_method(:cached) { :new } }
  end

  def test_prepending_to_a_module_included_before_dup
    mod = mixin
    klass = Class.new { include mod }.dup
    assert_sees_change(klass.new) do
      mod.prepend(Module.new { def cached = :new })
    end
  end

  def test_an_include_into_a_shared_module_reaches_both_classes
    mod = Module.new
    original = Class.new { include mod }
    copy = original.dup
    mod.include(mixin)
    assert_equal [:old, :old], [original.new.cached, copy.new.cached]
    assert_equal original.ancestors.drop(1), copy.ancestors.drop(1)
  end
end
