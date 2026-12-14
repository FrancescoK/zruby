require_relative "../../helper"

class TestExecKeywords < ZRuby::TestCase
  class SubProc < Proc
    def call *args, **kwargs
      :overridden
    end
  end

  def test_instance_exec_keywords
    obj = Object.new
    assert_equal({ a: 1 }, obj.instance_exec(a: 1) { |**kw| kw })
    assert_equal 1, obj.instance_exec(a: 1) { |a:| a }
    assert_equal 1, obj.instance_exec(a: 1) { |a: 0| a }
    assert_equal 0, obj.instance_exec { |a: 0| a }
    assert_equal 0, obj.instance_exec(1) { |a: 0| a }
    assert_equal [1, [2], 3, 20, { c: 4 }],
      obj.instance_exec(1, 2, a: 3, c: 4) { |x, *r, a:, b: 20, **kw| [x, r, a, b, kw] }
  end

  def test_module_and_class_exec_keywords
    mod = Module.new
    assert_equal({ a: 1 }, mod.module_exec(a: 1) { |**kw| kw })
    assert_equal 1, mod.module_exec(a: 1) { |a:| a }
    assert_equal 1, mod.module_exec(a: 1) { |a: 0| a }
    assert_equal 1, mod.module_exec(**{ a: 1 }) { |a:| a }
    mod.module_exec(a: 42) do |a:|
      define_method(:val) { a }
      def plain_method
        :ok
      end
    end
    cls = Class.new { include mod }
    assert_equal 42, cls.new.val
    assert_equal :ok, cls.new.plain_method

    c = Class.new
    assert_equal({ a: 1 }, c.class_exec(a: 1) { |**kw| kw })
    assert_equal 1, c.class_exec(a: 1) { |a:| a }
    assert_equal 1, c.class_exec(a: 1) { |a: 0| a }
    assert_equal 1, c.class_exec(**{ a: 1 }) { |a:| a }
    c.class_exec(a: 99) do |a:|
      define_method(:cls_val) { a }
    end
    assert_equal 99, c.new.cls_val
  end

  def test_basic_object_instance_exec_keywords
    bo = BasicObject.new
    res = bo.instance_exec(a: 7) { |a:| [self, a] }
    assert_same bo, res[0]
    assert_equal 7, res[1]
  end

  def test_positional_hash_vs_keyword_separation
    obj = Object.new
    kw = {}
    h = { a: 1 }
    h2 = { "a" => 1 }
    h3 = { "a" => 1, a: 1 }

    assert_equal({}, obj.instance_exec(h) { |**k| k })
    assert_raise(ArgumentError) { obj.instance_exec(h) { |a:| a } }
    assert_equal [h, 2], obj.instance_exec(h, a: 2) { |pos, a:| [pos, a] }

    assert_equal [{}], obj.instance_exec({}) { |*a| a }
    assert_equal [], obj.instance_exec(**{}) { |*a| a }
    assert_equal [], obj.instance_exec(**kw) { |*a| a }
    assert_equal [h], obj.instance_exec(**h) { |*a| a }
    assert_equal [h], obj.instance_exec(a: 1) { |*a| a }
    assert_equal [h2], obj.instance_exec(**h2) { |*a| a }
    assert_equal [h3], obj.instance_exec(**h3) { |*a| a }
    h_sym = { b: 2 }
    assert_equal [{ a: 1, b: 2 }], obj.instance_exec(a: 1, **h_sym) { |*a| a }
    assert_equal h2, obj.instance_exec("a" => 1) { |**k| k }
    assert_equal({ a: 1, b: 2 }, obj.instance_exec(a: 1, **h_sym) { |**k| k })
    assert_equal h, obj.instance_exec(a: 1) { |x| x }
    assert_equal [h, nil], obj.instance_exec(a: 1) { |x, y| [x, y] }
  end

  def test_keyword_errors
    obj = Object.new
    assert_raise(ArgumentError) { obj.instance_exec { |a:| a } }
    assert_raise(ArgumentError) { obj.instance_exec(1) { |a:| a } }
    assert_raise(ArgumentError) { obj.instance_exec(b: 1) { |a: 0| a } }
    assert_raise(LocalJumpError) { obj.instance_exec(a: 1) }
    assert_raise(LocalJumpError) { Module.new.module_exec(a: 1) }
    assert_raise(LocalJumpError) { Class.new.class_exec(a: 1) }
  end

  def test_autosplat_with_and_without_keywords
    obj = Object.new
    assert_equal [[1, 2]], obj.instance_exec([1, 2]) { |*a| a }
    assert_equal [[1, 2]], obj.instance_exec([1, 2], **{}) { |*a| a }
    assert_equal [1, 2], obj.instance_exec([1, 2]) { |a, b| [a, b] }
    assert_equal [1, 2], obj.instance_exec([1, 2], **{}) { |a, b| [a, b] }
    assert_equal [1, [2]], obj.instance_exec([1, 2]) { |a, *b| [a, b] }
    assert_equal [1, [2]], obj.instance_exec([1, 2], **{}) { |a, *b| [a, b] }
    assert_equal [1, 2, 3], obj.instance_exec([1, 2]) { |a, b, k: 3| [a, b, k] }
    assert_equal [[1, 2], nil, 3], obj.instance_exec([1, 2], k: 3) { |a, b, k:| [a, b, k] }
  end

  def test_lambdas_and_method_to_proc
    obj = Object.new
    kw = {}
    h = { a: 1 }
    h2 = { "a" => 1 }
    h3 = { "a" => 1, a: 1 }

    m = -> { nil }
    assert_nil obj.instance_exec(**{}, &m)
    assert_nil obj.instance_exec(**kw, &m)
    assert_raise(ArgumentError) { obj.instance_exec(**h, &m) }
    assert_raise(ArgumentError) { obj.instance_exec(a: 1, &m) }

    m = ->(arg) { arg }
    assert_raise(ArgumentError) { obj.instance_exec(**{}, &m) }
    assert_equal kw, obj.instance_exec(kw, **kw, &m)
    assert_equal h, obj.instance_exec(a: 1, &m)
    assert_equal h3, obj.instance_exec(**h3, &m)

    m = ->(**args) { args }
    assert_equal kw, obj.instance_exec(**{}, &m)
    assert_equal h, obj.instance_exec(a: 1, &m)
    assert_equal h3, obj.instance_exec(**h3, &m)
    assert_raise(ArgumentError) { obj.instance_exec(h, &m) }

    m = ->(arg = 1, **args) { [arg, args] }
    assert_equal [1, kw], obj.instance_exec(**{}, &m)
    assert_equal [1, h], obj.instance_exec(a: 1, &m)
    assert_equal [h, kw], obj.instance_exec(h, &m)

    def obj.target arg = 1, **args
      [arg, args]
    end
    meth = obj.method(:target)
    assert_equal [1, kw], obj.instance_exec(**{}, &meth)
    assert_equal [1, h], obj.instance_exec(a: 1, &meth)
    assert_equal [h, kw], obj.instance_exec(h, &meth)
  end

  def test_control_flow_and_block_semantics
    obj = Object.new
    assert_equal 11, obj.instance_exec(a: 1) { |a:| break a + 10 }
    assert_equal 6, obj.instance_exec(a: 1) { |a:| next a + 5; :nope }
    assert_equal 11, obj.instance_exec(a: 1, &->(a:) { break a + 10 })

    helper = Class.new do
      def with_yield
        Object.new.instance_exec(a: 1) { |a:, &b| [a, b, yield(a)] }
      end

      def with_lambda_return
        l = ->(a:) { return a + 10; :nope }
        [Object.new.instance_exec(a: 1, &l), :after]
      end

      def with_proc_return
        p = proc { |a:| return a + 10; :nope }
        Object.new.instance_exec(a: 1, &p)
        :nope
      end
    end.new

    assert_equal [1, nil, 2], helper.with_yield { |x| x * 2 }
    assert_equal [11, :after], helper.with_lambda_return
    assert_equal 11, helper.with_proc_return
  end

  def test_proc_call_is_frozen
    assert_raise(RuntimeError) { Proc.define_method(:call) { :nope } }
    assert_raise(RuntimeError) { Proc.prepend(Module.new { def call; :nope; end }) }
  end

  def test_proc_subclass_call_not_dispatched
    p = SubProc.new { |a:| a }
    assert_equal 1, Object.new.instance_exec(a: 1, &p)
    assert_equal 1, Module.new.module_exec(a: 1, &p)
    assert_equal 1, Class.new.class_exec(a: 1, &p)
  end

  def test_wide_args_with_keywords
    args = (1..20).to_a
    res = Object.new.instance_exec(*args, a: 99) { |*r, a:| [r.size, r.first, r.last, a] }
    assert_equal [20, 1, 20, 99], res
  end

  def test_eval_with_keyword_blocks
    assert_equal 1, Object.new.instance_eval { |a: 1| a }
    assert_equal({}, Object.new.instance_eval { |**kw| kw })
    assert_raise(ArgumentError) { Object.new.instance_eval { |a:| a } }
    assert_raise(ArgumentError) { Object.new.instance_eval(&->(a: 1) { a }) }
    assert_equal [1, 2, 3], [1, 2].instance_eval { |a, b, k: 3| [a, b, k] }

    assert_equal 1, Module.new.module_eval { |a: 1| a }
    assert_equal 1, Class.new.class_eval { |a: 1| a }
  end

  def test_ractor_new_with_keyword_block
    assert_equal 0, Ractor.new(1) { |a: 0| a }.value
    assert_equal [1, 0], Ractor.new(1) { |x, a: 0| [x, a] }.value
    assert_raise(Ractor::RemoteError) { Ractor.new(1, &->(a: 0) { a }).value }
  end

  def test_proc_call_with_argument_forwarding
    helper = Class.new do
      def fwd p, ...
        p.call(...)
      end
    end.new

    assert_equal 1, helper.fwd(proc { |a:| a }, a: 1)
    assert_equal({ a: 1 }, helper.fwd(proc { |**kw| kw }, a: 1))
    assert_equal [1, 2], helper.fwd(proc { |x, a:| [x, a] }, 1, a: 2)
  end
end
