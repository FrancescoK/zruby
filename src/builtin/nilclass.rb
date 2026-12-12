class NilClass
  class << self
    undef_method :new if method_defined?(:new)
  end

  # @frozen
  #: () -> fix
  def to_i
    0
  end

  # @frozen
  #: () -> Array
  def to_a
    []
  end

  # @frozen
  #: () -> Float
  def to_f
    0.0
  end

  # @frozen
  #: () -> Hash
  def to_h
    {}
  end

  # @frozen
  #: () -> Rational
  def to_r
    Primitive.rb_rational_raw(0, 1)
  end

  # @frozen
  #: (?untyped) -> Rational
  def rationalize eps = nil
    to_r
  end

  # @frozen
  #: () -> Complex
  def to_c
    Primitive.rb_complex_raw(0, 0)
  end

  #: (untyped) -> nil
  def =~ other
    nil
  end

  # @frozen
  #: () -> true
  def nil?
    true
  end

  # @frozen
  #: () -> String
  def to_s
    "".freeze
  end

  # @frozen
  #: () -> String
  def inspect
    "nil"
  end

  #: (untyped) -> false
  def &(obj)
    false
  end

  #: (untyped) -> bool
  def |(obj)
    obj ? true : false
  end

  alias ^ |
end

class TrueClass
  class << self
    undef_method :new if method_defined?(:new)
  end

  # @frozen
  #: () -> String
  def to_s
    "true".freeze
  end

  alias inspect to_s

  #: (untyped) -> bool
  def &(obj)
    obj ? true : false
  end

  #: (untyped) -> true
  def |(obj)
    true
  end

  #: (untyped) -> bool
  def ^(obj)
    obj ? false : true
  end
end

class FalseClass
  class << self
    undef_method :new if method_defined?(:new)
  end

  # @frozen
  #: () -> String
  def to_s
    "false".freeze
  end

  alias inspect to_s

  #: (untyped) -> false
  def &(obj)
    false
  end

  #: (untyped) -> bool
  def |(obj)
    obj ? true : false
  end

  alias ^ |
end

class Object
  # @frozen
  #: () -> bool
  def nil?
    false
  end
end
