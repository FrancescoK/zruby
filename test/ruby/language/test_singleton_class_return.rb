# frozen_string_literal: true

require_relative "../helper"

class TestSingletonClassReturn < ZRuby::TestCase
  def return_from_singleton_class
    class << Object.new
      return 42
    end
  end

  def return_from_block_in_singleton_class
    class << Object.new
      tap { return 43 }
    end
  end

  def test_return_inside_singleton_class_within_method_or_lambda
    assert_equal 42, return_from_singleton_class
    assert_equal 43, return_from_block_in_singleton_class
    assert_equal [:after, 44], -> { r = -> { class << Object.new; return 44; end }.call; [:after, r] }.call
  end

  def test_return_inside_singleton_class_outside_method_raises_local_jump_error
    err = assert_raise(LocalJumpError) { eval("class << Object.new; tap { return 42 }; end") }
    assert_equal "unexpected return", err.message

    err = assert_raise(LocalJumpError) { eval("class SingletonReturnTestC; class << Object.new; tap { return 42 }; end; end") }
    assert_equal "unexpected return", err.message
  end

  def test_class_under_non_module_with_allocating_non_string_inspect
    o = Object.new
    def o.inspect
      ("a" * 100) + "b"
      123
    end
    err = assert_raise(TypeError) { eval("class o::Foo; end", binding) }
    assert_equal "Object is not a class/module", err.message
  end
end
