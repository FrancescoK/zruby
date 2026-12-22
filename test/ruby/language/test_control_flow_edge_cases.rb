# frozen_string_literal: true

require_relative "../helper"

class TestControlFlowEdgeCases < ZRuby::TestCase
  class ForwardBase
    def call_with *args, **kw
      [args, kw]
    end
  end

  class ForwardSub < ForwardBase
    def record *args, **kw
      @recorded = [args, kw]
    end

    def call_with ...
      record(...)
      res = nil
      for _i in [1]
        res = super
      end
      [@recorded, res]
    end
  end

  def test_while_false_with_redo
    assert_nil(while false do redo end)
  end

  def test_flip_flop_with_modifier_rescue
    assert_nil(while ()..((:<) rescue n); end)

    out = []
    (1..4).each do |i|
      out << i if (i == 2)..((i == 3) rescue false)
    end
    assert_equal [2, 3], out

    rescued = begin
      raise
    rescue
      acc = []
      (1..4).each { |i| acc << i if (i == 2)..(i == 3) }
      acc
    end
    assert_equal [2, 3], rescued

    looped = []
    i = 0
    while (i += 1) <= 4
      (raise rescue nil)
      looped << i if (i == 2)..(i == 3)
    end
    assert_equal [2, 3], looped
  end

  def test_begin_while_with_break_and_rescue
    res = begin
      break :b if false
      (raise rescue :r)
    end while false
    assert_nil res
  end

  def test_interpolation_with_multiple_jumps
    ret = -> do
      [1, <<_H]
 #{return :first}(#{return :second})
_H
    end
    assert_equal :first, ret.call

    tried = false
    val = begin
      raise unless tried
      :ok
    rescue
      tried = true
      "#{retry}(#{retry})"
    end
    assert_equal :ok, val
  end

  def test_forwarding_super_inside_for_loop
    assert_equal [[[1, 2], { k: 3 }], [[1, 2], { k: 3 }]], ForwardSub.new.call_with(1, 2, k: 3)
  end

  def test_lift_round_trip_cyclic_env_and_nested_rescues
    res = eval(<<~'RUBY')
      /(]+){}/; [<<~_H, $2]
        #{(begin; break(); end until class C_ < ->(a = ((() || (1)))) {}; break(42); end)}
      _H
    RUBY
    assert_equal ["\n", nil], res

    assert_raise(NoMatchingPatternError) do
      eval(<<~'RUBY')
        begin; rescue => e; ensure
          while (case 42
                 in { a: ^(begin; raise "e"; rescue 2; end) } | { b: ^(begin; r("e"); rescue; e.sure; end) }
                   begin; rescue; e.m42; end
                 end) && (_w += 1) < 4
            defined? h.tranin
          end
        end
      RUBY
    end
  end

  def yield_chain n
    return proc { yield } if n == 0
    yield_chain(n - 1) { yield + 1 }
  end

  def test_proc_over_a_deep_chain_of_yielded_blocks
    assert_equal 1000, yield_chain(1000) { 0 }.call
  end

  def gather_rest *a
    a.size
  end

  # ZRuby caps how many arguments a call can take, where CRuby takes any number.
  def test_splat_wider_than_a_call_raises_system_stack_error
    assert_equal 30_000, gather_rest(*Array.new(30_000, 1))
    wide = begin
      gather_rest(*Array.new(70_000, 1))
    rescue SystemStackError
      :too_wide
    end
    assert [70_000, :too_wide].include?(wide)
  end

  def test_return_and_break_out_of_a_ractor_body_raise_local_jump_error
    r = Ractor.new { 3.times { return 1 } }
    err = assert_raise(Ractor::RemoteError) { r.value }
    assert_instance_of LocalJumpError, err.cause
    assert_equal "unexpected return", err.cause.message

    r = Ractor.new { return 1 }
    err = assert_raise(Ractor::RemoteError) { r.value }
    assert_instance_of LocalJumpError, err.cause

    r = Ractor.new { proc { break 1 }.call }
    err = assert_raise(Ractor::RemoteError) { r.value }
    assert_equal "break from proc-closure", err.cause.message
  end
end
