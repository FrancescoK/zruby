# frozen_string_literal: true

class << ENV
  include Enumerable

  # @frozen
  #: (untyped) -> String?
  def [] name
    raw = Primitive.rb_env_get(Primitive.coerce_to(name, :str))
    raw.nil? ? nil : env_str(raw)
  end

  # @frozen
  #: (untyped, untyped) -> untyped
  def []= name, value
    key = Primitive.coerce_to(name, :str)
    val = value.nil? ? nil : Primitive.coerce_to(value, :str)
    Primitive.rb_env_set key, val
  end

  alias store []=

  # @frozen
  #: (untyped) -> bool
  def include? name
    Primitive.rb_env_has_key Primitive.coerce_to(name, :str)
  end

  alias has_key? include?
  alias key? include?
  alias member? include?

  # @frozen
  #: () -> Integer
  def size
    Primitive.rb_env_size
  end

  alias length size

  # @frozen
  #: () -> bool
  def empty?
    Primitive.rb_env_size == 0
  end

  # @frozen
  #: () -> self
  def clear
    Primitive.rb_env_clear
    self
  end

  # @frozen
  #: () -> nil
  def rehash
    nil
  end

  # @frozen
  #: () -> String
  def to_s
    +"ENV"
  end

  # @frozen
  #: () -> String
  def inspect
    to_h.inspect
  end

  # @frozen
  #: (?freeze: untyped) -> bot
  def clone freeze: nil
    unless freeze.nil? || freeze.equal?(true) || freeze.equal?(false)
      raise ArgumentError, "unexpected value for freeze: #{freeze.class}"
    end
    raise TypeError, "Cannot clone ENV, use ENV.to_h to get a copy of ENV as a hash"
  end

  # @frozen
  #: () -> bot
  def dup
    raise TypeError, "Cannot dup ENV, use ENV.to_h to get a copy of ENV as a hash"
  end

  # @frozen
  #: () -> bot
  def freeze
    raise TypeError, "cannot freeze ENV"
  end

  # @frozen
  #: (untyped) -> Array[String]?
  def assoc name
    key = Primitive.coerce_to(name, :str)
    val = Primitive.rb_env_get(key)
    val.nil? ? nil : [key, env_str(val)]
  end

  # @frozen
  #: (untyped) -> Array[String]?
  def rassoc value
    target = String.try_convert(value)
    return nil if target.nil?
    k = key(target)
    k.nil? ? nil : [k, target]
  end

  # @frozen
  #: (untyped) -> String?
  def key value
    target = Primitive.coerce_to(value, :str)
    target_enc = target.encoding
    raw = Primitive.rb_env_pairs
    i = 0
    while i < raw.length
      return env_str(raw[i]) if raw[i + 1].force_encoding(target_enc) == target
      i += 2
    end
    nil
  end

  # @frozen
  #: (untyped) -> bool?
  def value? value
    target = String.try_convert(value)
    return nil if target.nil?
    target_enc = target.encoding
    raw = Primitive.rb_env_pairs
    i = 1
    while i < raw.length
      return true if raw[i].force_encoding(target_enc) == target
      i += 2
    end
    false
  end

  alias has_value? value?

  # @frozen
  #: () -> Array[String]
  def keys
    locale = Encoding.find("locale")
    internal = Encoding.default_internal
    raw = Primitive.rb_env_pairs
    out = []
    i = 0
    while i < raw.length
      out << env_str(raw[i], locale, internal)
      i += 2
    end
    out
  end

  # @frozen
  #: () -> Array[String]
  def values
    locale = Encoding.find("locale")
    internal = Encoding.default_internal
    raw = Primitive.rb_env_pairs
    out = []
    i = 1
    while i < raw.length
      out << env_str(raw[i], locale, internal)
      i += 2
    end
    out
  end

  # @frozen
  #: () -> Array[Array[String]]
  def to_a
    out = []
    each_snapshot_pair { |k, v| out << [k, v] }
    out
  end

  # @frozen
  #: () -> Hash[String, String]
  def to_hash
    h = {}
    each_snapshot_pair { |k, v| h[k] = v }
    h
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> Hash[untyped, untyped]
  def to_h
    return to_hash unless block_given?
    h = {}
    each_snapshot_pair do |k, v|
      pair = yield(k, v)
      ary = Array.try_convert(pair)
      if ary.nil?
        name = (pair.nil? || pair.equal?(true) || pair.equal?(false)) ? pair.inspect : pair.class
        raise TypeError, "wrong element type #{name} (expected array)"
      end
      raise ArgumentError, "element has wrong array length (expected 2, was #{ary.length})" unless ary.length.equal?(2)
      h[ary[0]] = ary[1]
    end
    h
  end

  # @frozen
  #: () -> Hash[String, String]
  def invert
    to_hash.invert
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def each_pair
    return to_enum(__callee__) { size } unless block_given?
    locale = Encoding.find("locale")
    internal = Encoding.default_internal
    raw = Primitive.rb_env_pairs
    i = 0
    while i < raw.length
      Primitive.yield_pair env_str(raw[i], locale, internal), env_str(raw[i + 1], locale, internal)
      i += 2
    end
    self
  end

  alias each each_pair

  # @frozen
  #: () ?{ (String) -> untyped } -> untyped
  def each_key
    return to_enum(__callee__) { size } unless block_given?
    keys.each { |k| yield k }
    self
  end

  # @frozen
  #: () ?{ (String) -> untyped } -> untyped
  def each_value
    return to_enum(__callee__) { size } unless block_given?
    values.each { |v| yield v }
    self
  end

  # @frozen
  #: () -> Array[String]?
  def shift
    pair = Primitive.rb_env_shift
    return nil if pair.nil?
    pair[0] = env_str(pair[0])
    pair[1] = env_str(pair[1])
    pair
  end

  # @frozen
  #: (untyped) ?{ (untyped) -> untyped } -> untyped
  def delete name
    key = Primitive.coerce_to(name, :str)
    raw = Primitive.rb_env_delete(key)
    if raw.nil?
      return yield(name) if block_given?
      return nil
    end
    env_str raw
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def delete_if
    return to_enum(__callee__) { size } unless block_given?
    each_snapshot_entry do |raw_k, k, v|
      Primitive.rb_env_set raw_k, nil if yield(k, v)
    end
    self
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def keep_if
    return to_enum(__callee__) { size } unless block_given?
    each_snapshot_entry do |raw_k, k, v|
      Primitive.rb_env_set raw_k, nil unless yield(k, v)
    end
    self
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def reject
    return to_enum(__callee__) { size } unless block_given?
    h = {}
    each_snapshot_pair do |k, v|
      h[k] = v unless yield(k, v)
    end
    h
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def reject!
    return to_enum(__callee__) { size } unless block_given?
    changed = false
    each_snapshot_entry do |raw_k, k, v|
      if yield(k, v)
        Primitive.rb_env_set raw_k, nil
        changed = true
      end
    end
    changed ? self : nil
  end

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def select
    return to_enum(__callee__) { size } unless block_given?
    h = {}
    each_snapshot_pair do |k, v|
      h[k] = v if yield(k, v)
    end
    h
  end

  alias filter select

  # @frozen
  #: () ?{ (String, String) -> untyped } -> untyped
  def select!
    return to_enum(__callee__) { size } unless block_given?
    changed = false
    each_snapshot_entry do |raw_k, k, v|
      unless yield(k, v)
        Primitive.rb_env_set raw_k, nil
        changed = true
      end
    end
    changed ? self : nil
  end

  alias filter! select!

  # @frozen
  #: (*untyped) ?{ (untyped, String, untyped) -> untyped } -> self
  def update *hashes
    resolve = block_given?
    hashes.each do |hash|
      next if hash.equal?(self)
      Primitive.coerce_to(hash, :hash).each do |name, value|
        if resolve
          old = self[name]
          value = yield(name, old, value) unless old.nil?
        end
        self[name] = value
      end
    end
    self
  end

  alias merge! update

  # @frozen
  #: (untyped) -> self
  def replace hash
    return self if hash.equal?(self)
    h = Primitive.coerce_to(hash, :hash)
    pairs = []
    h.each do |k, v|
      pairs << Primitive.coerce_to(k, :str)
      pairs << (v.nil? ? nil : Primitive.coerce_to(v, :str))
    end
    Primitive.rb_env_replace pairs
    self
  end

  # @frozen
  #: (*untyped) ?{ (String) -> untyped } -> untyped
  def fetch *args
    unless args.size == 1 || args.size == 2
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)"
    end
    warn "block supersedes default value argument", uplevel: 0 if block_given? && args.size == 2
    key = Primitive.coerce_to(args[0], :str)
    raw = Primitive.rb_env_get(key)
    return env_str(raw) unless raw.nil?
    return yield(key) if block_given?
    raise KeyError.new("key not found: #{key.inspect}", receiver: self, key: key) if args.size == 1
    args[1]
  end

  # @frozen
  #: (*untyped) ?{ (String) -> untyped } -> Array[untyped]
  def fetch_values *names, &block
    names.map { |name| fetch(name, &block) }
  end

  # @frozen
  #: (*untyped) -> Array[String?]
  def values_at *names
    names.map { |name| self[name] }
  end

  # @frozen
  #: (*untyped) -> Hash[untyped, String]
  def slice *names
    h = {}
    names.each do |name|
      key = Primitive.coerce_to(name, :str)
      raw = Primitive.rb_env_get(key)
      h[name] = env_str(raw) unless raw.nil?
    end
    h
  end

  # @frozen
  #: (*untyped) -> Hash[String, String]
  def except *names
    to_hash.except(*names)
  end

  private

  # @frozen
  #: (String, ?Encoding, ?Encoding?) -> String
  def env_str s, locale = Encoding.find("locale"), internal = Encoding.default_internal
    enc = (locale == Encoding::UTF_8) ? Encoding::UTF_8 : Encoding::BINARY
    s.force_encoding enc
    if internal && locale != Encoding::BINARY && locale != internal
      begin
        s = s.encode(internal, locale)
      rescue Encoding::UndefinedConversionError, Encoding::InvalidByteSequenceError, Encoding::ConverterNotFoundError
        # Keep the locale-encoded string when transcoding fails.
      end
    end
    s.freeze
  end

  # @frozen
  #: () { (String, String) -> untyped } -> void
  def each_snapshot_pair
    locale = Encoding.find("locale")
    internal = Encoding.default_internal
    raw = Primitive.rb_env_pairs
    i = 0
    while i < raw.length
      yield env_str(raw[i], locale, internal), env_str(raw[i + 1], locale, internal)
      i += 2
    end
  end

  # @frozen
  #: () { (String, String, String) -> untyped } -> void
  def each_snapshot_entry
    locale = Encoding.find("locale")
    internal = Encoding.default_internal
    raw = Primitive.rb_env_pairs
    i = 0
    while i < raw.length
      raw_k = raw[i]
      if Primitive.rb_env_has_key(raw_k)
        yield raw_k, env_str(raw_k, locale, internal), env_str(raw[i + 1], locale, internal)
      end
      i += 2
    end
  end
end
