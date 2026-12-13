# frozen_string_literal: true

module Math
  E = 2.718281828459045
  PI = 3.141592653589793

  class DomainError < StandardError
  end

  # @frozen
  #: (Integer | Float) -> Float
  def self.sqrt x
    raise DomainError, "Numerical argument is out of domain - sqrt" if x < 0
    x ** 0.5
  end

  # @frozen
  #: (Numeric) -> Float
  def self.cos x
    Primitive.rb_math_cos(Float(x))
  end

  # @frozen
  #: (Numeric) -> Float
  def self.sin x
    Primitive.rb_math_sin(Float(x))
  end

  # @frozen
  #: (Numeric, Numeric) -> Float
  def self.atan2 y, x
    Primitive.rb_math_atan2(Float(y), Float(x))
  end

  # @frozen
  #: (Numeric) -> Float
  def self.exp x
    Primitive.rb_math_exp(Float(x))
  end

  # @frozen
  #: (Numeric, ?Numeric) -> Float
  def self.log x, base = (no_base = true; nil)
    d, numbits = log_split(x)
    if no_base
      return -Float::INFINITY if d == 0.0
      return Primitive.rb_math_log(d, numbits)
    end
    b, numbits_2 = log_split(base)
    if d == 0.0
      return b == 0.0 ? Float::NAN : -Float::INFINITY
    elsif b == 0.0
      return -0.0
    end
    log2_b = Primitive.rb_math_log2(b)
    Primitive.rb_math_log2(d) / log2_b + (numbits - numbits_2) / log2_b
  end

  # CRuby's `math_log_split`: an Integer too big for a Float is shifted down
  # to 53 bits, and the shift comes back to be added to the log.
  # @frozen
  #: (Numeric) -> [Float, Integer]
  def self.log_split x
    numbits = 0
    if x.is_a?(Integer) && x > 0 && (n = x.bit_length) >= 1024
      numbits = n - 53
      x >>= numbits
    end
    d = Float(x)
    raise DomainError, 'Numerical argument is out of domain - "log"' if d < 0.0
    [d, numbits]
  end
  private_class_method :log_split
end
