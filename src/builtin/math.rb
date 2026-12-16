# frozen_string_literal: true

# Each function is a module function: public on `Math`, private when Math is
# included. The bodies follow CRuby's math.c.
module Math
  E = 2.718281828459045
  PI = 3.141592653589793

  class DomainError < StandardError
  end

  # Conversions and checks the functions share, kept off Math itself so that
  # `include Math` brings in nothing but the functions.
  module Arg
    # CRuby's `rb_num_to_dbl`: Integer, Float and Rational directly, any other
    # Numeric by `to_f`, and nothing else.
    # @frozen
    #: (untyped) -> Float
    def self.float x
      return x if x.is_a?(Float)
      return x.to_f if x.is_a?(Integer) || x.is_a?(Rational)
      unless x.is_a?(Numeric)
        desc = (x.nil? || x == true || x == false) ? x.inspect : x.class
        raise TypeError, "can't convert #{desc} into Float"
      end
      f = x.to_f
      return f if f.is_a?(Float)
      raise TypeError, "can't convert #{x.class} to Float (#{x.class}#to_f gives #{f.class})"
    end

    # CRuby's `get_double_rshift`: an Integer too big for a Float is shifted down
    # to 53 bits, and the shift comes back to be added to the log.
    # @frozen
    #: (untyped) -> [Float, Integer]
    def self.float_rshift x
      numbits = 0
      if x.is_a?(Integer) && x > 0 && (n = x.bit_length) >= 1024
        numbits = n - 53
        x >>= numbits
      end
      [float(x), numbits]
    end

    # @frozen
    #: (Float, Float, String) -> nil
    def self.check_min d, min, name
      raise DomainError, "Numerical argument is out of domain - #{name}" if d < min
      nil
    end

    # @frozen
    #: (Float, Float, Float, String) -> nil
    def self.check_range d, min, max, name
      raise DomainError, "Numerical argument is out of domain - #{name}" if d < min || max < d
      nil
    end

    # Whether `d` is negative, -0.0 included.
    # @frozen
    #: (Float) -> bool
    def self.signbit? d
      d < 0.0 || (d == 0.0 && (1.0 / d) < 0.0)
    end
  end
  private_constant :Arg

  # @frozen
  #: (untyped, untyped) -> Float
  def atan2 y, x
    dy = Arg.float(y)
    dx = Arg.float(x)
    if dx == 0.0 && dy == 0.0
      return dy unless Arg.signbit?(dx)
      return Arg.signbit?(dy) ? -PI : PI
    end
    Primitive.rb_math_atan2(dy, dx)
  end

  # @frozen
  #: (untyped) -> Float
  def cos x
    Primitive.rb_math_cos(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def sin x
    Primitive.rb_math_sin(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def tan x
    Primitive.rb_math_tan(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def acos x
    d = Arg.float(x)
    Arg.check_range(d, -1.0, 1.0, "acos")
    Primitive.rb_math_acos(d)
  end

  # @frozen
  #: (untyped) -> Float
  def asin x
    d = Arg.float(x)
    Arg.check_range(d, -1.0, 1.0, "asin")
    Primitive.rb_math_asin(d)
  end

  # @frozen
  #: (untyped) -> Float
  def atan x
    Primitive.rb_math_atan(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def cosh x
    Primitive.rb_math_cosh(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def sinh x
    Primitive.rb_math_sinh(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def tanh x
    Primitive.rb_math_tanh(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def acosh x
    d = Arg.float(x)
    Arg.check_min(d, 1.0, "acosh")
    Primitive.rb_math_acosh(d)
  end

  # @frozen
  #: (untyped) -> Float
  def asinh x
    Primitive.rb_math_asinh(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def atanh x
    d = Arg.float(x)
    Arg.check_range(d, -1.0, 1.0, "atanh")
    return -Float::INFINITY if d == -1.0
    return Float::INFINITY if d == 1.0
    Primitive.rb_math_atanh(d)
  end

  # @frozen
  #: (untyped) -> Float
  def exp x
    Primitive.rb_math_exp(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def expm1 x
    Primitive.rb_math_expm1(Arg.float(x))
  end

  # @frozen
  #: (untyped, ?untyped) -> Float
  def log x, base = (no_base = true
                     nil)
    d, numbits = Arg.float_rshift(x)
    Arg.check_min(d, 0.0, "log")
    if no_base
      return -Float::INFINITY if d == 0.0
      return Primitive.rb_math_log(d, numbits)
    end
    b, numbits_2 = Arg.float_rshift(base)
    Arg.check_min(b, 0.0, "log")
    if d == 0.0
      return (b == 0.0) ? Float::NAN : -Float::INFINITY
    elsif b == 0.0
      return -0.0
    end
    log2_b = Primitive.rb_math_log2(b)
    Primitive.rb_math_log2(d) / log2_b + (numbits - numbits_2) / log2_b
  end

  # @frozen
  #: (untyped) -> Float
  def log2 x
    d, numbits = Arg.float_rshift(x)
    Arg.check_min(d, 0.0, "log2")
    return -Float::INFINITY if d == 0.0
    Primitive.rb_math_log2(d) + numbits
  end

  # @frozen
  #: (untyped) -> Float
  def log10 x
    d, numbits = Arg.float_rshift(x)
    Arg.check_min(d, 0.0, "log10")
    return -Float::INFINITY if d == 0.0
    Primitive.rb_math_log10(d) + numbits * Primitive.rb_math_log10(2.0)
  end

  # @frozen
  #: (untyped) -> Float
  def log1p x
    d, numbits = Arg.float_rshift(x)
    # Too big for 1 to make a difference to the Float.
    return log(x + 1) if numbits != 0
    Arg.check_min(d, -1.0, "log1p")
    return -Float::INFINITY if d == -1.0
    Primitive.rb_math_log1p(d)
  end

  # @frozen
  #: (untyped) -> (Float | Complex)
  def sqrt x
    if x.is_a?(Complex)
      neg = x.imaginary.is_a?(Float) ? Arg.signbit?(x.imaginary) : x.imaginary < 0
      re = Arg.float(x.real)
      d = Arg.float(x.abs)
      im = Primitive.rb_math_sqrt((d - re) / 2.0)
      re = Primitive.rb_math_sqrt((d + re) / 2.0)
      return Complex(re, neg ? -im : im)
    end
    d = Arg.float(x)
    Arg.check_min(d, 0.0, "sqrt")
    return 0.0 if d == 0.0
    Primitive.rb_math_sqrt(d)
  end

  # @frozen
  #: (untyped) -> Float
  def cbrt x
    Primitive.rb_math_cbrt(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> [Float, Integer]
  def frexp x
    Primitive.rb_math_frexp(Arg.float(x))
  end

  # @frozen
  #: (untyped, untyped) -> Float
  def ldexp x, n
    d = Arg.float(x)
    e = Primitive.coerce_to(n, :long)
    if e < -2147483648 || e > 2147483647
      raise RangeError, "integer #{e} too big to convert to 'int'"
    end
    Primitive.rb_float_ldexp(d, e)
  end

  # @frozen
  #: (untyped, untyped) -> Float
  def hypot x, y
    Primitive.rb_math_hypot(Arg.float(x), Arg.float(y))
  end

  # @frozen
  #: (untyped) -> Float
  def erf x
    Primitive.rb_math_erf(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def erfc x
    Primitive.rb_math_erfc(Arg.float(x))
  end

  # @frozen
  #: (untyped) -> Float
  def gamma x
    d = Arg.float(x)
    if d.infinite?
      raise DomainError, "Numerical argument is out of domain - gamma" if d < 0
      return Float::INFINITY
    end
    return Arg.signbit?(d) ? -Float::INFINITY : Float::INFINITY if d == 0.0
    if !d.nan? && d == d.floor
      Arg.check_min(d, 0.0, "gamma")
      # (n-1)!, exactly, while it fits in a Float: CRuby's fact_table.
      if d <= 23.0
        f = 1
        i = d.to_i - 1
        while i > 1
          f *= i
          i -= 1
        end
        return f.to_f
      end
    end
    Primitive.rb_math_tgamma(d)
  end

  # @frozen
  #: (untyped) -> [Float, Integer]
  def lgamma x
    d = Arg.float(x)
    if d.infinite?
      raise DomainError, "Numerical argument is out of domain - lgamma" if d < 0
      return [Float::INFINITY, 1]
    end
    return [Float::INFINITY, Arg.signbit?(d) ? -1 : 1] if d == 0.0
    Primitive.rb_math_lgamma(d)
  end

  module_function :atan2, :cos, :sin, :tan, :acos, :asin, :atan, :cosh, :sinh, :tanh,
    :acosh, :asinh, :atanh, :exp, :expm1, :log, :log2, :log10, :log1p, :sqrt, :cbrt,
    :frexp, :ldexp, :hypot, :erf, :erfc, :gamma, :lgamma
end
