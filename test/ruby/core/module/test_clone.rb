require_relative "../../helper"
require "singleton"

class TestModuleClone < ZRuby::TestCase
  module Ext
    def ext_method
      :ext
    end
  end

  module Prep
    def ext_method
      [:prep, super]
    end
  end

  module Included
    def inc_method
      :inc
    end
  end

  module RefinedHost
  end

  class Base
    def self.base_class_method
      :base
    end
  end

  class Sub < Base
    include Included
    extend Ext
    singleton_class.prepend Prep

    class << self
      SC_CONST = 42
      @sc_ivar = :hello
    end

    def self.sub_class_method
      :sub
    end
  end

  class MyMod < Module
    def mod_helper
      :helper
    end

    def initialize_clone(_orig, **kwargs)
      @custom_clone = kwargs
    end

    def initialize_dup(_orig)
      @custom_dup = true
    end
  end

  def test_class_clone_preserves_metaclass_hierarchy_and_members
    assert_equal Kernel, Module.instance_method(:initialize_copy).owner
    assert_equal Kernel, Class.instance_method(:initialize_copy).owner

    klone = Sub.clone
    assert_equal Class, klone.class
    assert_equal Base, klone.superclass
    assert_equal :base, klone.base_class_method
    assert_equal :sub, klone.sub_class_method
    assert_equal [:prep, :ext], klone.ext_method
    assert_equal :inc, klone.new.inc_method
    assert_equal 42, klone.singleton_class.const_get(:SC_CONST, false)
    assert_equal :hello, klone.singleton_class.instance_variable_get(:@sc_ivar)

    duped = Sub.dup
    assert_equal Class, duped.class
    assert_equal Base, duped.superclass
    assert_equal :base, duped.base_class_method
    assert_equal :sub, duped.sub_class_method
    assert_equal [:prep, :ext], duped.ext_method
    assert_equal 42, duped.singleton_class.const_get(:SC_CONST, false)
    assert_equal :hello, duped.singleton_class.instance_variable_get(:@sc_ivar)
  end

  def test_module_subclass_refinement_and_initialize_clone_hooks
    mod = Module.new
    def mod.hello
      :world
    end

    cloned = mod.clone
    duped = mod.dup
    assert_equal Module, cloned.class
    assert_equal Module, duped.class
    assert_equal :world, cloned.hello
    assert_equal :world, duped.hello

    sub_mod = MyMod.new do
      def im
        :im
      end
    end
    sub_mod.const_set(:K, 99)
    def sub_mod.ping
      :pong
    end
    assert_equal MyMod, sub_mod.class
    assert_equal :helper, sub_mod.mod_helper

    sub_clone = sub_mod.clone
    assert_equal MyMod, sub_clone.class
    assert_equal({}, sub_clone.instance_variable_get(:@custom_clone))
    assert_equal :helper, sub_clone.mod_helper
    assert_equal :pong, sub_clone.ping
    assert_equal [:im], sub_clone.instance_methods(false)
    assert_equal 99, sub_clone.const_get(:K, false)

    assert_equal({}, sub_mod.clone(freeze: nil).instance_variable_get(:@custom_clone))
    assert_equal({freeze: true}, sub_mod.clone(freeze: true).instance_variable_get(:@custom_clone))
    assert_equal({freeze: false}, sub_mod.clone(freeze: false).instance_variable_get(:@custom_clone))

    sub_dup = sub_mod.dup
    assert_equal MyMod, sub_dup.class
    assert_equal true, sub_dup.instance_variable_get(:@custom_dup)
    assert_equal :pong, sub_dup.ping
    assert_equal [:im], sub_dup.instance_methods(false)
    assert_equal 99, sub_dup.const_get(:K, false)

    # Mutations to singleton_class before super in initialize_clone must survive
    # (and making singleton_class complex must not crash).
    hooked = Class.new(Base) do
      class << self
        @kept = :ok
      end

      def self.initialize_clone(orig, **kwargs)
        singleton_class.instance_variable_set(:@tmp, 1)
        singleton_class.remove_instance_variable(:@tmp)
        def self.added_before_super
          :before
        end
        super
      end
    end
    hooked_clone = hooked.clone
    assert_equal :before, hooked_clone.added_before_super
    assert_equal :ok, hooked_clone.singleton_class.instance_variable_get(:@kept)

    ref = nil
    Module.new do
      refine(Object) do
        ref = self
      end
    end
    assert_equal Refinement, ref.singleton_class.superclass
    assert_equal Refinement, ref.class
  end

  def test_freeze_object_singleton_ivars_and_errors
    frozen_cls = Class.new(Base)
    sc_before = frozen_cls.singleton_class
    frozen_cls.freeze
    assert sc_before.frozen?

    c_default = frozen_cls.clone
    assert c_default.frozen?
    assert c_default.singleton_class.frozen?

    c_unfrozen = frozen_cls.clone(freeze: false)
    refute c_unfrozen.frozen?
    refute c_unfrozen.singleton_class.frozen?
    assert_equal :base, c_unfrozen.base_class_method

    c_dup = frozen_cls.dup
    refute c_dup.frozen?
    refute c_dup.singleton_class.frozen?

    c_forced = Sub.clone(freeze: true)
    assert c_forced.frozen?
    assert c_forced.singleton_class.frozen?

    fake_true = Object.new
    def fake_true.==(other)
      true.equal?(other)
    end
    assert_raise(ArgumentError) { Sub.clone(freeze: :bad) }
    assert_raise(ArgumentError) { Sub.clone(freeze: fake_true) }
    assert_raise(TypeError) { BasicObject.clone }
    assert_raise(TypeError) { BasicObject.dup }
    assert_raise(TypeError) { Sub.singleton_class.clone }
    assert_raise(TypeError) { Sub.singleton_class.dup }

    obj = Object.new
    obj.singleton_class.instance_variable_set(:@a, 1)
    obj.singleton_class.instance_variable_set(:@b, 2)
    obj.singleton_class.remove_instance_variable(:@a)
    obj_clone = obj.clone
    assert_equal 2, obj_clone.singleton_class.instance_variable_get(:@b)
    refute obj_clone.singleton_class.instance_variable_defined?(:@a)
  end

  def test_refinement_dup_and_clone_preserve_target_and_defined_at
    ref = RefinedHost.module_eval do
      refine Integer do
        def custom_op other
          :refined
        end
      end
    end

    duped = ref.dup
    cloned = ref.clone
    expected = "#<refinement:Integer@#{RefinedHost.inspect}>"

    assert_equal Refinement, duped.class
    assert_equal Integer, duped.target
    assert_equal expected, duped.inspect
    assert_equal expected, duped.to_s
    assert_equal "{k: #{expected}}", "#{{k: duped}}"

    assert_equal Refinement, cloned.class
    assert_equal Integer, cloned.target
    assert_equal expected, cloned.inspect
    assert_equal expected, cloned.to_s

    anon_ref = Module.new.module_eval do
      refine Integer do
        def custom_op other
          :refined
        end
      end
    end
    anon_pattern = /\A#<refinement:Integer@#<Module:0x[0-9a-f]+>>\z/
    assert_match anon_pattern, anon_ref.dup.inspect
    assert_match anon_pattern, anon_ref.clone.inspect
  end

end
