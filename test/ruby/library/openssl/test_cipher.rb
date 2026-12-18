# frozen_string_literal: true

require_relative "../../helper"
require "openssl"

class TestOpenSSLCipher < ZRuby::TestCase
  # NIST SP 800-38A, F.1.1, F.2.1, and F.5.1: the first block of each.
  KEY = ["2b7e151628aed2a6abf7158809cf4f3c"].pack("H*")
  PLAIN = ["6bc1bee22e409f96e93d7e117393172a"].pack("H*")

  def cipher name, key, iv = nil, encrypt: true, padding: 1
    c = OpenSSL::Cipher.new(name)
    encrypt ? c.encrypt : c.decrypt
    c.key = key
    c.iv = iv if iv
    c.padding = padding
    c
  end

  def test_new_upcases_name
    assert_equal "AES-256-CBC", OpenSSL::Cipher.new("aes-256-cbc").name
    assert_equal "AES-128-CTR", OpenSSL::Cipher.new("AES-128-CTR").name
  end

  def test_new_rejects_unknown_algorithm
    e = assert_raise(OpenSSL::Cipher::CipherError) { OpenSSL::Cipher.new("nope") }
    assert_match(/unsupported cipher algorithm: nope/, e.message)
  end

  def test_new_requires_string
    assert_raise(TypeError) { OpenSSL::Cipher.new(1) }
  end

  def test_lengths
    c = OpenSSL::Cipher.new("aes-256-cbc")
    assert_equal [32, 16, 16], [c.key_len, c.iv_len, c.block_size]
    c = OpenSSL::Cipher.new("aes-128-ctr")
    assert_equal [16, 16, 1], [c.key_len, c.iv_len, c.block_size]
    assert_equal 0, OpenSSL::Cipher.new("aes-128-ecb").iv_len
  end

  def test_ecb_vector
    c = cipher("aes-128-ecb", KEY, padding: 0)
    assert_equal "3ad77bb40d7a3660a89ecaf32466ef97", (c.update(PLAIN) + c.final).unpack1("H*")
  end

  def test_cbc_vector
    iv = ["000102030405060708090a0b0c0d0e0f"].pack("H*")
    c = cipher("aes-128-cbc", KEY, iv, padding: 0)
    assert_equal "7649abac8119b246cee98e9b12e9197d", (c.update(PLAIN) + c.final).unpack1("H*")
  end

  def test_ctr_vector
    iv = ["f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff"].pack("H*")
    c = cipher("aes-128-ctr", KEY, iv)
    assert_equal "874d6191b620e3261bef6864990db6ce", (c.update(PLAIN) + c.final).unpack1("H*")
  end

  def test_cbc_round_trip_in_pieces
    key = "k" * 32
    iv = "i" * 16
    msg = "hello world, this is longer than 16"
    e = cipher("aes-256-cbc", key, iv)
    ct = e.update(msg[0, 5]) + e.update(msg[5..]) + e.final
    assert_equal 48, ct.bytesize
    assert_equal Encoding::BINARY, ct.encoding
    d = cipher("aes-256-cbc", key, iv, encrypt: false)
    assert_equal msg, ct.bytes.each_slice(7).map { |s| d.update(s.pack("C*")) }.join + d.final
  end

  def test_ctr_round_trip_across_partial_blocks
    key = "c" * 16
    iv = "\xff".b * 16
    msg = (0..99).map(&:chr).join.b
    e = cipher("aes-128-ctr", key, iv)
    ct = e.update(msg[0, 3]) + e.update(msg[3, 40]) + e.update(msg[43..])
    assert_equal ct, cipher("aes-128-ctr", key, iv).update(msg)
    assert_equal msg, cipher("aes-128-ctr", key, iv, encrypt: false).update(ct)
  end

  def test_padding_errors
    d = cipher("aes-128-cbc", "a" * 16, "i" * 16, encrypt: false)
    d.update("x" * 16)
    e = assert_raise(OpenSSL::Cipher::CipherError) { d.final }
    assert_match(/bad decrypt/, e.message)

    e = cipher("aes-128-cbc", "a" * 16, padding: 0)
    e.update("abc")
    err = assert_raise(OpenSSL::Cipher::CipherError) { e.final }
    assert_match(/wrong final block length/, err.message)
  end

  def test_key_errors
    assert_raise(OpenSSL::Cipher::CipherError) { OpenSSL::Cipher.new("aes-128-cbc").update("x") }
    err = assert_raise(ArgumentError) { OpenSSL::Cipher.new("aes-256-cbc").key = "short" }
    assert_equal "key must be 32 bytes", err.message
  end

  def test_rubygems_security_loads
    require "rubygems"
    require "rubygems/security"
    assert_equal "AES-256-CBC", Gem::Security::KEY_CIPHER.name
  end
end
