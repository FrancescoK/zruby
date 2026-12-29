# frozen_string_literal: true

require_relative "../../helper"

# Each reader is one call site, called before and after a change. The numbered source
# keeps them apart: a site shared by many classes stops caching.
class TestMethodCache < ZRuby::TestCase
  def assert_sees_change receiver
    source = "-> { receiver.cached } # #{receiver.object_id}"
    read = eval(source)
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

  %i[include prepend].each do |mix|
    define_method :"test_redefining_through_nested_#{mix}s" do
      mod = mixin
      middle = Module.new { public_send(mix, mod) }
      outer = Module.new { public_send(mix, middle) }
      klass = Class.new { public_send(mix, outer) }
      assert_sees_change(Class.new(klass).new) { mod.define_method(:cached) { :new } }
    end

    define_method :"test_redefining_through_a_late_nested_#{mix}" do
      mod = mixin
      middle = Module.new
      outer = Module.new { include middle }
      klass = Class.new { include outer }
      middle.public_send(mix, mod)
      assert_sees_change(Class.new(klass).new) { mod.define_method(:cached) { :new } }
    end
  end

  def test_redefining_through_a_nested_extend
    mod = mixin
    middle = Module.new { include mod }
    assert_sees_change(Object.new.extend(middle)) { mod.define_method(:cached) { :new } }
  end

  def test_a_require_that_redefines_a_method
    Object.const_set(:Coverage, Module.new { def self.running? = :old })
    read = -> { Coverage.running? }
    3.times { assert_equal :old, read.call }
    require "coverage"
    assert_equal false, read.call
  end
end
