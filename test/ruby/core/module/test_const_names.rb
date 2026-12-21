# frozen_string_literal: true

require_relative "../../helper"

class TestConstNames < ZRuby::TestCase
  def test_utf8_constant_names
    mod = Module.new
    assert_equal 1, mod.const_set("Aé", 1)
    assert_equal 1, mod.const_get("Aé")
    assert mod.const_defined?("Aé")

    assert_equal 2, mod.const_set("Ä💩", 2)
    assert_equal 2, mod.const_get("Ä💩")
    assert mod.const_defined?("Ä💩")
  end

  def test_rejects_malformed_utf8_constant_names
    mod = Module.new
    bad = "A\xFF"
    assert_raise(NameError) { mod.const_set(bad, 1) }
    assert_raise(NameError) { mod.const_get(bad) }
    assert_raise(NameError) { mod.const_defined?(bad) }

    assert_raise(NameError) { mod.const_set("Ä".b, 1) }
    assert_equal 3, mod.const_set("A\xFF".b, 3)
    assert_equal 3, mod.const_get("A\xFF".b)
    assert mod.const_defined?("A\xFF".b)
  end
end
