require_relative "../helper"

class TestAliasLock < ZRuby::TestCase
  class Base
    def orig = :orig

    # @frozen
    alias fro orig

    # @final
    alias fin orig

    # @frozen
    # @final
    alias both orig
  end

  class Sub < Base
    def fro = :sub_fro
  end

  class CallFinTest
    def orig = :before

    # @final
    alias fin orig

    def call_fin = fin
  end

  # @final
  class FinalClass
    def orig = 1

    # @frozen
    alias fro orig
  end

  def assert_locked pattern, &blk
    err = assert_raise(RuntimeError, &blk)
    assert_match pattern, err.message
  end

  def test_frozen_alias_blocks_redefinition_but_allows_override
    assert_equal Base.instance_method(:orig), Base.instance_method(:fro)
    assert_equal :orig, Base.new.fro
    assert_equal :sub_fro, Sub.new.fro

    assert_locked("can't redefine frozen method") { Base.class_eval "def fro = :redef" }
    assert_locked("can't redefine frozen method") { Base.class_eval "alias fro orig" }
    assert_locked("can't redefine frozen method") { Base.class_eval "undef fro" }
    assert_locked("can't redefine frozen method") { Base.send(:remove_method, :fro) }

    cls = Class.new do
      def orig = 1

      # @frozen
      alias fro orig
    end
    cls.class_eval "def orig = 2"
    assert_equal 2, cls.new.orig
    assert_equal 1, cls.new.fro
  end

  def test_final_alias_blocks_redefinition_override_and_retroactive_lock
    assert_locked("can't redefine final method") { Base.class_eval "def fin = :redef" }
    assert_locked("can't override final method") { Sub.class_eval "def fin = :override" }
    assert_locked("can't override final method") { Sub.class_eval "alias fin orig" }
    assert_locked("can't override final method") { Sub.class_eval "def both = :override" }

    # Named class exercises `callfinal` / `bindFinal` on a `@final` alias.
    obj = CallFinTest.new
    assert_equal :before, obj.call_fin
    CallFinTest.class_eval "def orig = :after"
    assert_equal :after, obj.orig
    assert_equal :before, obj.call_fin

    parent = Class.new { def orig = 1 }
    child = Class.new(parent) { def fin = 2 }
    assert_locked("can't override final method") { parent.class_eval "# @final\nalias fin orig" }
    assert_equal 2, child.new.fin
  end

  def test_alias_contexts_and_inheritance
    # Untagged user alias does not inherit lock from original.
    cls = Class.new do
      # @final
      def fin = 1

      alias copy fin
    end
    cls.class_eval "def copy = 2"
    assert_equal 1, cls.new.fin
    assert_equal 2, cls.new.copy

    # `# @final` alias in a module blocks override in includers.
    mod = Module.new do
      def orig = :mod

      # @final
      alias fin orig
    end
    includer = Class.new { include mod }
    assert_equal :mod, includer.new.fin
    assert_locked("can't override final method") { includer.class_eval "def fin = :override" }

    # `# @frozen` alias inside a `# @final` class upgrades to final (cannot be redefined).
    assert_locked("can't redefine final method") { FinalClass.class_eval "def fro = 2" }

    # Alias inside `def`, with interpolated symbol, and on singleton class.
    dyn = Class.new do
      def orig = :ok

      def self.add_alias suffix
        # @frozen
        alias :"fro_#{suffix}" orig
      end

      class << self
        def s_orig = :sing

        # @final
        alias s_fin s_orig
      end
    end
    dyn.add_alias(:one)
    assert_equal :ok, dyn.new.fro_one
    assert_locked("can't redefine frozen method") { dyn.class_eval "def fro_one = :no" }
    assert_equal :sing, dyn.s_fin
    assert_locked("can't redefine final method") { dyn.singleton_class.class_eval "def s_fin = :no" }
  end

  def test_comment_parsing_edge_cases
    cls = Class.new do
      def orig
        1
      end # @frozen

      alias trailing_on_prev orig

      # @frozenness
      alias prefix_mismatch orig

      # @frozen because reason
      alias with_prose orig
    end

    cls.class_eval "def trailing_on_prev = 2"
    cls.class_eval "def prefix_mismatch = 3"
    assert_equal 2, cls.new.trailing_on_prev
    assert_equal 3, cls.new.prefix_mismatch
    assert_locked("can't redefine frozen method") { cls.class_eval "def with_prose = 4" }
  end

  def test_rational_and_complex_quo_are_frozen_aliases_of_div
    assert_equal Rational.instance_method(:/), Rational.instance_method(:quo)
    assert_equal Complex.instance_method(:/), Complex.instance_method(:quo)
    assert_locked("can't redefine frozen method Rational#quo") { Rational.class_eval "def quo(o) = 1" }
    assert_locked("can't redefine frozen method Complex#quo") { Complex.class_eval "def quo(o) = 1" }
  end
end
