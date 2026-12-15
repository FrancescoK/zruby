# frozen_string_literal: true

require_relative "../../helper"
require "cgi/escape"

class TestCGIEscape < ZRuby::TestCase
  class ToStr
    def initialize(value)
      @value = value
    end

    def to_str
      @value
    end
  end

  class CountingToStr
    attr_reader :calls

    def initialize(value)
      @value = value
      @calls = 0
    end

    def to_str
      @calls += 1
      @value
    end
  end

  class PrivateToStr
    def initialize(value)
      @value = value
    end

    private

    def to_str
      @value
    end
  end

  class SubString < String
    def to_str
      raise "to_str should not be called on String subclass"
    end
  end

  class Includer
    include CGI::Escape
  end

  COERCED_METHODS = [
    :escape,
    :unescape,
    :escapeURIComponent,
    :unescapeURIComponent,
    :escapeHTML,
    :unescapeHTML,
  ].freeze

  def test_type_error_on_non_string_inputs
    COERCED_METHODS.each do |method_name|
      err = assert_raise(TypeError) { CGI.public_send(method_name, nil) }
      assert_equal "no implicit conversion of nil into String", err.message

      err = assert_raise(TypeError) { CGI.public_send(method_name, true) }
      assert_equal "no implicit conversion of true into String", err.message

      err = assert_raise(TypeError) { CGI.public_send(method_name, false) }
      assert_equal "no implicit conversion of false into String", err.message

      err = assert_raise(TypeError) { CGI.public_send(method_name, 123) }
      assert_equal "no implicit conversion of Integer into String", err.message

      err = assert_raise(TypeError) { CGI.public_send(method_name, { encoding: Encoding::BINARY }) }
      assert_equal "no implicit conversion of Hash into String", err.message

      assert_raise(TypeError) { CGI.public_send(method_name, ToStr.new(123)) }
    end
  end

  def test_to_str_implicit_conversion
    assert_equal "a+b", CGI.escape(ToStr.new("a b"))
    assert_equal "a+b", CGI.escape(PrivateToStr.new("a b"))
    assert_equal "a+b", CGI.escape(SubString.new("a b"))

    assert_equal "a b", CGI.unescape(ToStr.new("a+b"))
    assert_equal "a b", CGI.unescape(PrivateToStr.new("a+b"))
    assert_equal "a b", CGI.unescape(SubString.new("a+b"))

    assert_equal "a%20b", CGI.escapeURIComponent(ToStr.new("a b"))
    assert_equal "a%20b", CGI.escapeURIComponent(PrivateToStr.new("a b"))
    assert_equal "a%20b", CGI.escapeURIComponent(SubString.new("a b"))

    assert_equal "a b", CGI.unescapeURIComponent(ToStr.new("a%20b"))
    assert_equal "a b", CGI.unescapeURIComponent(PrivateToStr.new("a%20b"))
    assert_equal "a b", CGI.unescapeURIComponent(SubString.new("a%20b"))

    assert_equal "&lt;a&gt;", CGI.escapeHTML(ToStr.new("<a>"))
    assert_equal "&lt;a&gt;", CGI.escapeHTML(PrivateToStr.new("<a>"))
    assert_equal "&lt;a&gt;", CGI.escapeHTML(SubString.new("<a>"))

    assert_equal "<a>", CGI.unescapeHTML(ToStr.new("&lt;a&gt;"))
    assert_equal "<a>", CGI.unescapeHTML(PrivateToStr.new("&lt;a&gt;"))
    assert_equal "<a>", CGI.unescapeHTML(SubString.new("&lt;a&gt;"))
  end

  def test_returns_unfrozen_copy_even_when_unchanged
    COERCED_METHODS.each do |method_name|
      ["", "abc"].each do |frozen|
        result = CGI.public_send(method_name, frozen)
        assert_equal frozen, result
        refute_same frozen, result
        refute_predicate result, :frozen?
      end
    end

    # Also verify unescapeHTML when '&' is present (bypasses fast path) but no entity matches
    with_amp = "a&b"
    result = CGI.unescapeHTML(with_amp)
    assert_equal with_amp, result
    refute_same with_amp, result
    refute_predicate result, :frozen?
  end

  def test_escape_and_escape_uri_component_preserve_encoding_and_invalid_bytes
    bin = "a b\xC0".b
    assert_equal Encoding::BINARY, CGI.escape(bin).encoding
    assert_equal "a+b%C0".b, CGI.escape(bin)
    assert_equal Encoding::BINARY, CGI.escapeURIComponent(bin).encoding
    assert_equal "a%20b%C0".b, CGI.escapeURIComponent(bin)

    invalid_utf8 = "\xC0<<".dup.force_encoding(Encoding::UTF_8)
    assert_equal "%C0%3C%3C", CGI.escape(invalid_utf8)
    assert_equal Encoding::UTF_8, CGI.escape(invalid_utf8).encoding
    assert_equal "%C0%3C%3C", CGI.escapeURIComponent(invalid_utf8)
    assert_equal Encoding::UTF_8, CGI.escapeURIComponent(invalid_utf8).encoding
  end

  def test_unescape_and_unescape_uri_component_encodings
    assert_equal "a+b c", CGI.unescapeURIComponent("a+b%20c")
    assert_equal "a b c", CGI.unescape("a+b%20c")

    # Invalid UTF-8 with '+' and percent-encoding
    invalid_utf8 = "\xFF+a%20b".dup.force_encoding(Encoding::UTF_8)
    unescaped = CGI.unescape(invalid_utf8)
    assert_equal "\xFF a b".dup.force_encoding(Encoding::UTF_8), unescaped
    assert_equal Encoding::UTF_8, unescaped.encoding

    # Target encoding via Encoding object, String, or to_str (converted only once)
    res = CGI.unescapeURIComponent("%41", Encoding::BINARY)
    assert_equal "A".b, res
    assert_equal Encoding::BINARY, res.encoding

    res = CGI.unescape("%41", "BINARY")
    assert_equal "A".b, res
    assert_equal Encoding::BINARY, res.encoding

    enc_obj = CountingToStr.new("UTF-8")
    res = CGI.unescapeURIComponent("%41", enc_obj)
    assert_equal "A", res
    assert_equal Encoding::UTF_8, res.encoding
    assert_equal 1, enc_obj.calls

    enc_obj2 = CountingToStr.new("BINARY")
    res2 = CGI.unescape("%41+", enc_obj2)
    assert_equal "A ".b, res2
    assert_equal Encoding::BINARY, res2.encoding
    assert_equal 1, enc_obj2.calls

    # Invalid octets in target UTF-8 fall back to source encoding, while bytes
    # that become valid UTF-8 after decoding keep the target encoding
    valid_after_decode = CGI.unescapeURIComponent("\xC3%A9".b, Encoding::UTF_8)
    assert_equal "é", valid_after_decode
    assert_equal Encoding::UTF_8, valid_after_decode.encoding
    assert_predicate valid_after_decode, :valid_encoding?

    # Backslash-digit sequences must not be interpreted as regex backreferences
    assert_equal '\1\&\+', CGI.unescapeURIComponent("%5C1%5C%26%5C%2B")
    assert_equal '\1\&\+', CGI.unescape("%5C1%5C%26%5C%2B")

    fallback = CGI.unescapeURIComponent("%FF".b, Encoding::UTF_8)
    assert_equal "\xFF".b, fallback
    assert_equal Encoding::BINARY, fallback.encoding
    assert_predicate fallback, :valid_encoding?

    fallback2 = CGI.unescape("%FF+".b, Encoding::UTF_8)
    assert_equal "\xFF ".b, fallback2
    assert_equal Encoding::BINARY, fallback2.encoding

    assert_raise(ArgumentError) { CGI.unescapeURIComponent("abc", "NO-SUCH-ENC") }
    assert_raise(TypeError) { CGI.unescape("", nil) }
    assert_raise(TypeError) { CGI.unescapeURIComponent("", nil) }
    assert_raise(TypeError) { CGI.unescapeURIComponent("", 123) }
  end

  def test_accept_charset_class_variable
    orig = CGI.class_variable_get(:@@accept_charset)
    assert_equal Encoding::UTF_8, orig

    CGI.class_variable_set(:@@accept_charset, Encoding::BINARY)
    assert_equal Encoding::BINARY, CGI.unescape("%41").encoding
    assert_equal Encoding::BINARY, CGI.unescapeURIComponent("%41").encoding
  ensure
    CGI.class_variable_set(:@@accept_charset, orig)
  end

  def test_escape_html_binary_and_table_isolation
    bin = "\xFF'&\"<>".b
    escaped = CGI.escapeHTML(bin)
    assert_equal "\xFF&#39;&amp;&quot;&lt;&gt;".b, escaped
    assert_equal Encoding::BINARY, escaped.encoding

    orig = CGI::Escape::TABLE_FOR_ESCAPE_HTML__["<"]
    begin
      CGI::Escape::TABLE_FOR_ESCAPE_HTML__["<"] = "MUTATED"
      assert_equal "&lt;", CGI.escapeHTML("<")
    ensure
      CGI::Escape::TABLE_FOR_ESCAPE_HTML__["<"] = orig
    end
  end

  def test_unescape_html_edge_cases
    assert_equal "'&\"<>", CGI.unescapeHTML("&apos;&amp;&quot;&lt;&gt;")
    assert_equal "\x00'", CGI.unescapeHTML("&#0;&#39;")
    assert_equal "☆ α", CGI.unescapeHTML("☆ &#945;")
    assert_equal "☆ α", CGI.unescapeHTML("☆ &#x3B1;")
    assert_equal "☆ α", CGI.unescapeHTML("☆ &#X3B1;")
    assert_equal "\u{10FFFE}", CGI.unescapeHTML("&#x10fffe;")
    assert_equal "&#x10ffff;", CGI.unescapeHTML("&#x10ffff;")
    assert_equal "&#x110000;", CGI.unescapeHTML("&#x110000;")
    assert_equal "&#99999999999999999999999;", CGI.unescapeHTML("&#99999999999999999999999;")
    assert_equal "&#;", CGI.unescapeHTML("&#;")
    assert_equal "&&", CGI.unescapeHTML("&&amp;")
    assert_equal "&amp", CGI.unescapeHTML("&amp")

    surrogate = CGI.unescapeHTML("&#xD800;")
    assert_equal [0xED, 0xA0, 0x80], surrogate.bytes
    assert_equal Encoding::UTF_8, surrogate.encoding
    refute_predicate surrogate, :valid_encoding?

    # Invalid UTF-8 bytes with named and numeric entities
    inv_named = CGI.unescapeHTML("\xFF&amp;".dup.force_encoding(Encoding::UTF_8))
    assert_equal [0xFF, 0x26], inv_named.bytes
    assert_equal Encoding::UTF_8, inv_named.encoding

    inv_num = CGI.unescapeHTML("\xFF&#945;".dup.force_encoding(Encoding::UTF_8))
    assert_equal [0xFF, 0xCE, 0xB1], inv_num.bytes
    assert_equal Encoding::UTF_8, inv_num.encoding

    # BINARY charlimit boundary (128): 127 decodes, 128 stays verbatim
    assert_equal "\xFF'\x7F".b, CGI.unescapeHTML("\xFF&#39;&#127;".b)
    assert_equal "\xFF&#128;".b, CGI.unescapeHTML("\xFF&#128;".b)
    assert_equal "\xFF&#200;".b, CGI.unescapeHTML("\xFF&#200;".b)
  end

  def test_aliases_and_include
    inc = Includer.new
    assert_equal "a%20b", CGI.escape_uri_component("a b")
    assert_equal "a b", CGI.unescape_uri_component("a%20b")
    assert_equal "&lt;a&gt;", CGI.escape_html("<a>")
    assert_equal "&lt;a&gt;", CGI.h("<a>")
    assert_equal "<a>", CGI.unescape_html("&lt;a&gt;")

    assert_equal "a+b", inc.escape("a b")
    assert_equal "a b", inc.unescape("a+b")
    assert_equal "&lt;a&gt;", inc.h("<a>")
    assert_equal "<a>", inc.unescape_html("&lt;a&gt;")
  end

  def test_escape_and_unescape_element
    inc = Includer.new
    html = '<BR><A HREF="url"></A>'
    escaped = '<BR>&lt;A HREF=&quot;url&quot;&gt;&lt;/A&gt;'
    assert_equal escaped, CGI.escapeElement(html, "A", "IMG")
    assert_equal escaped, CGI.escapeElement(html, ["A", "IMG"])
    assert_equal escaped, CGI.escape_element(html, "A", "IMG")
    assert_equal escaped, inc.escapeElement(html, "A", "IMG")
    assert_equal html, CGI.escapeElement(html)
    assert_equal html, CGI.escapeElement(html, [])

    full = CGI.escapeHTML(html)
    unescaped = '&lt;BR&gt;<A HREF="url"></A>'
    assert_equal unescaped, CGI.unescapeElement(full, "A", "IMG")
    assert_equal unescaped, CGI.unescapeElement(full, ["A", "IMG"])
    assert_equal unescaped, CGI.unescape_element(full, "A", "IMG")
    assert_equal unescaped, inc.unescapeElement(full, "A", "IMG")
    assert_equal full, CGI.unescapeElement(full)
    assert_equal full, CGI.unescapeElement(full, [])
  end
end
