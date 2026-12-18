# frozen_string_literal: true

require_relative "../../helper"
require "base64"

class TestBase64 < ZRuby::TestCase
  def test_version_and_module_function_visibility
    assert_equal "0.3.0", Base64::VERSION
    assert_predicate Base64::VERSION, :frozen?
    assert Ractor.shareable?(Base64::VERSION)

    expected = %i[decode64 encode64 strict_decode64 strict_encode64 urlsafe_decode64 urlsafe_encode64]
    assert_equal [], Base64.public_instance_methods(false)
    assert_equal expected, Base64.private_instance_methods(false).sort
    assert_equal expected, Base64.methods(false).sort

    klass = Class.new { include Base64 }
    inst = klass.new
    assert_raise(NoMethodError) { inst.strict_encode64 "HI" }
    assert_equal "SEk=", inst.send(:strict_encode64, "HI")
    assert_equal "HI", inst.send(:strict_decode64, "SEk=")
    assert_equal "MQ", inst.send(:urlsafe_encode64, "1", padding: false)
    assert_equal "1", inst.send(:urlsafe_decode64, "MQ")
  end

  def test_encode64_and_decode64
    assert_equal "U2VuZCByZWluZm9yY2VtZW50cw==\n", Base64.encode64("Send reinforcements")
    assert_equal Encoding::US_ASCII, Base64.encode64("HI").encoding
    assert_equal "", Base64.encode64("")

    # 60-character line wrap boundary: 45 bytes -> 1 line, 46 bytes -> 2 lines
    b45 = "a" * 45
    assert_equal(("YWFh" * 15) + "\n", Base64.encode64(b45))
    b46 = "a" * 46
    assert_equal(("YWFh" * 15) + "\nYQ==\n", Base64.encode64(b46))

    assert_equal "Send reinforcements", Base64.decode64("U2VuZCByZWluZm9yY2VtZW50cw==\n")
    assert_equal Encoding::BINARY, Base64.decode64("SEk=").encoding
    assert_equal "", Base64.decode64("")
    assert_equal "\xDC".b, Base64.decode64("%3D")

    # Binary 0..255 and multibyte UTF-8 round-trips
    all_bytes = (0..255).to_a.pack("C*")
    assert_equal all_bytes, Base64.decode64(Base64.encode64(all_bytes))
    utf8 = "こんにちは🌍"
    assert_equal utf8.b, Base64.decode64(Base64.encode64(utf8))

    to_str = Object.new
    def to_str.to_str = "HI"
    assert_equal "SEk=\n", Base64.encode64(to_str)
    assert_raise(TypeError) { Base64.encode64 123 }
    assert_raise(NoMethodError) { Base64.decode64 123 }
  end

  def test_strict_encode64_and_decode64
    raw = "Now is the time for all good coders\nto learn Ruby"
    enc = "Tm93IGlzIHRoZSB0aW1lIGZvciBhbGwgZ29vZCBjb2RlcnMKdG8gbGVhcm4gUnVieQ=="
    assert_equal enc, Base64.strict_encode64(raw)
    assert_equal Encoding::US_ASCII, Base64.strict_encode64("HI").encoding
    assert_equal raw, Base64.strict_decode64(enc)
    assert_equal Encoding::BINARY, Base64.strict_decode64(enc).encoding

    # No line wrapping even past 60 chars
    b46 = "a" * 46
    refute Base64.strict_encode64(b46).include?("\n")
    assert_equal b46, Base64.strict_decode64(Base64.strict_encode64(b46))

    # Binary 0..255 round-trip
    all_bytes = (0..255).to_a.pack("C*")
    assert_equal all_bytes, Base64.strict_decode64(Base64.strict_encode64(all_bytes))

    assert_raise(ArgumentError) { Base64.strict_decode64 "SEk=\n" }
    assert_raise(ArgumentError) { Base64.strict_decode64 "SEk=\r" }
    assert_raise(ArgumentError) { Base64.strict_decode64 "%3D" }
    assert_raise(ArgumentError) { Base64.strict_decode64 "MR==" }
    assert_raise(ArgumentError) { Base64.strict_decode64 "====" }
  end

  def test_urlsafe_encode64_and_decode64
    s1 = "Where am I? Who am I? Am I? I?"
    u1 = "V2hlcmUgYW0gST8gV2hvIGFtIEk_IEFtIEk_IEk_"
    assert_equal u1, Base64.urlsafe_encode64(s1)
    assert_equal Encoding::US_ASCII, Base64.urlsafe_encode64(s1).encoding
    assert_equal s1, Base64.urlsafe_decode64(u1)
    assert_equal Encoding::BINARY, Base64.urlsafe_decode64(u1).encoding

    # Binary 0..255 round-trip with and without padding
    all_bytes = (0..255).to_a.pack("C*")
    assert_equal all_bytes, Base64.urlsafe_decode64(Base64.urlsafe_encode64(all_bytes))
    assert_equal all_bytes, Base64.urlsafe_decode64(Base64.urlsafe_encode64(all_bytes, padding: false))

    # Mutable inputs are not mutated (both padded/mod4 and unpadded branches)
    buf_mod4 = +"V2hlcmUgYW0gST8gV2hvIGFtIEk_IEFtIEk_IEk_"
    assert_equal s1, Base64.urlsafe_decode64(buf_mod4)
    assert_equal u1, buf_mod4

    buf_unpadded = +"_w"
    assert_equal "\xFF".b, Base64.urlsafe_decode64(buf_unpadded)
    assert_equal "_w", buf_unpadded

    # Optional padding and empty string
    assert_equal "", Base64.urlsafe_encode64("", padding: false)
    assert_equal "MQ==", Base64.urlsafe_encode64("1")
    assert_equal "MQ==", Base64.urlsafe_encode64("1", padding: true)
    assert_equal "MQ==", Base64.urlsafe_encode64("1", padding: 1)
    assert_equal "MQ", Base64.urlsafe_encode64("1", padding: false)
    assert_equal "MQ", Base64.urlsafe_encode64("1", padding: nil)
    assert_equal "MTI", Base64.urlsafe_encode64("12", padding: false)
    assert_equal "1", Base64.urlsafe_decode64("MQ")
    assert_equal "1", Base64.urlsafe_decode64("MQ==")
    assert_equal "12", Base64.urlsafe_decode64("MTI")
    assert_equal "", Base64.urlsafe_decode64("")
    assert_raise(ArgumentError) { Base64.urlsafe_encode64 "1", bad: true }

    # CRuby base64 0.3.0 translates -_ -> +/ without rejecting existing + /
    assert_equal "\xFB\xEF\xBE".b, Base64.urlsafe_decode64("++++")
    assert_equal "\xFF\xFF\xFF".b, Base64.urlsafe_decode64("////")
    assert_equal "k\xE0".b, Base64.urlsafe_decode64("a+A=")
    assert_equal "k\xF0".b, Base64.urlsafe_decode64("a/A")
    assert_equal "\xFB\xEF\xBE".b, Base64.urlsafe_decode64("--++")

    # Invalid length, bad padding, non-zero unused bits, non-ASCII, non-String
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "+" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "/" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "M" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "MQ=" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "MQ===" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "MR" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "MTJ" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "a-b=" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "MQ==\n" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "====" }
    assert_raise(ArgumentError) { Base64.urlsafe_decode64 "\xFF".b }
    assert_raise(NoMethodError) { Base64.urlsafe_decode64 123 }
  end

  def test_strict_mode_duck_typing_and_subclass_overrides
    duck = Object.new
    def duck.unpack1(fmt) = [:unpacked, fmt]
    assert_equal [:unpacked, "m"], Base64.decode64(duck)
    assert_equal [:unpacked, "m0"], Base64.strict_decode64(duck)

    calls = []
    custom_encoded = Object.new
    custom_encoded.define_singleton_method :chomp! do |suffix|
      calls << [:chomp!, suffix]
      nil
    end
    custom_encoded.define_singleton_method :tr! do |from, to|
      calls << [:tr!, from, to]
      nil
    end

    klass = Class.new do
      include Base64

      define_method(:strict_encode64) { |_bin| custom_encoded }
      define_method(:strict_decode64) { |str| [:decoded, str] }
    end
    inst = klass.new

    assert_same custom_encoded, inst.send(:urlsafe_encode64, "1", padding: false)
    assert_equal [[:chomp!, "=="], [:chomp!, "="], [:tr!, "+/", "-_"]], calls
    calls.clear

    assert_same custom_encoded, inst.send(:urlsafe_encode64, "1", padding: true)
    assert_equal [[:tr!, "+/", "-_"]], calls

    assert_equal [:decoded, "MQ=="], inst.send(:urlsafe_decode64, "MQ")
    assert_equal [:decoded, "MQ=="], inst.send(:urlsafe_decode64, "MQ==")
    assert_equal [:decoded, "a+A="], inst.send(:urlsafe_decode64, "a-A=")
  end

  def test_ractor
    res = Ractor.new { [Base64.strict_encode64("HI"), Base64.urlsafe_decode64("MQ")] }.value
    assert_equal ["SEk=", "1"], res
  end
end
