require_relative "../../helper"

class TestGCConfig < ZRuby::TestCase
  def test_it_names_the_implementation
    assert_equal true, ["zig", "mmtk"].include?(GC.config[:implementation])
    assert_equal GC.config, GC.config(nil)
    assert_equal GC.config, GC.config({})
  end

  def test_unknown_settings_are_ignored
    before = GC.config
    assert_equal before, GC.config(no_such_setting: 1)
    assert_equal before, GC.config
  end

  def test_the_implementation_is_read_only
    error = assert_raise(ArgumentError) { GC.config(implementation: "other") }
    assert_equal 'Attempting to set read-only key "Implementation"', error.message
  end

  def test_a_wrong_argument
    [1, "default", []].each { |value| assert_raise(ArgumentError) { GC.config(value) } }
  end
end
