# frozen_string_literal: true

require_relative "../../helper"

class TestEnv < ZRuby::TestCase
  class StrLike
    def initialize str
      @str = str
    end

    def to_str
      @str
    end
  end

  class AryLike
    def initialize ary
      @ary = ary
    end

    def to_ary
      @ary
    end
  end

  class HashLike
    def initialize hash
      @hash = hash
    end

    def to_hash
      @hash
    end
  end

  class FakeTrue
    def == _other
      true
    end
  end

  def with_clean_env entries = {}
    saved = ENV.to_hash
    ENV.replace entries
    yield
  ensure
    ENV.replace saved
  end

  def test_enumerable_and_identity
    assert_kind_of Enumerable, ENV
    s1 = ENV.to_s
    s2 = ENV.to_s
    assert_equal "ENV", s1
    assert_equal false, s1.frozen?
    refute_same s1, s2
    assert_nil ENV.rehash

    with_clean_env "A" => "1", "B" => "2" do
      assert_equal({"A" => "1", "B" => "2"}.inspect, ENV.inspect)
      assert_equal [["A", "1"], ["B", "2"]], ENV.map { |pair| pair }.sort
      assert_equal [["A", "1"], ["B", "2"]], ENV.map { |k, v| [k, v] }.sort

      pairs = []
      ENV.each { |pair| pairs << pair }
      assert_equal [["A", "1"], ["B", "2"]], pairs.sort

      lambda_pairs = []
      ENV.each_pair(&lambda { |pair| lambda_pairs << pair })
      assert_equal [["A", "1"], ["B", "2"]], lambda_pairs.sort

      assert_equal 2, ENV.count
    end
  end

  def test_clone_dup_freeze
    assert_raise(TypeError) { ENV.clone }
    assert_raise(TypeError) { ENV.clone freeze: nil }
    assert_raise(TypeError) { ENV.clone freeze: true }
    assert_raise(TypeError) { ENV.clone freeze: false }
    assert_raise(ArgumentError) { ENV.clone freeze: 1 }
    assert_raise(ArgumentError) { ENV.clone freeze: FakeTrue.new }
    assert_raise(TypeError) { ENV.dup }
    assert_raise(TypeError) { ENV.freeze }
  end

  def test_store_get_and_coercions
    with_clean_env do
      v = StrLike.new("val")
      ret = ENV.store(StrLike.new("KEY"), v)
      assert_equal "val", ret
      assert_instance_of String, ret

      got = ENV[StrLike.new("KEY")]
      assert_equal "val", got
      assert got.frozen?

      assert_equal true, ENV.include?(StrLike.new("KEY"))
      assert_equal true, ENV.has_key?("KEY")
      assert_equal true, ENV.key?("KEY")
      assert_equal true, ENV.member?("KEY")
      assert_equal 1, ENV.size
      assert_equal 1, ENV.length
      assert_equal false, ENV.empty?

      ENV.clear
      assert_equal 0, ENV.size
      assert_equal true, ENV.empty?
    end
  end

  def test_assoc_rassoc_key_and_value_query
    with_clean_env "FOO" => "bar" do
      mut = +"FOO"
      pair = ENV.assoc(mut)
      assert_equal ["FOO", "bar"], pair
      assert_same mut, pair[0]
      assert pair[1].frozen?
      assert_equal ["FOO", "bar"], ENV.assoc(StrLike.new("FOO"))
      assert_nil ENV.assoc("MISSING")
      assert_raise(ArgumentError) { ENV.assoc "a\0b" }

      assert_equal ["FOO", "bar"], ENV.rassoc("bar")
      assert_equal ["FOO", "bar"], ENV.rassoc(StrLike.new("bar"))
      assert_nil ENV.rassoc(123)
      assert_nil ENV.rassoc(StrLike.new(nil))
      assert_raise(TypeError) { ENV.rassoc StrLike.new(123) }

      assert_equal "FOO", ENV.key("bar")
      assert_equal "FOO", ENV.key(StrLike.new("bar"))
      assert_nil ENV.key("nope")
      assert_raise(TypeError) { ENV.key 123 }

      assert_equal true, ENV.value?("bar")
      assert_equal true, ENV.has_value?(StrLike.new("bar"))
      assert_equal false, ENV.value?("nope")
      assert_nil ENV.value?(123)
      assert_nil ENV.value?(StrLike.new(nil))
      assert_raise(TypeError) { ENV.value? StrLike.new(123) }
    end
  end

  def test_delete_and_shift
    with_clean_env "A" => "1", "B" => "2" do
      removed = ENV.delete(StrLike.new("A"))
      assert_equal "1", removed
      assert removed.frozen?
      assert_nil ENV["A"]

      miss = StrLike.new("MISSING")
      yielded = nil
      res = ENV.delete(miss) { |k|
        yielded = k
        :fallback
      }
      assert_same miss, yielded
      assert_equal :fallback, res
      assert_raise(ArgumentError) { ENV.delete "a\0b" }

      pair = ENV.shift
      assert_equal ["B", "2"], pair
      assert pair[0].frozen?
      assert pair[1].frozen?
      assert_nil ENV.shift
    end
  end

  def test_to_h_and_conversions
    with_clean_env "A" => "1", "B" => "2" do
      assert_equal ["A", "B"], ENV.keys.sort
      assert_equal ["1", "2"], ENV.values.sort
      assert_equal [["A", "1"], ["B", "2"]], ENV.to_a.sort
      assert_equal({"A" => "1", "B" => "2"}, ENV.to_hash)
      assert_equal({"A" => "1", "B" => "2"}, ENV.to_h)
      assert_equal({"1" => "A", "2" => "B"}, ENV.invert)

      mapped = ENV.to_h { |k, v| AryLike.new([k.downcase, v.to_i]) }
      assert_equal({"a" => 1, "b" => 2}, mapped)

      assert_raise(TypeError) { ENV.to_h { |_k, _v| 123 } }
      err = assert_raise(TypeError) { ENV.to_h { |_k, _v| nil } }
      assert_equal "wrong element type nil (expected array)", err.message
      err = assert_raise(TypeError) { ENV.to_h { |_k, _v| true } }
      assert_equal "wrong element type true (expected array)", err.message
      err = assert_raise(TypeError) { ENV.to_h { |_k, _v| false } }
      assert_equal "wrong element type false (expected array)", err.message
      assert_raise(TypeError) { ENV.to_h { |_k, _v| AryLike.new 123 } }
      assert_raise(ArgumentError) { ENV.to_h { |_k, _v| [1] } }
    end
  end

  def test_enumerators_and_filtering
    with_clean_env "A" => "1", "B" => "2", "C" => "3" do
      %i[each each_pair each_key each_value delete_if keep_if reject reject! select select! filter filter!].each do |m|
        enum = ENV.public_send(m)
        assert_kind_of Enumerator, enum
        assert_equal 3, enum.size
        assert enum.inspect.include?(":#{m}>")
      end

      assert_equal({"A" => "1"}, ENV.select { |k, _| k == "A" })
      assert_equal({"A" => "1"}, ENV.filter { |k, _| k == "A" })
      assert_equal({"B" => "2", "C" => "3"}, ENV.reject { |k, _| k == "A" })

      assert_nil ENV.reject! { false }
      assert_same ENV, ENV.reject! { |k, _| k == "C" }
      assert_equal({"A" => "1", "B" => "2"}, ENV.to_h)

      assert_nil ENV.select! { true }
      assert_same ENV, ENV.filter! { |k, _| k == "A" }
      assert_equal({"A" => "1"}, ENV.to_h)

      assert_same ENV, ENV.delete_if { false }
      assert_same ENV, ENV.keep_if { |k, _| k == "A" }
      assert_equal({"A" => "1"}, ENV.to_h)
    end
  end

  def test_update_and_atomic_replace
    with_clean_env "A" => "1", "B" => "2" do
      called = false
      assert_same ENV, ENV.update(ENV) {
        called = true
        "x"
      }
      assert_equal false, called

      k = StrLike.new("A")
      seen_key = nil
      ENV.merge! HashLike.new({k => "9", "C" => "3"}) do |name, old_val, new_val|
        seen_key = name
        "#{old_val}+#{new_val}"
      end
      assert_same k, seen_key
      assert_equal({"A" => "1+9", "B" => "2", "C" => "3"}, ENV.to_h)

      # Atomicity on replace errors
      assert_raise(TypeError) { ENV.replace({"X" => "1", "BAD" => 42}) }
      assert_equal({"A" => "1+9", "B" => "2", "C" => "3"}, ENV.to_h)

      assert_raise(Errno::EINVAL) { ENV.replace({"X" => "1", "A=B" => "2"}) }
      assert_equal({"A" => "1+9", "B" => "2", "C" => "3"}, ENV.to_h)

      assert_raise(ArgumentError) { ENV.replace({"X" => "1", "A\0B" => "2"}) }
      assert_equal({"A" => "1+9", "B" => "2", "C" => "3"}, ENV.to_h)

      ENV.replace({"X" => "1", "Y" => nil})
      assert_equal({"X" => "1"}, ENV.to_h)
    end
  end

  def test_fetch_slice_except_values_at
    with_clean_env "A" => "1", "B" => "2" do
      assert_equal "1", ENV.fetch("A")
      assert_equal :def, ENV.fetch("Z", :def)
      assert_equal "Z!", ENV.fetch(StrLike.new("Z")) { |k| "#{k}!" }
      err = assert_raise(KeyError) { ENV.fetch StrLike.new("Z") }
      assert_same ENV, err.receiver
      assert_equal "Z", err.key
      assert_raise(ArgumentError) { ENV.fetch }
      assert_raise(ArgumentError) { ENV.fetch "A", 1, 2 }

      assert_equal ["2", "1"], ENV.fetch_values("B", "A")
      assert_equal ["1", "Z?"], ENV.fetch_values("A", "Z") { |k| "#{k}?" }
      assert_equal ["1", nil, "2"], ENV.values_at("A", "Z", "B")

      k = StrLike.new("A")
      assert_equal({k => "1"}, ENV.slice(k, "Z"))
      assert_equal({"B" => "2"}, ENV.except("A"))
    end
  end

  def test_encoding_behavior
    orig_internal = Encoding.default_internal
    expected_locale = (Encoding.find("locale") == Encoding::UTF_8) ? Encoding::UTF_8 : Encoding::BINARY
    with_clean_env "ASCII" => "hello", "UTF8" => "\xC3\xB8" do
      Encoding.default_internal = nil
      assert_equal expected_locale, ENV["ASCII"].encoding
      assert_equal expected_locale, ENV["UTF8"].encoding

      if expected_locale == Encoding::UTF_8
        Encoding.default_internal = Encoding::BINARY
        assert_equal Encoding::BINARY, ENV["ASCII"].encoding
        # Non-ASCII UTF-8 cannot transcode to BINARY, so it keeps locale encoding.
        assert_equal Encoding::UTF_8, ENV["UTF8"].encoding
      end

      # Raw-byte matching for rassoc/key/value? across encodings and default_internal.
      Encoding.default_internal = nil
      ENV.replace "A" => "caf\xC3\xA9"
      bin = +"caf\xC3\xA9".b
      assert_equal true, ENV.value?(bin)
      assert_equal "A", ENV.key(bin)
      r = ENV.rassoc(bin)
      assert_equal ["A", bin], r
      assert_same bin, r[1]

      Encoding.default_internal = Encoding::IBM437
      assert_equal "A", ENV.key("caf\xC3\xA9")
      assert_equal true, ENV.value?("caf\xC3\xA9")
      assert_equal ["A", "caf\xC3\xA9"], ENV.rassoc("caf\xC3\xA9")

      # Mutating filters skip keys deleted during earlier iterations.
      Encoding.default_internal = nil
      ENV.replace "A" => "1", "B" => "2"
      seen = []
      res = ENV.reject! do |k, _|
        seen << k
        ENV.delete((k == "A") ? "B" : "A") if seen.size == 1
        seen.size > 1
      end
      assert_nil res
      assert_equal 1, seen.size

      # Mutating filters delete by raw key even when default_internal transcodes the key.
      ENV.replace "c\xC3\xA9" => "1"
      Encoding.default_internal = Encoding::IBM437
      assert_same ENV, ENV.delete_if { true }
      assert_equal true, ENV.empty?
    end
  ensure
    Encoding.default_internal = orig_internal
  end
end
