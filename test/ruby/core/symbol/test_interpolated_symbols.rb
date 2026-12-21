# frozen_string_literal: true

require_relative "../../helper"

class TestInterpolatedSymbols < ZRuby::TestCase
  def test_non_ascii_interpolated_symbol_array
    assert_equal [:"\u3042"], %I[#{?\u3042}]
    assert_equal Encoding::UTF_8, %I[#{?\u3042}].first.encoding
  end
end
