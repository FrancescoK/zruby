# frozen_string_literal: true

require_relative "../../helper"
require "zlib"

class TestZlibIntRange < ZRuby::TestCase
  def test_out_of_range_bignum_and_fixnum_parameters_raise_range_error
    assert_raise(RangeError) { Zlib::Deflate.deflate("", 222222222222222222222) }
    assert_raise(RangeError) { Zlib::Deflate.deflate("o world ", 4444444444) }
    assert_raise(RangeError) { Zlib::Deflate.deflate("o world ", -4444444444) }
    assert_raise(RangeError) { Zlib::Deflate.new(6, 4444444444) }
    assert_raise(RangeError) { Zlib::Deflate.new(6, 15, 4444444444) }
    assert_raise(RangeError) { Zlib::Deflate.new(6, 15, 8, 4444444444) }
    assert_raise(RangeError) { Zlib::Inflate.new(4444444444) }
    assert_raise(RangeError) { Zlib::Inflate.new(222222222222222222222) }

    d = Zlib::Deflate.new
    assert_raise(RangeError) { d.params(4444444444, Zlib::DEFAULT_STRATEGY) }
    assert_raise(RangeError) { d.deflate("abc", 4444444444) }
    d.close
  end
end
