require_relative "../../helper"

class TestUnboundMethodBindCall < ZRuby::TestCase
  module M
    def run(*args, &blk) = blk ? blk.call(*args) : :no_block
  end

  class C
    include M
  end

  def test_passes_the_block
    assert_equal 3, M.instance_method(:run).bind_call(C.new, 1, 2) { |a, b| a + b }
  end

  def test_without_a_block
    assert_equal :no_block, M.instance_method(:run).bind_call(C.new)
  end

  def call_without_block(&) = M.instance_method(:run).bind_call(C.new)

  def test_does_not_pass_the_callers_block
    assert_equal :no_block, call_without_block { :callers }
  end
end
