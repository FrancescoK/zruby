require_relative "../helper"

class TestTypeCheckLocks < ZRuby::TestCase
  FOLDED = [Integer, Float, Symbol, NilClass, TrueClass, FalseClass, String, Array, Hash]

  class Poser
    def is_a? klass
      klass == ::Integer || super
    end
    alias kind_of? is_a?
  end

  class Str < String
    def is_a?(klass) = false
    def self.===(other) = true
  end

  class Eraser
    instance_methods.each { |m| undef_method m if %i[is_a? kind_of? ===].include?(m) }
    def method_missing(name, *) = name
    def respond_to_missing?(*) = true
  end

  def assert_locked
    yield
  rescue RuntimeError => e
    assert_match(/can't (shadow|redefine)/, e.message)
  else
    flunk "Expected the definition to raise"
  end

  def test_is_a_override_is_called
    assert_equal true, Poser.new.is_a?(::Integer)
    assert_equal true, Poser.new.kind_of?(::Integer)
    assert_equal false, Poser.new.is_a?(::String)
    assert_equal false, Str.new("a").is_a?(::String)
    assert_equal :is_a?, Eraser.new.is_a?(::String)
  end

  def test_core_class_test_ignores_the_override
    assert_equal false, ::Integer === Poser.new
    assert_equal true, ::String === Str.new("a")
  end

  def test_other_classes_can_define_case_equality
    assert_equal true, Str === 1
    klass = Class.new { def self.===(other) = other == 1 }
    assert_equal true, klass === 1
    old = Time.method(:===).unbind
    Time.define_singleton_method(:===) { |o| o == :fake || old.bind_call(self, o) }
    assert_equal true, Time === :fake
    assert_equal true, Time === Time.now
  end

  def test_folded_classes_keep_case_equality
    mod = Module.new { def ===(other) = true }
    FOLDED.each do |klass|
      assert_locked { klass.define_singleton_method(:===) { |o| true } }
      assert_locked { klass.extend mod }
      assert_locked { klass.singleton_class.prepend mod }
      assert_locked { klass.singleton_class.undef_method :=== }
      assert_locked { klass.singleton_class.alias_method :===, :equal? }
    end
  end

  def test_case_equality_cannot_be_shadowed_above_the_folded_classes
    [Object, Numeric, BasicObject].each { |k| assert_locked { k.define_singleton_method(:===) { |o| true } } }
    [Class, Module].each { |k| assert_locked { k.define_method(:===) { |o| true } } }
    assert_locked { Class.include Module.new { def ===(other) = true } }
  end

  def test_core_classes_keep_is_a
    [*FOLDED, Object, Kernel, Comparable].each do |klass|
      assert_locked { klass.define_method(:is_a?) { |o| true } }
      assert_locked { klass.define_method(:kind_of?) { |o| true } }
    end
  end
end
