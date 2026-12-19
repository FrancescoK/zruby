# frozen_string_literal: true

require_relative "../../helper"

class TestExceptionHierarchy < ZRuby::TestCase
  def test_no_memory_error_is_not_a_standard_error
    assert_equal Exception, NoMemoryError.superclass
    assert_raise(NoMemoryError) { raise NoMemoryError, "boom" }
  end

  def test_security_error_is_not_a_standard_error
    assert_equal Exception, SecurityError.superclass
  end

  def test_abstract_method_error_is_a_script_error
    assert_equal ScriptError, AbstractMethodError.superclass
    e = assert_raise(AbstractMethodError) { raise AbstractMethodError }
    assert_equal "AbstractMethodError", e.message
  end
end
