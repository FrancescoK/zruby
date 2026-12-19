# frozen_string_literal: true

require_relative "../../helper"

class TestUnboundMethodBindCall < ZRuby::TestCase
  module M
    def run *args, &blk
      blk ? blk.call(*args) : :no_block
    end

    def opt_kw x: 1
      [self, x]
    end

    def req_kw x:
      [self, x]
    end

    def rest_kw *a, **kw
      [self, a, kw]
    end

    def fwd(...)
      M.instance_method(:rest_kw).bind_call(self, ...)
    end
  end

  class C
    include M
  end

  class Target
    def m *args, **kw, &blk
      [args, kw, blk&.call]
    end

    def required_kw x, y:
      [x, y]
    end
  end

  TARGET_M = Target.instance_method(:m)

  def test_passes_the_block
    assert_equal 3, M.instance_method(:run).bind_call(C.new, 1, 2) { |a, b| a + b }
  end

  def test_without_a_block
    assert_equal :no_block, M.instance_method(:run).bind_call(C.new)
  end

  def call_without_block &_
    M.instance_method(:run).bind_call(C.new)
  end

  def test_does_not_pass_the_callers_block
    assert_equal :no_block, call_without_block { :callers }
  end

  def test_passes_keywords_as_keywords
    assert_equal [[1], {x: 2}, nil], TARGET_M.bind_call(Target.new, 1, x: 2)
    kw = {x: 2}
    assert_equal [[1], {x: 2}, nil], TARGET_M.bind_call(Target.new, *[1], **kw)
    assert_equal [5, 6], Target.instance_method(:required_kw).bind_call(Target.new, 5, y: 6)
  end

  def test_keeps_a_positional_hash_positional
    assert_equal [[1, {x: 2}], {}, nil], TARGET_M.bind_call(Target.new, 1, {x: 2})
  end

  def test_through_send_and_method
    assert_equal [[1], {x: 2}, :s], TARGET_M.send(:bind_call, Target.new, 1, x: 2) { :s }
    assert_equal [[1], {x: 2}, nil], TARGET_M.method(:bind_call).call(Target.new, 1, x: 2)
  end

  def test_keyword_only_arguments_bind_hash_receiver
    itself = Kernel.instance_method(:itself)
    assert_equal({x: 1}, itself.bind_call(x: 1))
    h = {x: 1}
    res = itself.bind_call(**h)
    assert_equal({x: 1}, res)
    refute_same h, res
    assert_equal [:x, :y], Hash.instance_method(:keys).bind_call(x: 1, y: 2)
    assert_equal [:x], Hash.instance_method(:keys).bind_call(**h)
    assert_equal({x: 1}, itself.bind_call(*[], x: 1))
    assert_equal({x: 1}, itself.bind_call(*[], **h))
    assert_equal({x: 1}, itself.send(:bind_call, x: 1))
    assert_equal({x: 1}, itself.send(:bind_call, **h))
    assert_equal({a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8},
      itself.bind_call(a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8))

    assert_equal [{x: 2}, 1], M.instance_method(:opt_kw).bind_call(x: 2)
    assert_equal [{x: 2}, [], {}], M.instance_method(:rest_kw).bind_call(x: 2)
    assert_equal [{x: 2}, [], {}], M.instance_method(:fwd).bind_call(x: 2)
    assert_raise(ArgumentError) { M.instance_method(:req_kw).bind_call(x: 2) }
    assert_raise(TypeError) { Integer.instance_method(:+).bind_call(x: 1) }
  end

  def forward_bind_call(um, ...)
    um.bind_call(...)
  end

  def forward_send(obj, ...)
    obj.send(...)
  end

  def test_forwarded_arguments
    itself = Kernel.instance_method(:itself)
    empty = {}
    assert_equal [[1], {x: 2}, nil], forward_bind_call(TARGET_M, Target.new, 1, x: 2)
    assert_equal({x: 1}, forward_bind_call(itself, x: 1))
    assert_equal({x: 1}, forward_bind_call(itself, **{x: 1}))
    assert_raise(ArgumentError) { forward_bind_call(TARGET_M, **empty) }
    assert_raise(ArgumentError) { forward_bind_call(itself, **empty) }
    assert_raise(ArgumentError) { forward_send(Object.new, **empty) }
    assert_raise(TypeError) { forward_send(Object.new, x: :to_s) }
  end

  def test_errors
    e = assert_raise(ArgumentError) { TARGET_M.bind_call }
    assert_equal "wrong number of arguments (given 0, expected 1+)", e.message
    empty = {}
    assert_raise(ArgumentError) { TARGET_M.bind_call(**empty) }
    assert_raise(ArgumentError) { Kernel.instance_method(:itself).bind_call(**empty) }
    assert_raise(ArgumentError) { Kernel.instance_method(:itself).bind_call(*[], **empty) }
    e = assert_raise(TypeError) { TARGET_M.bind_call(1) }
    assert_match(/bind argument must be an instance of/, e.message)
    assert_raise(TypeError) { Object.new.send(x: :to_s) }
    assert_raise(ArgumentError) { Object.new.send(**empty) }
  end

  def test_kernel_warn_keeps_uplevel
    w = Kernel.instance_method(:warn)
    assert_warning(/test_bind_call\.rb:\d+: warning: here/) { w.bind_call(self, "here", uplevel: 0) }
  end
end
