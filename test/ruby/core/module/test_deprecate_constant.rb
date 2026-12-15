# frozen_string_literal: true

require_relative "../../helper"

class TestModuleDeprecateConstant < ZRuby::TestCase
  def setup
    @saved_deprecated = Warning[:deprecated]
    @saved_verbose = $VERBOSE
    Warning[:deprecated] = true
    $VERBOSE = false
  end

  def teardown
    Warning[:deprecated] = @saved_deprecated
    $VERBOSE = @saved_verbose
  end

  def test_deprecate_constant_warns_on_scoped_and_const_get_access
    m = Module.new
    m.const_set(:FOO, :ok)
    assert_same m, m.deprecate_constant(:FOO)

    assert_warning(/warning: constant .+::FOO is deprecated/) do
      assert_equal :ok, m::FOO
    end

    assert_warning(/warning: constant .+::FOO is deprecated/) do
      assert_equal :ok, m.const_get(:FOO)
    end
  end

  def test_deprecate_constant_warns_on_remove_const
    m = Module.new
    m.const_set(:OLD, 1)
    m.deprecate_constant :OLD

    assert_warning(/warning: constant .+::OLD is deprecated/) do
      assert_equal 1, m.send(:remove_const, :OLD)
    end
  end

  def test_deprecate_constant_respects_warning_category_and_verbose
    m = Module.new
    m.const_set(:BAR, 2)
    m.deprecate_constant "BAR"

    Warning[:deprecated] = false
    assert_warning do
      assert_equal 2, m::BAR
    end

    Warning[:deprecated] = true
    $VERBOSE = nil
    assert_warning do
      assert_equal 2, m::BAR
    end
  end

  def test_deprecate_constant_preserves_flag_across_visibility_and_reassignment
    m = Module.new
    m.const_set(:SECRET, 3)
    m.private_constant :SECRET
    m.deprecate_constant :SECRET

    assert_warning do
      assert_raise(NameError) { m::SECRET }
    end

    assert_warning(/warning: constant .+::SECRET is deprecated/) do
      assert_equal 3, m.const_get(:SECRET)
    end

    m.public_constant :SECRET
    assert_warning(/warning: constant .+::SECRET is deprecated/) do
      assert_equal 3, m::SECRET
    end

    $VERBOSE = nil
    m.const_set(:SECRET, 4)
    $VERBOSE = false
    assert_warning(/warning: constant .+::SECRET is deprecated/) do
      assert_equal 4, m::SECRET
    end
  end

  def test_deprecate_constant_uses_double_colon_prefix_for_object_constants
    Object.const_set(:ZRubyDeprecatedTopConst, 99)
    Object.deprecate_constant :ZRubyDeprecatedTopConst

    assert_warning(/warning: constant ::ZRubyDeprecatedTopConst is deprecated/) do
      assert_equal 99, Object::ZRubyDeprecatedTopConst
    end
  ensure
    Warning[:deprecated] = false
    Object.send(:remove_const, :ZRubyDeprecatedTopConst) if Object.const_defined?(:ZRubyDeprecatedTopConst, false)
  end

  def test_deprecate_constant_checks_defined_frozen_and_type
    m = Module.new
    m.const_set(:X, 1)

    assert_raise(NameError) { m.deprecate_constant(:NOPE) }
    assert_raise(TypeError) { m.deprecate_constant(123) }

    to_str_obj = Object.new
    def to_str_obj.to_str
      "X"
    end
    assert_same m, m.deprecate_constant(to_str_obj)

    m.freeze
    assert_raise(FrozenError) { m.deprecate_constant(:X) }
  end

  def test_defined_and_const_defined_do_not_warn
    m = Module.new
    m.const_set(:QUIET, 1)
    m.deprecate_constant :QUIET

    assert_warning do
      assert_equal "constant", defined?(m::QUIET)
      assert_equal true, m.const_defined?(:QUIET)
    end
  end
end
