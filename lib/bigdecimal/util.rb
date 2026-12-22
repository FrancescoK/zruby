# frozen_string_literal: true

require "bigdecimal"

class Integer
  def to_d
    BigDecimal(self)
  end
end

class Float
  def to_d precision = 0
    BigDecimal(self, precision)
  end
end

class String
  def to_d
    BigDecimal.interpret_loosely(self)
  end
end

class BigDecimal
  def to_digits
    to_s("F")
  end

  def to_d
    self
  end
end

class Rational
  def to_d precision = 0
    BigDecimal(self, precision)
  end
end

class Complex
  def to_d precision = 0
    BigDecimal(self) unless imag.zero?
    BigDecimal(real, precision)
  end
end

class NilClass
  def to_d
    BigDecimal(0)
  end
end
