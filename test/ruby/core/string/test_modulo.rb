require_relative "../../helper"

class TestStringModulo < ZRuby::TestCase
  def test_positional_arguments_and_star_width_precision
    assert_equal "foo bar foo bar", "%1$s %2$s %1$s %2$s" % ["foo", "bar"]
    assert_equal "0", "%2$1d" % [1, 0]
    assert_equal "1.00", "%2$.2f" % [0, 1]
    assert_equal "     00001", "%*1$.*2$3$d" % [10, 5, 1]
    assert_equal "00001     ", "%*1$.*2$3$d" % [-10, 5, 1]
    assert_equal "         1", "%*1$.*2$3$d" % [10, -5, 1]
    assert_equal "       a", "%1$*2$s" % ["a", 8]
    assert_equal "49", "%50$d" % (0..100).to_a

    assert_raise(ArgumentError) { "%0$s" % "x" }
    assert_raise(ArgumentError) { "%*0$s" % [5, "x"] }
    assert_raise(ArgumentError) { "%1$1$s" % "foo" }
    assert_raise(ArgumentError) { "%s %1$s" % "foo" }
    assert_raise(ArgumentError) { "%1$s %s" % "foo" }
    assert_raise(ArgumentError) { "%**s" % [5, 5, 5] }
    assert_raise(ArgumentError) { "%5*s" % [5, 5] }
    assert_raise(ArgumentError) { "%*10d" % [10, 112] }
    assert_raise(ArgumentError) { "%.5.5s" % 5 }
    assert_raise(ArgumentError) { "%.25555555555555555555555555555555555555s" % "hello" }
  end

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

  def test_to_ary_coercion
    arr_like = Object.new
    def arr_like.to_ary
      ["a", "b"]
    end
    assert_equal "a-b", "%s-%s" % arr_like

    nil_ary = Object.new
    def nil_ary.to_ary
      nil
    end
    def nil_ary.to_s
      "fallback"
    end
    assert_equal "fallback", "%s" % nil_ary

    bad_ary = Object.new
    def bad_ary.to_ary
      "not an array"
    end
    assert_raise(TypeError) { "%s" % bad_ary }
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
