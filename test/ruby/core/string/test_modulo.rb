require_relative "../../helper"

class TestStringModulo < ZRuby::TestCase
  def test_named_references_and_key_error
    assert_equal "oofbar", "%{foo}bar" % { foo: "oof" }
    assert_equal "123d", "%{foo}d" % { foo: 123 }
    assert_equal "12345     ", "%-10.5{foo}" % { foo: "123456789" }
    assert_equal "      +10.95200", "%+15.5<foo>f" % { foo: 10.952 }
    assert_equal "      +10.95200", "%<foo>+15.5f" % { foo: 10.952 }
    assert_equal "", "%{foo}" % { foo: nil }
    assert_equal "123", "%{foo}" % Hash.new(123)
    assert_equal "123", "%{foo}" % Hash.new { |_, k| k == :foo ? 123 : nil }

    h = { a: 1 }
    err = assert_raise(KeyError) { "%{foo}" % h }
    assert_same h, err.receiver
    assert_equal :foo, err.key
    assert_equal "key{foo} not found", err.message

    err2 = assert_raise(KeyError) { "%<foo>d" % h }
    assert_same h, err2.receiver
    assert_equal :foo, err2.key
    assert_equal "key<foo> not found", err2.message

    assert_raise(ArgumentError) { "%{foo}" % [] }
    assert_raise(ArgumentError) { "%<foo>d" % [] }
    assert_raise(ArgumentError) { "%d %{foo}" % [1, { foo: 2 }] }
    assert_raise(ArgumentError) { "%<foo>" % [] }
  end

  def test_integer_zero_precision_and_char_and_encoding
    assert_equal "", "%.d" % 0
    assert_equal "", "%.0x" % 0
    assert_equal "  ", "%2.0d" % 0
    assert_equal "0", "%#.0o" % 0
    assert_equal "0127", "%#.4o" % 87
    assert_equal "0B1010", "%#B" % 10
    assert_equal "0B..10110", "%#B" % -10

    assert_equal "あ", "%c" % "あいう"
    assert_equal "a   ", "%-4c" % 97
    assert_equal "   a", "%4c" % "abc"
    assert_equal "     ", "%5c" % ""
    assert_equal "Ԇ", "%c" % 1286
    assert_raise(RangeError) { "%c".b % 256 }

    assert_equal Encoding::BINARY, ("hello %s" % 195.chr).encoding
    assert_equal Encoding::UTF_8, ("hello %s".b % "wörld").encoding
    assert_raise(Encoding::CompatibilityError) { "café %s" % 195.chr }
  end
end
