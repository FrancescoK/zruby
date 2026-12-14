require_relative "../../helper"

class TestStringUnicodeNormalize < ZRuby::TestCase
  def test_unicode_normalize_forms
    accented = "\u1e9b\u0323"
    assert_equal "\u1e9b\u0323", accented.unicode_normalize
    assert_equal "\u1e9b\u0323", accented.unicode_normalize(:nfc)
    assert_equal "\u017f\u0323\u0307", accented.unicode_normalize(:nfd)
    assert_equal "\u1e69", accented.unicode_normalize(:nfkc)
    assert_equal "\u0073\u0323\u0307", accented.unicode_normalize(:nfkd)

    assert_equal "\u00c5", "\u212b".unicode_normalize
    assert_equal "\u03a9", "\u2126".unicode_normalize
    assert_equal "\u1100\u1161", "\uAC00".unicode_normalize(:nfd)
    assert_equal "\uAC00", "\u1100\u1161".unicode_normalize(:nfc)
  end

  def test_unicode_normalize_bang_mutates_in_place
    s = +"a\u0300"
    res = s.unicode_normalize!(:nfc)
    assert_same s, res
    assert_equal "à", s

    assert_raise(FrozenError) { "a\u0300".freeze.unicode_normalize! }
    assert_raise(ArgumentError) { "".freeze.unicode_normalize!(:invalid) }
  end

  def test_unicode_normalized_p
    assert "\u1e9b\u0323".unicode_normalized?
    assert "\u1e9b\u0323".unicode_normalized?(:nfc)
    refute "\u1e9b\u0323".unicode_normalized?(:nfd)
    assert "\u017f\u0323\u0307".unicode_normalized?(:nfd)
    assert "\u1e69".unicode_normalized?(:nfkc)
    assert "\u0073\u0323\u0307".unicode_normalized?(:nfkd)
    assert "".unicode_normalized?
    assert "abc".unicode_normalized?
  end

  def test_unicode_normalize_errors
    assert_raise(ArgumentError) { "a".unicode_normalize(:invalid) }
    assert_raise(ArgumentError) { "a".unicode_normalize("nfc") }
    assert_raise(ArgumentError) { "a".unicode_normalized?(:invalid) }
    assert_raise(Encoding::CompatibilityError) { "\xE0".b.unicode_normalize }
    assert_raise(Encoding::CompatibilityError) { (+"\xE0".b).unicode_normalize! }
    assert_raise(Encoding::CompatibilityError) { "\xE0".b.unicode_normalized? }
  end
end
