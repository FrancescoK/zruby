# frozen_string_literal: true

class BigDecimal < Numeric
  VERSION = "4.1.4"
  BASE = 1_000_000_000

  EXCEPTION_INFINITY = 0x01
  EXCEPTION_OVERFLOW = 0x01
  EXCEPTION_NaN = 0x02
  EXCEPTION_UNDERFLOW = 0x04
  EXCEPTION_ZERODIVIDE = 0x10
  EXCEPTION_ALL = 0xff

  ROUND_MODE = 0x100
  ROUND_UP = 1
  ROUND_DOWN = 2
  ROUND_HALF_UP = 3
  ROUND_HALF_DOWN = 4
  ROUND_CEILING = 5
  ROUND_FLOOR = 6
  ROUND_HALF_EVEN = 7

  SIGN_NaN = 0
  SIGN_POSITIVE_ZERO = 1
  SIGN_NEGATIVE_ZERO = -1
  SIGN_POSITIVE_FINITE = 2
  SIGN_NEGATIVE_FINITE = -2
  SIGN_POSITIVE_INFINITE = 3
  SIGN_NEGATIVE_INFINITE = -3

  DOUBLE_FIG = 16
  MAX_EXP = 0x7fff_ffff_ffff_ffff
  POW10 = Array.new(19) { |i| 10 ** i }.freeze
  ROUND_MODE_MAP = {
    ROUND_UP => ROUND_UP,
    :up => ROUND_UP,
    ROUND_DOWN => ROUND_DOWN,
    :down => ROUND_DOWN,
    :truncate => ROUND_DOWN,
    ROUND_HALF_UP => ROUND_HALF_UP,
    :half_up => ROUND_HALF_UP,
    :default => ROUND_HALF_UP,
    ROUND_HALF_DOWN => ROUND_HALF_DOWN,
    :half_down => ROUND_HALF_DOWN,
    ROUND_CEILING => ROUND_CEILING,
    :ceiling => ROUND_CEILING,
    :ceil => ROUND_CEILING,
    ROUND_FLOOR => ROUND_FLOOR,
    :floor => ROUND_FLOOR,
    ROUND_HALF_EVEN => ROUND_HALF_EVEN,
    :half_even => ROUND_HALF_EVEN,
    :banker => ROUND_HALF_EVEN,
  }.freeze
  private_constant :DOUBLE_FIG, :MAX_EXP, :POW10, :ROUND_MODE_MAP

  STRICT_NUM_RE = /\A([+-]?)(?:(\d+(?:_\d+)*)(?:\.(\d+(?:_\d+)*)?)?|\.(\d+(?:_\d+)*))(?:([eEdD])([+-]?\d+(?:_\d+)*))?\z/
  LOOSE_NUM_RE = /\A([+-]?)(?:(\d+(?:_\d+)*)(?:\.(\d+(?:_\d+)*)?)?|\.(\d+(?:_\d+)*))(?:([eEdD])([+-]?\d+(?:_\d+)*))?/
  private_constant :STRICT_NUM_RE, :LOOSE_NUM_RE

  class << self
    undef_method :new

    def double_fig
      DOUBLE_FIG
    end

    def limit digits = nil
      cur = Thread.current.thread_variable_get(:"BigDecimal.limit") || 0
      return cur if digits.nil?
      n = Internal.coerce_int(digits)
      raise ArgumentError, "Negative limit" if n < 0
      Thread.current.thread_variable_set(:"BigDecimal.limit", n)
      cur
    end

    def mode which, value = nil
      w = Internal.coerce_int(which)
      if w == ROUND_MODE
        cur = Thread.current.thread_variable_get(:"BigDecimal.round_mode") || ROUND_HALF_UP
        return cur if value.nil?
        m = Internal.resolve_round_mode(value)
        Thread.current.thread_variable_set(:"BigDecimal.round_mode", m)
        return m
      end

      if w == 0 || (w & ~EXCEPTION_ALL) != 0
        raise TypeError, "invalid mode"
      end

      flags = Thread.current.thread_variable_get(:"BigDecimal.exception_mode") || 0
      return flags & w if value.nil?

      if value
        flags |= w
      else
        flags &= ~w
      end
      Thread.current.thread_variable_set(:"BigDecimal.exception_mode", flags)
      flags
    end

    def save_limit
      old = limit
      yield
    ensure
      limit(old)
    end

    def save_rounding_mode
      old = mode(ROUND_MODE)
      yield
    ensure
      mode(ROUND_MODE, old)
    end

    def save_exception_mode
      old = mode(EXCEPTION_ALL)
      yield
    ensure
      mode(EXCEPTION_ALL, false)
      mode(old, true) if old != 0
    end

    def _load str
      str = String.try_convert(str) || raise(TypeError, "no implicit conversion of #{str.class} into String")
      idx = str.index(":")
      raise TypeError, "load failed: invalid character in the marshaled string" unless idx
      val = str[(idx + 1)..]
      Internal.from_string(val, 0, true)
    end

    def interpret_loosely str
      unless str.is_a?(String)
        converted = String.try_convert(str)
        raise TypeError, "no implicit conversion of #{str.class} into String" unless converted
        str = converted
      end
      s = str.lstrip
      if /\A(NaN|[+-]?Infinity)\s*\z/.match?(s)
        return Internal.from_string(s, 0, true)
      end
      m = LOOSE_NUM_RE.match(s)
      unless m
        return s.start_with?("-") ? NEG_ZERO : ZERO
      end
      Internal.build_from_match(m)
    end

    def _raw sign, digits, ndigits, exp
      obj = allocate
      obj.send(:_init, sign, digits, ndigits, exp)
      obj.freeze
    end
  end

  def _init sign, digits, ndigits, exp
    @sign = sign
    @digits = digits
    @ndigits = ndigits
    @exp = exp
  end
  private :_init

  NAN = _raw(SIGN_NaN, 0, 0, 0)
  INFINITY = _raw(SIGN_POSITIVE_INFINITE, 0, 0, 0)
  NEG_INFINITY = _raw(SIGN_NEGATIVE_INFINITE, 0, 0, 0)
  ZERO = _raw(SIGN_POSITIVE_ZERO, 0, 0, 0)
  NEG_ZERO = _raw(SIGN_NEGATIVE_ZERO, 0, 0, 0)
  ONE = _raw(SIGN_POSITIVE_FINITE, 1, 1, 1)
  NEG_ONE = _raw(SIGN_NEGATIVE_FINITE, 1, 1, 1)
  private_constant :NEG_INFINITY, :ZERO, :NEG_ZERO, :ONE, :NEG_ONE

  module Internal
    EXTRA_PREC = 16

    def self.pow10 k
      k < 19 ? POW10[k] : 10 ** k
    end

    def self.pow10_mod k, mod
      return 0 if mod == 1
      res = 1
      base = 10 % mod
      e = k
      while e > 0
        res = (res * base) % mod if e.odd?
        base = (base * base) % mod
        e >>= 1
      end
      res
    end

    def self.digit_count n
      if n < 1_000_000_000_000_000_000
        lo = 1
        hi = 18
        while lo < hi
          mid = (lo + hi) >> 1
          if n >= POW10[mid]
            lo = mid + 1
          else
            hi = mid
          end
        end
        lo
      else
        n.to_s.bytesize
      end
    end

    def self.coerce_int v
      return v if v.is_a?(Integer)
      if v.respond_to?(:to_int)
        i = v.to_int
        return i if i.is_a?(Integer)
        raise TypeError, "can't convert #{v.class} to Integer"
      end
      raise TypeError, "no implicit conversion of #{v.class} into Integer"
    end

    def self.resolve_round_mode val
      m = ROUND_MODE_MAP[val]
      return m if m
      if val.is_a?(Symbol)
        raise ArgumentError, "invalid rounding mode (#{val})"
      elsif val.is_a?(Integer)
        raise TypeError, "invalid rounding mode"
      else
        raise ArgumentError, "invalid rounding mode (#{val})"
      end
    end

    def self.current_round_mode
      Thread.current.thread_variable_get(:"BigDecimal.round_mode") || ROUND_HALF_UP
    end

    def self.exception_flags
      Thread.current.thread_variable_get(:"BigDecimal.exception_mode") || 0
    end

    def self.nan_computation_result
      if (exception_flags & EXCEPTION_NaN) != 0
        raise FloatDomainError, "Computation results to 'NaN'"
      end
      NAN
    end

    def self.infinity_computation_result neg = false
      if (exception_flags & EXCEPTION_INFINITY) != 0
        raise FloatDomainError, "Computation results in 'Infinity'"
      end
      neg ? NEG_INFINITY : INFINITY
    end

    def self.overflow_computation_result neg = false
      if (exception_flags & EXCEPTION_OVERFLOW) != 0
        raise FloatDomainError, "Exponent overflow"
      end
      neg ? NEG_INFINITY : INFINITY
    end

    def self.underflow_computation_result neg = false
      if (exception_flags & EXCEPTION_UNDERFLOW) != 0
        raise FloatDomainError, "Exponent underflow"
      end
      neg ? NEG_ZERO : ZERO
    end

    def self.zerodivide_computation_result neg = false
      if (exception_flags & EXCEPTION_ZERODIVIDE) != 0
        raise FloatDomainError, "Divide by zero"
      end
      neg ? NEG_INFINITY : INFINITY
    end

    def self.make_finite sign, digits, lsd_exp
      return sign < 0 ? NEG_ZERO : ZERO if digits == 0
      nd = digit_count(digits)
      exp = lsd_exp + nd
      make_norm(sign, digits, nd, exp)
    end

    def self.make_norm sign, digits, nd, exp
      return sign < 0 ? NEG_ZERO : ZERO if digits == 0
      while (digits % 1_000_000_000) == 0
        digits /= 1_000_000_000
        nd -= 9
      end
      while (digits % 10) == 0
        digits /= 10
        nd -= 1
      end
      if exp > MAX_EXP
        return overflow_computation_result(sign < 0)
      elsif exp < -MAX_EXP
        return underflow_computation_result(sign < 0)
      end
      BigDecimal._raw(sign < 0 ? SIGN_NEGATIVE_FINITE : SIGN_POSITIVE_FINITE, digits, nd, exp)
    end

    def self.should_round_up? sign, q, r, scale, mode
      return false if r == 0
      case mode
      when ROUND_UP
        true
      when ROUND_DOWN
        false
      when ROUND_CEILING
        sign > 0
      when ROUND_FLOOR
        sign < 0
      when ROUND_HALF_UP
        r * 2 >= scale
      when ROUND_HALF_DOWN
        r * 2 > scale
      when ROUND_HALF_EVEN
        cmp = (r * 2) <=> scale
        cmp > 0 || (cmp == 0 && q.odd?)
      else
        raise ArgumentError, "invalid rounding mode"
      end
    end

    def self.round_sig sign, digits, nd, exp, prec, mode = nil
      return make_norm(sign, digits, nd, exp) if prec <= 0 || prec >= nd
      mode ||= current_round_mode
      drop = nd - prec
      scale = pow10(drop)
      q, r = digits.divmod(scale)
      if should_round_up?(sign, q, r, scale, mode)
        q += 1
        if q == pow10(prec)
          return make_norm(sign, 1, 1, exp + 1)
        end
      end
      make_norm(sign, q, prec, exp)
    end

    def self.build_from_match m
      sign_str = m[1]
      int_str = m[2]
      frac_str = m[3] || m[4]
      exp_str = m[6]
      neg = sign_str == "-"

      int_clean = int_str ? int_str.delete("_") : ""
      frac_clean = frac_str ? frac_str.delete("_") : ""
      all_digits = int_clean + frac_clean
      all_digits = all_digits.sub(/\A0+/, "")
      if all_digits.empty?
        return neg ? NEG_ZERO : ZERO
      end

      exp_val = exp_str ? exp_str.delete("_").to_i : 0
      lsd_exp = exp_val - frac_clean.bytesize
      digits_int = all_digits.to_i
      make_finite(neg ? -1 : 1, digits_int, lsd_exp)
    end

    def self.from_string str, prec, exception
      s = str.strip
      case s
      when "NaN"
        return nan_computation_result
      when "Infinity", "+Infinity"
        return infinity_computation_result(false)
      when "-Infinity"
        return infinity_computation_result(true)
      end

      m = STRICT_NUM_RE.match(s)
      unless m
        return nil unless exception
        raise ArgumentError, "invalid value for BigDecimal(): #{str.inspect}"
      end
      build_from_match(m)
    end

    def self.from_float f, prec, has_prec, exception
      if has_prec && prec > Float::DIG + 1
        return nil unless exception
        raise ArgumentError, "precision too large."
      end
      return nan_computation_result if f.nan?
      if f.infinite?
        return infinity_computation_result(f < 0)
      end
      if f == 0.0
        neg = (1.0 / f) < 0
        return neg ? NEG_ZERO : ZERO
      end
      bd = from_string(f.to_s, 0, true)
      if prec > 0 && prec < bd.n_significant_digits
        bd = round_sig(bd.sign, bd.send(:_digits), bd.n_significant_digits, bd.exponent, prec, current_round_mode)
      end
      bd
    end

    def self.from_rational r, prec, has_prec, exception
      unless has_prec
        return nil unless exception
        raise ArgumentError, "can't omit precision for a Rational."
      end
      num = from_integer(r.numerator)
      den = from_integer(r.denominator)
      num.div(den, prec)
    end

    def self.from_integer i
      return ZERO if i == 0
      neg = i < 0
      make_finite(neg ? -1 : 1, neg ? -i : i, 0)
    end

    def self.coerce_validate_prec prec, method_name, accept_zero: false
      p = coerce_int(prec)
      if accept_zero
        raise ArgumentError, "Negative precision for #{method_name}" if p < 0
      else
        raise ArgumentError, "Zero or negative precision for #{method_name}" if p <= 0
      end
      p
    end

    def self.coerce_to_bigdecimal x, prec, method_name
      case x
      when BigDecimal
        x
      when Integer
        from_integer(x)
      when Float
        from_float(x, 0, false, true)
      when Rational
        from_rational(x, [prec, 2 * DOUBLE_FIG].max, true, true)
      else
        raise ArgumentError, "#{x.inspect} can't be coerced into BigDecimal"
      end
    end

    def self.coerce_prec self_bd, prec = 0
      if prec > 0
        prec > 2 * DOUBLE_FIG ? prec : 2 * DOUBLE_FIG
      else
        [self_bd.n_significant_digits, DOUBLE_FIG].max + DOUBLE_FIG
      end
    end

    def self.rational_coerce_prec_for_addsub self_bd, r, prec
      base = coerce_prec(self_bd, prec)
      return base if prec == 0 || !self_bd.finite? || self_bd.zero?

      num_bits = r.numerator.abs.bit_length
      return base if num_bits == 0
      den_bits = r.denominator.bit_length

      log10_2 = 0.30102999566398120
      r_exp_min = ((num_bits - den_bits - 1) * log10_2).floor + 1
      r_exp_max = ((num_bits - den_bits + 1) * log10_2).floor + 1
      a_exp = self_bd.exponent
      return base if r_exp_max < a_exp - 1 || r_exp_min > a_exp + 1

      den_digits = (den_bits * log10_2).ceil
      cancel_prec = r_exp_max + self_bd.scale + den_digits + prec + 9
      cancel_prec > base ? cancel_prec : base
    end

    def self.coerce_operand x, self_bd, prec = 0, addsub: false
      case x
      when BigDecimal
        x
      when Integer
        from_integer(x)
      when Float
        from_float(x, 0, false, true)
      when Rational
        r_prec = addsub ? rational_coerce_prec_for_addsub(self_bd, x, prec) : coerce_prec(self_bd, prec)
        from_rational(x, r_prec, true, true)
      else
        nil
      end
    end

    def self.newton_loop prec, initial_precision: DOUBLE_FIG / 2, safe_margin: 2
      precs = []
      while prec > initial_precision
        precs << prec
        prec = (precs.last + 1) / 2 + safe_margin
      end
      precs.reverse_each do |p|
        yield p
      end
    end

    def self.float_log x
      Math.log(x._decimal_shift(-x.exponent).to_f) + x.exponent * Math.log(10)
    end

    def self.taylor_sum_binary_splitting x, ds, prec
      fs = ds.map { |d| [0, from_integer(d)] }
      xn = nil
      while fs.size > 1
        xn = xn ? xn.mult(xn, prec) : x
        fs = fs.each_slice(2).map do |(a, b)|
          b ||= [0, ONE._decimal_shift([xn.exponent, 0].max + 2)]
          [
            (a[0] * b[1]).add(xn * (b[0] + b[1]), prec),
            a[1].mult(b[1], prec),
          ]
        end
      end
      from_integer(0).add(fs[0][0], 0).div(fs[0][1], prec)
    end
  end

  def _digits
    @digits
  end
  private :_digits

  def sign
    @sign
  end

  def exponent
    @exp
  end

  def n_significant_digits
    @ndigits
  end

  def scale
    return 0 unless finite? && !zero?
    s = @ndigits - @exp
    s > 0 ? s : 0
  end

  def precision
    return 0 unless finite? && !zero?
    if @exp <= 0
      @ndigits - @exp
    elsif @exp >= @ndigits
      @exp
    else
      @ndigits
    end
  end

  def precision_scale
    [precision, scale]
  end

  def nan?
    @sign == SIGN_NaN
  end

  def infinite?
    case @sign
    when SIGN_POSITIVE_INFINITE then 1
    when SIGN_NEGATIVE_INFINITE then -1
    else nil
    end
  end

  def finite?
    @sign != SIGN_NaN && @sign != SIGN_POSITIVE_INFINITE && @sign != SIGN_NEGATIVE_INFINITE
  end

  def zero?
    @sign == SIGN_POSITIVE_ZERO || @sign == SIGN_NEGATIVE_ZERO
  end

  def nonzero?
    zero? ? nil : self
  end

  def dup
    self
  end
  alias clone dup

  def +@
    self
  end

  def -@
    case @sign
    when SIGN_NaN then self
    when SIGN_POSITIVE_ZERO then NEG_ZERO
    when SIGN_NEGATIVE_ZERO then ZERO
    when SIGN_POSITIVE_INFINITE then NEG_INFINITY
    when SIGN_NEGATIVE_INFINITE then INFINITY
    when SIGN_POSITIVE_FINITE then BigDecimal._raw(SIGN_NEGATIVE_FINITE, @digits, @ndigits, @exp)
    when SIGN_NEGATIVE_FINITE then BigDecimal._raw(SIGN_POSITIVE_FINITE, @digits, @ndigits, @exp)
    end
  end

  def abs
    @sign < 0 ? -self : self
  end

  def _decimal_shift i
    shift = Internal.coerce_int(i)
    return self unless finite? && !zero?
    Internal.make_norm(@sign, @digits, @ndigits, @exp + shift)
  end

  def split
    case @sign
    when SIGN_NaN then [0, "NaN", 10, 0]
    when SIGN_POSITIVE_INFINITE then [1, "Infinity", 10, 0]
    when SIGN_NEGATIVE_INFINITE then [-1, "Infinity", 10, 0]
    when SIGN_POSITIVE_ZERO then [1, "0", 10, 0]
    when SIGN_NEGATIVE_ZERO then [-1, "0", 10, 0]
    when SIGN_POSITIVE_FINITE then [1, @digits.to_s, 10, @exp]
    when SIGN_NEGATIVE_FINITE then [-1, @digits.to_s, 10, @exp]
    end
  end

  def to_s format = nil
    format_string(format)
  end

  def inspect
    format_string(nil)
  end

  def _dump _level = nil
    "9:#{format_string(nil)}"
  end

  def to_i
    raise FloatDomainError, "Computation results to 'NaN'" if nan?
    raise FloatDomainError, "Computation results in 'Infinity'" if infinite?
    return 0 if zero? || @exp <= 0
    if @exp >= @ndigits
      v = @digits * Internal.pow10(@exp - @ndigits)
    else
      v = @digits / Internal.pow10(@ndigits - @exp)
    end
    @sign < 0 ? -v : v
  end
  alias to_int to_i

  def to_f
    case @sign
    when SIGN_NaN then Float::NAN
    when SIGN_POSITIVE_INFINITE then Float::INFINITY
    when SIGN_NEGATIVE_INFINITE then -Float::INFINITY
    when SIGN_POSITIVE_ZERO then 0.0
    when SIGN_NEGATIVE_ZERO then -0.0
    else
      if @exp > 310
        return @sign < 0 ? -Float::INFINITY : Float::INFINITY
      elsif @exp < -325
        return @sign < 0 ? -0.0 : 0.0
      end
      if @ndigits > 40
        d = @digits / Internal.pow10(@ndigits - 40)
        s = "#{@sign < 0 ? '-' : ''}0.#{d}e#{@exp}"
      else
        s = "#{@sign < 0 ? '-' : ''}0.#{@digits}e#{@exp}"
      end
      s.to_f
    end
  end

  def to_r
    raise FloatDomainError, "Computation results to 'NaN'" if nan?
    raise FloatDomainError, "Computation results in 'Infinity'" if infinite?
    return Rational(0, 1) if zero?
    signed = @sign < 0 ? -@digits : @digits
    lsd = @exp - @ndigits
    if lsd >= 0
      Rational(signed * Internal.pow10(lsd), 1)
    else
      Rational(signed, Internal.pow10(-lsd))
    end
  end

  def coerce other
    case other
    when BigDecimal
      [other, self]
    when Integer
      [Internal.from_integer(other), self]
    when Float
      [Internal.from_float(other, 0, false, true), self]
    when Rational
      prec = [@ndigits, DOUBLE_FIG].max + DOUBLE_FIG
      [Internal.from_rational(other, prec, true, true), self]
    else
      raise TypeError, "#{other.class} can't be coerced into BigDecimal"
    end
  end

  def hash
    case @sign
    when SIGN_NaN then [BigDecimal, SIGN_NaN].hash
    when SIGN_POSITIVE_ZERO, SIGN_NEGATIVE_ZERO then [BigDecimal, SIGN_POSITIVE_ZERO].hash
    when SIGN_POSITIVE_INFINITE then [BigDecimal, SIGN_POSITIVE_INFINITE].hash
    when SIGN_NEGATIVE_INFINITE then [BigDecimal, SIGN_NEGATIVE_INFINITE].hash
    else [BigDecimal, @sign, @digits, @exp].hash
    end
  end

  def <=> other
    return nil if nan?
    unless other.is_a?(BigDecimal)
      return nil if other.nil?
      if other.is_a?(Integer)
        other = Internal.from_integer(other)
      elsif other.is_a?(Float)
        return nil if other.nan?
        if other.infinite?
          other = other > 0 ? INFINITY : NEG_INFINITY
        else
          other = Internal.from_float(other, 0, false, true)
        end
      elsif other.is_a?(Rational)
        return @sign > 0 ? 1 : -1 unless finite?
        return to_r <=> other
      elsif other.respond_to?(:coerce)
        begin
          a, b = other.coerce(self)
          return a <=> b
        rescue TypeError
          return nil
        end
      else
        return nil
      end
    end

    return nil if other.nan?
    if zero? && other.zero?
      return 0
    end
    return 0 if @sign == other.sign && @exp == other.exponent && @digits == other.send(:_digits)

    if !finite? || !other.finite?
      return @sign <=> other.sign
    end

    if zero?
      return other.sign > 0 ? -1 : 1
    elsif other.zero?
      return @sign > 0 ? 1 : -1
    end

    return @sign > 0 ? 1 : -1 if (@sign < 0) != (other.sign < 0)

    cmp = @exp <=> other.exponent
    if cmp == 0
      od = other.send(:_digits)
      on = other.n_significant_digits
      if @ndigits == on
        cmp = @digits <=> od
      elsif @ndigits < on
        cmp = (@digits * Internal.pow10(on - @ndigits)) <=> od
      else
        cmp = @digits <=> (od * Internal.pow10(@ndigits - on))
      end
    end
    @sign < 0 ? -cmp : cmp
  end

  def == other
    return false if nan?
    if other.is_a?(BigDecimal)
      return false if other.nan?
      return true if zero? && other.zero?
      return @sign == other.sign && @exp == other.exponent && @digits == other.send(:_digits)
    end
    return false if other.nil?
    if other.is_a?(Integer) || other.is_a?(Float) || other.is_a?(Rational)
      (self <=> other) == 0
    elsif other.respond_to?(:coerce)
      begin
        a, b = other.coerce(self)
        a == b
      rescue TypeError
        false
      end
    else
      false
    end
  end
  alias === ==
  alias eql? ==

  def < other
    cmp_rel(other, :<)
  end

  def <= other
    cmp_rel(other, :<=)
  end

  def > other
    cmp_rel(other, :>)
  end

  def >= other
    cmp_rel(other, :>=)
  end

  def add other, prec
    p = Internal.coerce_validate_prec(prec, :add, accept_zero: true)
    b = coerce_explicit_arg(other, p, addsub: true)
    add_impl(b, p)
  end

  def + other
    b = Internal.coerce_operand(other, self)
    return add_impl(b, 0) if b
    coerce_bin(other, :+)
  end

  def sub other, prec
    p = Internal.coerce_validate_prec(prec, :sub, accept_zero: true)
    b = coerce_explicit_arg(other, p, addsub: true)
    add_impl(-b, p)
  end

  def - other
    b = Internal.coerce_operand(other, self)
    return add_impl(-b, 0) if b
    coerce_bin(other, :-)
  end

  def mult other, prec
    p = Internal.coerce_validate_prec(prec, :mult, accept_zero: true)
    b = coerce_explicit_arg(other, p)
    mult_impl(b, p)
  end

  def * other
    b = Internal.coerce_operand(other, self)
    return mult_impl(b, 0) if b
    coerce_bin(other, :*)
  end

  def quo other, prec = 0
    p = Internal.coerce_validate_prec(prec, :quo, accept_zero: true)
    b = Internal.coerce_operand(other, self, p)
    return quo_impl(b, p) if b
    if p > 0
      raise TypeError, "#{other.class} can't be coerced into BigDecimal"
    end
    coerce_bin(other, :/)
  end

  def / other
    b = Internal.coerce_operand(other, self)
    return quo_impl(b, 0) if b
    coerce_bin(other, :/)
  end

  def div other, prec = nil
    if prec.nil?
      b = Internal.coerce_operand(other, self)
      unless b
        return coerce_bin(other, :div)
      end
      return floor_div_int(b)
    end
    p = Internal.coerce_validate_prec(prec, :div, accept_zero: true)
    b = coerce_explicit_arg(other, p)
    quo_impl(b, p)
  end

  def divmod other
    b = Internal.coerce_operand(other, self)
    unless b
      return coerce_bin(other, :divmod)
    end
    raise FloatDomainError, "Computation results to 'NaN'" if nan? || b.nan?
    raise ZeroDivisionError, "divided by 0" if b.zero?
    raise FloatDomainError, "Computation results in 'Infinity'" if infinite?

    if b.infinite?
      if zero?
        return [0, ZERO]
      elsif (@sign > 0) == (b.sign > 0)
        return [0, self]
      else
        return [-1, b]
      end
    end

    return [0, ZERO] if zero?

    q = floor_div_int(b)
    r = add_impl(-mult_impl_exact(Internal.from_integer(q), b), 0)
    [q, r]
  end

  def % other
    b = Internal.coerce_operand(other, self)
    unless b
      return coerce_bin(other, :%)
    end
    return Internal.nan_computation_result if nan? || b.nan?
    raise ZeroDivisionError, "divided by 0" if b.zero?
    return Internal.nan_computation_result if infinite?
    if b.infinite?
      return ZERO if zero?
      return (@sign > 0) == (b.sign > 0) ? self : b
    end
    return ZERO if zero?

    rem_abs = abs_mod(b)
    if rem_abs.zero?
      ZERO
    elsif (@sign > 0) == (b.sign > 0)
      @sign < 0 ? -rem_abs : rem_abs
    else
      res = b.abs.add_impl(-rem_abs, 0)
      b.sign < 0 ? -res : res
    end
  end
  alias modulo %

  def remainder other
    b = Internal.coerce_operand(other, self)
    unless b
      return coerce_bin(other, :remainder)
    end
    return Internal.nan_computation_result if nan? || b.nan?
    raise ZeroDivisionError, "divided by 0" if b.zero?
    return Internal.nan_computation_result if infinite?
    return self if b.infinite?
    return ZERO if zero?

    rem_abs = abs_mod(b)
    if rem_abs.zero?
      @sign < 0 ? NEG_ZERO : ZERO
    else
      @sign < 0 ? -rem_abs : rem_abs
    end
  end

  def fix
    return self unless finite?
    return self if zero?
    return @sign < 0 ? NEG_ZERO : ZERO if @exp <= 0
    return self if @exp >= @ndigits
    q = @digits / Internal.pow10(@ndigits - @exp)
    Internal.make_norm(@sign, q, @exp, @exp)
  end

  def frac
    return self unless finite?
    return self if zero?
    return self if @exp <= 0
    return @sign < 0 ? NEG_ZERO : ZERO if @exp >= @ndigits
    r = @digits % Internal.pow10(@ndigits - @exp)
    return @sign < 0 ? NEG_ZERO : ZERO if r == 0
    Internal.make_finite(@sign, r, @exp - @ndigits)
  end

  def round n = nil, mode = nil, half: nil
    has_n = !n.nil?
    has_mode = !mode.nil? || !half.nil?
    if !mode.nil? && !half.nil?
      raise ArgumentError, "both mode and half keyword given"
    end
    n_int = has_n ? Internal.coerce_int(n) : 0
    m = if !mode.nil?
      Internal.resolve_round_mode(mode)
    elsif !half.nil?
      case half
      when :up then ROUND_HALF_UP
      when :down then ROUND_HALF_DOWN
      when :even then ROUND_HALF_EVEN
      else raise ArgumentError, "invalid rounding mode: #{half}"
      end
    else
      Internal.current_round_mode
    end

    if !has_mode && n_int <= 0
      return round_to_place(n_int, m).to_i
    end
    round_to_place(n_int, m)
  end

  def ceil n = nil
    if n.nil?
      return round_to_place(0, ROUND_CEILING).to_i
    end
    round_to_place(Internal.coerce_int(n), ROUND_CEILING)
  end

  def floor n = nil
    if n.nil?
      return round_to_place(0, ROUND_FLOOR).to_i
    end
    round_to_place(Internal.coerce_int(n), ROUND_FLOOR)
  end

  def truncate n = nil
    if n.nil?
      return round_to_place(0, ROUND_DOWN).to_i
    end
    round_to_place(Internal.coerce_int(n), ROUND_DOWN)
  end

  def ** y
    case y
    when BigDecimal, Integer, Float, Rational
      power(y)
    when nil
      raise TypeError, "wrong argument type NilClass"
    else
      x, y = y.coerce(self)
      x ** y
    end
  end

  def power y, prec = 0
    prec = Internal.coerce_validate_prec(prec, :power, accept_zero: true)
    x = self
    y_prec = prec.nonzero? || n_significant_digits
    if Rational === y && prec.nonzero? && x.finite? && x > 0
      ylogx_exponent = BigDecimal(y, 1).mult(Internal.float_log(x), 1).exponent
      y_prec += Internal::EXTRA_PREC + [ylogx_exponent, 0].max
    end
    y = Internal.coerce_to_bigdecimal(y, y_prec, :power)

    return Internal.nan_computation_result if x.nan? || y.nan?
    return ONE if y.zero?

    if y.infinite?
      if x < 0
        return ZERO if x < -1 && y.negative?
        return ZERO if x > -1 && y.positive?
        raise Math::DomainError, "Result undefined for negative base raised to infinite power"
      elsif x < 1
        return y.positive? ? ZERO : Internal.infinity_computation_result
      elsif x == 1
        return ONE
      else
        return y.positive? ? Internal.infinity_computation_result : ZERO
      end
    end

    if x.infinite? && y < 0
      neg = x < 0 && y.frac.zero? && y % 2 == 1
      return neg ? NEG_ZERO : ZERO
    end

    if x.zero?
      return ONE if y.zero?
      return ZERO if y > 0
      if y.frac.zero? && y % 2 == 1 && x.sign == -1
        return Internal.infinity_computation_result(true)
      else
        return Internal.infinity_computation_result(false)
      end
    elsif x < 0
      if y.frac.zero?
        if y % 2 == 0
          return (-x).power(y, prec)
        end
        m = BigDecimal.mode(ROUND_MODE)
        BigDecimal.save_rounding_mode do
          if m == ROUND_FLOOR || m == ROUND_CEILING
            BigDecimal.mode(ROUND_MODE, m == ROUND_FLOOR ? ROUND_CEILING : ROUND_FLOOR)
          end
          return -(-x).power(y, prec)
        end
      else
        raise Math::DomainError, "Computation results in complex number"
      end
    elsif x == 1
      return ONE
    end

    if x.infinite?
      return Internal.infinity_computation_result(false)
    end

    lim = BigDecimal.limit
    frac_part = y.frac

    if frac_part.zero? && prec.zero? && lim.zero?
      int_part = y.fix.to_i
      neg = int_part < 0
      int_part = -int_part if neg
      ans = ONE
      n = 1
      xn = x
      while true
        ans *= xn if int_part.allbits?(n)
        n <<= 1
        break if n > int_part
        xn *= xn
        if (xn.exponent.abs - 1) * int_part / n >= MAX_EXP
          res = (xn.exponent > 0) ^ neg ? Internal.infinity_computation_result : ZERO
          return (int_part.even? || x > 0) ? res : -res
        end
      end
      return neg ? ONE / ans : ans
    end

    result_prec = prec.nonzero? || [x.n_significant_digits, y.n_significant_digits, DOUBLE_FIG].max + DOUBLE_FIG
    result_prec = [result_prec, lim].min if prec.zero? && lim.nonzero?
    prec2 = result_prec + Internal::EXTRA_PREC

    if y < 0
      inv = x.power(-y, prec2)
      return ZERO if inv.infinite?
      return Internal.infinity_computation_result if inv.zero?
      return ONE.div(inv, result_prec)
    end

    if frac_part.zero? && y.exponent < Math.log(result_prec) * 5 + 20
      pow_prec = prec2 + y.exponent
      n = 1
      xn = x
      ans = ONE
      int_part = y.fix.to_i
      while true
        ans = ans.mult(xn, pow_prec) if int_part.allbits?(n)
        n <<= 1
        break if n > int_part
        xn = xn.mult(xn, pow_prec)
      end
      ans.mult(1, result_prec)
    else
      if x > 1 && x.finite?
        logx_exponent = x < 2 ? (x - 1).exponent : Math.log10(x.exponent).round
        ylogx_exponent = y.exponent + logx_exponent
        prec2 += [ylogx_exponent, 0].max
      end
      BigMath.exp(BigMath.log(x, prec2).mult(y, prec2), result_prec)
    end
  end

  def sqrt prec
    prec = Internal.coerce_validate_prec(prec, :sqrt, accept_zero: true)
    return Internal.infinity_computation_result if infinite? == 1
    raise FloatDomainError, "sqrt of negative value" if self < 0
    raise FloatDomainError, "sqrt of 'NaN'(Not a Number)" if nan?
    return self if zero?

    if prec == 0
      lim = BigDecimal.limit
      prec = n_significant_digits + DOUBLE_FIG
      prec = [lim, prec].min if lim.nonzero?
    end

    ex = exponent / 2
    x = _decimal_shift(-2 * ex)
    y = BigDecimal(Math.sqrt(x.to_f), 0)
    Internal.newton_loop(prec + Internal::EXTRA_PREC) do |p|
      y = y.add(x.div(y, p), p).div(2, p)
    end
    y._decimal_shift(ex).mult(1, prec)
  end

  protected

  def add_impl b, prec
    return Internal.nan_computation_result if nan? || b.nan?
    if infinite? || b.infinite?
      if infinite? && b.infinite?
        return (@sign == b.sign) ? self : Internal.nan_computation_result
      end
      return infinite? ? self : b
    end

    eff_prec = prec > 0 ? prec : BigDecimal.limit

    if zero? && b.zero?
      return (@sign == SIGN_NEGATIVE_ZERO && b.sign == SIGN_NEGATIVE_ZERO) ? NEG_ZERO : ZERO
    elsif zero?
      return eff_prec > 0 ? Internal.round_sig(b.sign, b.send(:_digits), b.n_significant_digits, b.exponent, eff_prec) : b
    elsif b.zero?
      return eff_prec > 0 ? Internal.round_sig(@sign, @digits, @ndigits, @exp, eff_prec) : self
    end

    ea = @exp
    eb = b.exponent
    da = @digits
    db = b.send(:_digits)
    na = @ndigits
    nb = b.n_significant_digits
    sa = @sign > 0 ? 1 : -1
    sb = b.sign > 0 ? 1 : -1

    # When precision is bounded and exponents are far apart, fold the tiny operand into a sticky digit.
    if eff_prec > 0
      guard = [eff_prec, na, nb].max + 2
      if ea - eb > guard
        la = ea - na
        target_lsd = ea - guard
        if la > target_lsd
          da *= Internal.pow10(la - target_lsd)
          la = target_lsd
        end
        sum = sa * da + sb
        return Internal.round_sig(sum < 0 ? -1 : 1, sum.abs, Internal.digit_count(sum.abs), la + Internal.digit_count(sum.abs), eff_prec)
      elsif eb - ea > guard
        lb = eb - nb
        target_lsd = eb - guard
        if lb > target_lsd
          db *= Internal.pow10(lb - target_lsd)
          lb = target_lsd
        end
        sum = sb * db + sa
        return Internal.round_sig(sum < 0 ? -1 : 1, sum.abs, Internal.digit_count(sum.abs), lb + Internal.digit_count(sum.abs), eff_prec)
      end
    end

    la = ea - na
    lb = eb - nb
    if la == lb
      sum = sa * da + sb * db
      min_lsd = la
    elsif la > lb
      sum = sa * (da * Internal.pow10(la - lb)) + sb * db
      min_lsd = lb
    else
      sum = sa * da + sb * (db * Internal.pow10(lb - la))
      min_lsd = la
    end

    return ZERO if sum == 0
    out_sign = sum < 0 ? -1 : 1
    mag = sum.abs
    nd = Internal.digit_count(mag)
    exp = min_lsd + nd
    eff_prec > 0 ? Internal.round_sig(out_sign, mag, nd, exp, eff_prec) : Internal.make_norm(out_sign, mag, nd, exp)
  end

  private

  def coerce_explicit_arg other, prec = 0, addsub: false
    Internal.coerce_operand(other, self, prec, addsub: addsub) || raise(TypeError, "#{other.class} can't be coerced into BigDecimal")
  end

  def coerce_bin other, op
    if other.respond_to?(:coerce)
      a, b = other.coerce(self)
      return a.send(op, b)
    end
    raise TypeError, "#{other.class} can't be coerced into BigDecimal"
  end

  def cmp_rel other, op
    c = self <=> other
    if c.nil?
      return false if nan? || (other.is_a?(BigDecimal) && other.nan?) || (other.is_a?(Float) && other.nan?)
      raise ArgumentError, "comparison of BigDecimal with #{other.class} failed"
    end
    c.send(op, 0)
  end

  def mult_impl_exact a, b
    out_sign = ((a.sign > 0) == (b.sign > 0)) ? 1 : -1
    raw = a.send(:_digits) * b.send(:_digits)
    lsd = (a.exponent - a.n_significant_digits) + (b.exponent - b.n_significant_digits)
    Internal.make_finite(out_sign, raw, lsd)
  end

  def mult_impl b, prec
    return Internal.nan_computation_result if nan? || b.nan?
    out_neg = (@sign < 0) != (b.sign < 0)
    if infinite? || b.infinite?
      return Internal.nan_computation_result if zero? || b.zero?
      return Internal.infinity_computation_result(out_neg)
    end
    return (out_neg ? NEG_ZERO : ZERO) if zero? || b.zero?

    eff_prec = prec > 0 ? prec : BigDecimal.limit
    raw = @digits * b.send(:_digits)
    lsd = (@exp - @ndigits) + (b.exponent - b.n_significant_digits)
    nd = Internal.digit_count(raw)
    exp = lsd + nd
    out_sign = out_neg ? -1 : 1
    eff_prec > 0 ? Internal.round_sig(out_sign, raw, nd, exp, eff_prec) : Internal.make_norm(out_sign, raw, nd, exp)
  end

  def quo_impl b, prec
    return Internal.nan_computation_result if nan? || b.nan?
    out_neg = (@sign < 0) != (b.sign < 0)

    if b.zero?
      return Internal.nan_computation_result if zero?
      return Internal.zerodivide_computation_result(out_neg)
    end
    if infinite?
      return Internal.nan_computation_result if b.infinite?
      return Internal.infinity_computation_result(out_neg)
    end
    if b.infinite? || zero?
      return out_neg ? NEG_ZERO : ZERO
    end

    p = if prec > 0
      prec
    else
      lim = BigDecimal.limit
      auto = [precision, b.precision, DOUBLE_FIG].max + DOUBLE_FIG
      lim > 0 && lim < auto ? lim : auto
    end

    da = @digits
    db = b.send(:_digits)
    na = @ndigits
    nb = b.n_significant_digits
    out_sign = out_neg ? -1 : 1

    # Exact fast path when reduced denominator has only factors of 2 and 5.
    g = da.gcd(db)
    da_r = da / g
    db_r = db / g
    t = db_r
    c2 = 0
    while t.even?
      t >>= 1
      c2 += 1
    end
    c5 = 0
    while (t % 5) == 0
      t /= 5
      c5 += 1
    end
    if t == 1
      k = c2 >= c5 ? c2 : c5
      exact_d = da_r * (2 ** (k - c2)) * (5 ** (k - c5))
      exact_lsd = (@exp - na) - (b.exponent - nb) - k
      nd = Internal.digit_count(exact_d)
      exp = exact_lsd + nd
      return nd > p ? Internal.round_sig(out_sign, exact_d, nd, exp, p) : Internal.make_norm(out_sign, exact_d, nd, exp)
    end

    # Compare normalized mantissas 0.da vs 0.db to find result exponent.
    cmp_m = if na == nb
      da <=> db
    elsif na < nb
      (da * Internal.pow10(nb - na)) <=> db
    else
      da <=> (db * Internal.pow10(na - nb))
    end
    bump = cmp_m >= 0 ? 1 : 0
    q_exp = @exp - b.exponent + bump

    shift = nb - na + p - bump
    if shift >= 0
      num = da * Internal.pow10(shift)
      den = db
    else
      num = da
      den = db * Internal.pow10(-shift)
    end

    q, r = num.divmod(den)
    if r != 0 && Internal.should_round_up?(out_sign, q, r, den, Internal.current_round_mode)
      q += 1
      if q == Internal.pow10(p)
        return Internal.make_norm(out_sign, 1, 1, q_exp + 1)
      end
    end
    Internal.make_norm(out_sign, q, p, q_exp)
  end

  def floor_div_int b
    raise FloatDomainError, "Computation results to 'NaN'" if nan? || b.nan?
    raise ZeroDivisionError, "divided by 0" if b.zero?
    raise FloatDomainError, "Computation results in 'Infinity'" if infinite?
    return 0 if b.infinite? || zero?

    same_sign = (@sign > 0) == (b.sign > 0)
    if @exp < b.exponent
      return same_sign ? 0 : -1
    end

    la = @exp - @ndigits
    lb = b.exponent - b.n_significant_digits
    shift = la - lb
    if shift >= 0
      num = @digits * Internal.pow10(shift)
      den = b.send(:_digits)
    else
      num = @digits
      den = b.send(:_digits) * Internal.pow10(-shift)
    end
    q, r = num.divmod(den)
    if same_sign
      q
    else
      r == 0 ? -q : -q - 1
    end
  end

  def abs_mod b
    if @exp < b.exponent
      return abs
    end
    la = @exp - @ndigits
    lb = b.exponent - b.n_significant_digits
    db = b.send(:_digits)
    if la >= lb
      rem = (@digits * Internal.pow10_mod(la - lb, db)) % db
      return ZERO if rem == 0
      Internal.make_finite(1, rem, lb)
    else
      scaled_db = db * Internal.pow10(lb - la)
      rem = @digits % scaled_db
      return ZERO if rem == 0
      Internal.make_finite(1, rem, la)
    end
  end

  def round_to_place n, mode
    return self unless finite?
    return self if zero?

    keep = @exp + n
    return self if keep >= @ndigits

    if keep > 0
      return Internal.round_sig(@sign, @digits, @ndigits, @exp, keep, mode)
    end

    inc = if keep == 0
      Internal.should_round_up?(@sign, 0, @digits, Internal.pow10(@ndigits), mode)
    else
      case mode
      when ROUND_UP then true
      when ROUND_CEILING then @sign > 0
      when ROUND_FLOOR then @sign < 0
      else false
      end
    end

    if inc
      Internal.make_norm(@sign, 1, 1, 1 - n)
    else
      @sign < 0 ? NEG_ZERO : ZERO
    end
  end

  def format_string fmt
    return "NaN" if nan?

    prefix = ""
    group = 0
    fixed = false

    unless fmt.nil?
      if fmt.is_a?(Integer)
        raise ArgumentError, "argument must be positive" if fmt <= 0
        group = fmt
      else
        s = String.try_convert(fmt) || raise(TypeError, "no implicit conversion of #{fmt.class} into String")
        i = 0
        len = s.bytesize
        if i < len
          c = s.getbyte(i)
          if c == 43 # '+'
            prefix = "+"
            i += 1
          elsif c == 32 # ' '
            prefix = " "
            i += 1
          end
        end
        num_start = i
        while i < len && (b = s.getbyte(i)) >= 48 && b <= 57
          i += 1
        end
        group = s.byteslice(num_start, i - num_start).to_i if i > num_start
        if i < len
          c = s.getbyte(i)
          fixed = true if c == 70 || c == 102 # 'F' or 'f'
        end
      end
    end

    sign_prefix = @sign < 0 ? "-" : prefix

    return "#{sign_prefix}Infinity" if infinite?
    return "#{sign_prefix}0.0" if zero?

    dstr = @digits.to_s
    if fixed
      if @exp <= 0
        int_part = "0"
        frac_part = ("0" * -@exp) + dstr
      elsif @exp >= @ndigits
        int_part = dstr + ("0" * (@exp - @ndigits))
        frac_part = "0"
      else
        int_part = dstr.byteslice(0, @exp)
        frac_part = dstr.byteslice(@exp, @ndigits - @exp)
      end
      if group > 0
        int_part = group_right(int_part, group)
        frac_part = group_left(frac_part, group)
      end
      "#{sign_prefix}#{int_part}.#{frac_part}"
    else
      frac_part = group > 0 ? group_left(dstr, group) : dstr
      "#{sign_prefix}0.#{frac_part}e#{@exp}"
    end
  end

  def group_left str, n
    return str if str.bytesize <= n
    out = +""
    i = 0
    len = str.bytesize
    while i < len
      out << " " if i > 0
      out << str.byteslice(i, n)
      i += n
    end
    out
  end

  def group_right str, n
    len = str.bytesize
    return str if len <= n
    first = len % n
    first = n if first == 0
    out = +""
    out << str.byteslice(0, first)
    i = first
    while i < len
      out << " "
      out << str.byteslice(i, n)
      i += n
    end
    out
  end
end

module Kernel
  def BigDecimal initial, digits = nil, exception: true
    has_prec = !digits.nil?
    prec = 0
    if has_prec
      begin
        prec = BigDecimal::Internal.coerce_int(digits)
      rescue TypeError
        return nil unless exception
        raise
      end
      if prec < 0
        return nil unless exception
        raise ArgumentError, "negative precision"
      end
    end

    case initial
    when BigDecimal
      initial
    when Integer
      BigDecimal::Internal.from_integer(initial)
    when Float
      BigDecimal::Internal.from_float(initial, prec, has_prec, exception)
    when Rational
      BigDecimal::Internal.from_rational(initial, prec, has_prec, exception)
    when Complex
      unless initial.imaginary == 0
        return nil unless exception
        raise ArgumentError, "Unable to make a BigDecimal from non-zero imaginary number"
      end
      BigDecimal(initial.real, digits, exception: exception)
    when String
      BigDecimal::Internal.from_string(initial, prec, exception)
    else
      if initial.respond_to?(:to_str)
        s = initial.to_str
        unless s.is_a?(String)
          return nil unless exception
          raise TypeError, "can't convert #{initial.class} to String"
        end
        BigDecimal::Internal.from_string(s, prec, exception)
      else
        return nil unless exception
        raise TypeError, "can't convert #{initial.class} into BigDecimal"
      end
    end
  end
  module_function :BigDecimal
end

module BigMath
  module_function

  def log x, prec
    prec = BigDecimal::Internal.coerce_validate_prec(prec, :log)
    raise Math::DomainError, "Complex argument for BigMath.log" if Complex === x

    if Rational === x && x.between?(1/2r, 2r)
      input_prec = [prec + BigDecimal::Internal::EXTRA_PREC, 2 * BigDecimal.double_fig].max
      difference = BigDecimal(x - 1, input_prec)
      x = difference.add(1, input_prec + [1 - difference.exponent, 0].max)
    else
      x = BigDecimal::Internal.coerce_to_bigdecimal(x, prec + BigDecimal::Internal::EXTRA_PREC, :log)
    end
    return BigDecimal::Internal.nan_computation_result if x.nan?
    raise Math::DomainError, "Negative argument for log" if x < 0
    return BigDecimal::Internal.infinity_computation_result(true) if x.zero?
    return BigDecimal::Internal.infinity_computation_result(false) if x.infinite?
    return BigDecimal(0) if x == 1

    prec2 = prec + BigDecimal::Internal::EXTRA_PREC

    if x > 1.01 || x < 0.99
      logx_approx = BigDecimal(BigDecimal::Internal.float_log(x), 0)
      x = x.div(exp(logx_approx, prec2), prec2)
    else
      logx_approx = BigDecimal(0)
    end

    y = BigDecimal(BigDecimal::Internal.float_log(x), 0)
    exp_additional_prec = [-(x - 1).exponent, 0].max
    BigDecimal::Internal.newton_loop(prec2) do |p|
      expy = exp(y, p + exp_additional_prec)
      y = y.sub(expy.sub(x, p).div(expy, p), p)
    end
    y.add(logx_approx, prec)
  end

  private_class_method def _exp_binary_splitting x, prec
    return BigDecimal(1) if x.zero?
    log10 = Math.log(10)
    logx = BigDecimal::Internal.float_log(x.abs)
    step = (1..).bsearch { |k| Math.lgamma(k + 1)[0] - k * logx > prec * log10 }
    1 + BigDecimal::Internal.taylor_sum_binary_splitting(x, [*1..step], prec)
  end

  def exp x, prec
    prec = BigDecimal::Internal.coerce_validate_prec(prec, :exp)
    if Rational === x
      x = BigDecimal(x, prec + BigDecimal::Internal::EXTRA_PREC + BigDecimal(x, 1).exponent.clamp(0, 21))
    end
    x = BigDecimal::Internal.coerce_to_bigdecimal(x, prec, :exp)
    return BigDecimal::Internal.nan_computation_result if x.nan?
    if x.infinite? || x.exponent >= 21
      if x.positive?
        return BigDecimal::Internal.infinity_computation_result(false)
      elsif x.infinite?
        return BigDecimal(0)
      else
        return BigDecimal::Internal.underflow_computation_result(false)
      end
    end

    return BigDecimal(1) if x.zero?

    cnt = x < -1 || x > 1 ? x.exponent : 0
    prec2 = prec + BigDecimal::Internal::EXTRA_PREC + cnt
    x = x._decimal_shift(-cnt)

    x = x.mult(1, prec2)
    n = 2
    y = BigDecimal(1)
    BigDecimal.save_limit do
      BigDecimal.limit(0)
      while x != 0
        partial_x = x.truncate(n)
        x -= partial_x
        y = y.mult(_exp_binary_splitting(partial_x, prec2), prec2)
        n *= 2
      end
    end

    cnt.times do
      y2 = y.mult(y, prec2)
      y5 = y2.mult(y2, prec2).mult(y, prec2)
      y = y5.mult(y5, prec2)
    end

    y.mult(1, prec)
  end
end
