# frozen_string_literal: true

require_relative "../../helper"

class TestBasicObject < ZRuby::TestCase
  class BOSub < BasicObject
    def self.has_kernel? = defined?(Kernel)
    def self.get_kernel = Kernel
    def self.get_basic_object = BasicObject
  end

  module OuterWithConst
    OUTER_VAL = :from_outer

    class NestedBO < BasicObject
      def self.outer_val = OUTER_VAL
      def self.has_kernel? = defined?(Kernel)
    end
  end

  class RecvParent
    C = :recv_parent
    @@cv = :recv_parent_cv
  end

  class Recv < RecvParent
    C = :recv
    @@cv = :recv_cv
  end

  module CallerOuter
    C = :caller_outer

    class Caller
      C = :caller
      @@cv = :caller_cv

      def self.eval_str obj, code
        obj.instance_eval code
      end

      def self.cvar_val
        @@cv
      end
    end

    class CallerNoCVar
      def self.eval_str obj, code
        obj.instance_eval code
      end
    end
  end

  class BasicCoerce < BasicObject
    def to_str = "40 + 2"
    def to_int = 17
  end

  def test_constants_isolation_and_self_reference
    assert_same BasicObject, BasicObject::BasicObject
    assert BasicObject.constants(false).include?(:BasicObject)
    assert_nil BOSub.has_kernel?
    assert_raise(NameError) { BOSub.get_kernel }
    assert_same BasicObject, BOSub.get_basic_object
    assert_equal :from_outer, OuterWithConst::NestedBO.outer_val
    assert_nil OuterWithConst::NestedBO.has_kernel?

    # Modules fall back to Object's ancestor chain (Kernel, BasicObject)
    mod_check = Module.new do
      def self.has_basic_object? = defined?(BasicObject)
      def self.has_kernel? = defined?(Kernel)
    end
    assert_equal "constant", mod_check.has_basic_object?
    assert_equal "constant", mod_check.has_kernel?
  end

  def test_singleton_method_hooks_accept_any_argument_in_strict_mode
    plain = Object.new
    assert_nil plain.send(:singleton_method_added, "not_a_symbol")
    assert_nil plain.send(:singleton_method_removed, 123)
    assert_nil plain.send(:singleton_method_undefined, nil)
  end

  def test_instance_eval_coercions_and_negative_lineno
    code_obj = Object.new
    def code_obj.to_str = "40 + 2"
    file_obj = Object.new
    def file_obj.to_str = "custom.rb"
    line_obj = Object.new
    def line_obj.to_int = 15

    assert_equal 42, BasicObject.new.instance_eval(code_obj)
    assert_equal 42, BasicObject.new.instance_eval(BasicCoerce.new)

    err = assert_raise(RuntimeError) { Object.new.instance_eval "raise", file_obj, line_obj }
    assert_equal ["custom.rb", "15"], err.backtrace.first.split(":")[0..1]

    err_bo_line = assert_raise(RuntimeError) { Object.new.instance_eval "raise", "bo.rb", BasicCoerce.new }
    assert_equal ["bo.rb", "17"], err_bo_line.backtrace.first.split(":")[0..1]

    err_neg = assert_raise(RuntimeError) { Object.new.instance_eval "\n\nraise\n", "neg.rb", -100 }
    assert_equal ["neg.rb", "-98"], err_neg.backtrace.first.split(":")[0..1]

    bad_str = Object.new
    def bad_str.to_str = :nope
    bad_int = Object.new
    def bad_int.to_int = :nope
    big_int = Object.new
    def big_int.to_int = 1 << 100

    assert_raise(TypeError) { Object.new.instance_eval bad_str }
    assert_raise(TypeError) { Object.new.instance_eval "1", bad_str }
    assert_raise(TypeError) { Object.new.instance_eval "1", "f", bad_int }
    assert_raise(RangeError) { Object.new.instance_eval "1", "f", big_int }
    assert_raise(RangeError) { Object.new.instance_eval "1", "f", -(1 << 40) }
    assert_raise(TypeError) { Object.new.instance_eval "1", "f", nil }
    assert_raise(TypeError) { Object.new.instance_eval BasicObject.new }
    assert_raise(TypeError) { Object.new.instance_eval "1", BasicObject.new }
    assert_raise(TypeError) { Object.new.instance_eval "1", "f", BasicObject.new }
    assert_equal 1, Object.new.instance_eval("1", nil)
  end

  def test_instance_eval_constants_cvars_and_singleton_restrictions
    # Lazy singleton class: receiver class beats caller before singleton exists,
    # while materialized singleton class is searched before caller.
    r1 = Recv.new
    assert_equal :recv, CallerOuter::Caller.eval_str(r1, "C")

    r2 = Recv.new
    r2.singleton_class.const_set :C, :sclass
    assert_equal :sclass, CallerOuter::Caller.eval_str(r2, "C")

    # Class/constant/method definition under string instance_eval lands on receiver's
    # singleton class and preserves lazy_singleton/is_instance_eval on the method body.
    o = Object.new
    assert_equal [Object, TestBasicObject], o.instance_eval("Module.nesting")
    o.instance_eval "X = 99; class Inner; end; def read_x = X"
    assert o.singleton_class.const_defined?(:X, false)
    assert o.singleton_class.const_defined?(:Inner, false)
    assert_equal 99, o.read_x
    assert_equal [o.singleton_class, TestBasicObject], o.instance_eval("Module.nesting")
    refute Object.const_defined?(:X, false)

    # Module instance_eval keeps lazy singleton until definition and does not leak
    # private visibility onto Module itself.
    m = Module.new
    assert_equal [Module, TestBasicObject], m.instance_eval("Module.nesting")
    m.instance_eval "M_CONST = 7"
    assert m.singleton_class.const_defined?(:M_CONST, false)
    refute m.const_defined?(:M_CONST, false)
    refute Module.const_defined?(:M_CONST, false)

    # define_method on receiver's class inside lazy_singleton instance_eval("private; ...")
    # must stay public (scope is open on receiver's singleton class, not receiver's class).
    host = Class.new(Module)
    inst = host.new
    inst.instance_eval "private; self.class.define_method(:pub_check) { :ok }"
    assert host.public_method_defined?(:pub_check)

    # Class variables in string instance_eval (and methods defined inside it) use caller scope
    r_cv = Recv.new
    assert_equal :caller_cv, CallerOuter::Caller.eval_str(r_cv, "@@cv")
    CallerOuter::Caller.eval_str r_cv, "def read_cv = @@cv"
    assert_equal :caller_cv, r_cv.read_cv
    assert_equal :caller_cv, CallerOuter::Caller.cvar_val
    assert_raise(NameError) { CallerOuter::CallerNoCVar.eval_str Recv.new, "@@cv" }

    # Boxed numerics (bignum, float) and immediates raise TypeError on singleton definition
    assert_raise(TypeError) { (1 << 64).instance_eval { def foo = 1 } }
    assert_raise(TypeError) { (1 << 64).instance_exec { def foo = 1 } }
    assert_raise(TypeError) { 1.0.instance_eval { def foo = 1 } }
    assert_raise(TypeError) { 1.instance_eval "class Nope; end" }

    # FrozenError includes value for Integer and Symbol (including long symbols)
    err_int = assert_raise(FrozenError) { 1.instance_eval { @a = 1 } }
    assert_equal "can't modify frozen Integer: 1", err_int.message
    err_sym = assert_raise(FrozenError) { :sym.instance_eval { @a = 1 } }
    assert_equal "can't modify frozen Symbol: :sym", err_sym.message
    long_sym = ("a" * 300).to_sym
    err_long_sym = assert_raise(FrozenError) { long_sym.instance_eval { @a = 1 } }
    assert_equal "can't modify frozen Symbol: :#{"a" * 300}", err_long_sym.message
  end
end
