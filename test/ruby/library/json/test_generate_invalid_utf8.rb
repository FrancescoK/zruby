# frozen_string_literal: true

require_relative "../../helper"
require "json"

class TestJSONGenerateInvalidUTF8 < ZRuby::TestCase
  def test_byteslice_truncated_utf8_raises_generator_error
    truncated = (+"\u3042").byteslice(0, 2)
    refute_predicate truncated, :valid_encoding?

    assert_raise(JSON::GeneratorError) { JSON.generate(truncated) }
    assert_raise(JSON::GeneratorError) { JSON.generate({ a: [truncated, { k: 2 }] }) }
    assert_raise(JSON::GeneratorError) { JSON.generate({ a: [((+"\u3042").byteslice(0..1)), { k: 2 }] }) }
  end
end
