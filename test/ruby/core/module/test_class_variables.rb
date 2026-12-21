# frozen_string_literal: true

require_relative "../../helper"

class TestClassVariables < ZRuby::TestCase
  def test_rejects_invalid_class_variable_names
    mod = Module.new
    [:"@@1", :"@@@", :"@@a b", :"@@"].each do |bad|
      err = assert_raise(NameError) { mod.class_variable_set(bad, 1) }
      assert_equal "'#{bad}' is not allowed as a class variable name", err.message

      err = assert_raise(NameError) { mod.remove_class_variable(bad) }
      assert_equal "wrong class variable name #{bad}", err.message
    end
  end

  def test_class_variables_accepts_non_boolean_inherit_flag
    mod = Module.new
    mod.class_variable_set(:@@a, 1)
    assert_equal [:@@a], mod.class_variables(nil)
    assert_equal [:@@a], mod.class_variables(1)
  end
end
