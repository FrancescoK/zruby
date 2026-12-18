# frozen_string_literal: true

class Date
  include Comparable

  VERSION = "3.5.0"

  ITALY     = 2299161 # 1582-10-15
  ENGLAND   = 2361222 # 1752-09-14
  JULIAN    = Float::INFINITY
  GREGORIAN = -Float::INFINITY

  MONTHNAMES = [
    nil,
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
  ].freeze

  ABBR_MONTHNAMES = [
    nil,
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
  ].freeze

  DAYNAMES = %w[Sunday Monday Tuesday Wednesday Thursday Friday Saturday].freeze
  ABBR_DAYNAMES = %w[Sun Mon Tue Wed Thu Fri Sat].freeze

  class Error < ArgumentError; end

  class Infinity < Numeric
    include Comparable

    #: (?Numeric) -> void
    def initialize d = 1
      @d = d <=> 0
    end

    #: () -> Integer
    def d
      @d
    end

    protected :d

    #: () -> false
    def zero?
      false
    end

    #: () -> false
    def finite?
      false
    end

    #: () -> Integer?
    def infinite?
      @d.nonzero?
    end

    #: () -> bool
    def nan?
      @d.zero?
    end

    #: () -> Infinity
    def abs
      self.class.new
    end

    #: () -> Infinity
    def -@
      self.class.new(-@d)
    end

    #: () -> Infinity
    def +@
      self.class.new(+@d)
    end

    #: (untyped) -> Integer?
    def <=> other
      case other
      when Infinity
        @d <=> other.d
      when Numeric
        @d
      else
        begin
          l, r = other.coerce(self)
          l <=> r
        rescue NoMethodError
          nil
        end
      end
    end

    #: (untyped) -> [Integer, Integer]
    def coerce other
      case other
      when Numeric
        [-@d, @d]
      else
        super
      end
    end

    #: () -> Float
    def to_f
      return Float::NAN if @d == 0
      @d > 0 ? Float::INFINITY : -Float::INFINITY
    end
  end

  HALF_DAYS_IN_DAY = Rational(1, 2)
  HOURS_IN_DAY     = 24
  MINUTES_IN_DAY   = 1440
  SECONDS_IN_DAY   = 86400
  MILLISECONDS_IN_DAY = 86400 * 1000
  NANOSECONDS_IN_DAY  = 86400 * 1_000_000_000

  DAYS_IN_MONTH = [nil, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31].freeze

  ABBR_DAY_MAP = {
    "sun" => 0, "mon" => 1, "tue" => 2, "wed" => 3, "thu" => 4, "fri" => 5, "sat" => 6
  }.freeze
  DAY_MAP = {
    "sunday" => 0, "monday" => 1, "tuesday" => 2, "wednesday" => 3,
    "thursday" => 4, "friday" => 5, "saturday" => 6
  }.freeze
  ABBR_MONTH_MAP = {
    "jan" => 1, "feb" => 2, "mar" => 3, "apr" => 4, "may" => 5, "jun" => 6,
    "jul" => 7, "aug" => 8, "sep" => 9, "oct" => 10, "nov" => 11, "dec" => 12
  }.freeze
  private_constant :ABBR_DAY_MAP, :DAY_MAP, :ABBR_MONTH_MAP

  ZONE_OFFSETS = {
    "UTC" => 0, "UT" => 0, "GMT" => 0, "Z" => 0,
    "WET" => 0, "WEST" => 1 * 3600, "BST" => 1 * 3600,
    "CET" => 1 * 3600, "CEST" => 2 * 3600,
    "EET" => 2 * 3600, "EEST" => 3 * 3600,
    "MSK" => 3 * 3600,
    "IST" => 5 * 3600 + 1800,
    "SGT" => 8 * 3600, "HKT" => 8 * 3600,
    "JST" => 9 * 3600, "KST" => 9 * 3600,
    "AEST" => 10 * 3600, "AEDT" => 11 * 3600,
    "NZST" => 12 * 3600, "NZDT" => 13 * 3600,
    "NST" => -(2 * 3600 + 1800), "NDT" => -(1 * 3600 + 1800),
    "AST" => -4 * 3600, "ADT" => -3 * 3600,
    "EST" => -5 * 3600, "EDT" => -4 * 3600,
    "CST" => -6 * 3600, "CDT" => -5 * 3600,
    "MST" => -7 * 3600, "MDT" => -6 * 3600,
    "PST" => -8 * 3600, "PDT" => -7 * 3600,
    "AKST" => -9 * 3600, "AKDT" => -8 * 3600,
    "HST" => -10 * 3600, "SST" => -11 * 3600,
    "CHST" => 10 * 3600,
    "A" => 1 * 3600, "B" => 2 * 3600, "C" => 3 * 3600, "D" => 4 * 3600,
    "E" => 5 * 3600, "F" => 6 * 3600, "G" => 7 * 3600, "H" => 8 * 3600,
    "I" => 9 * 3600, "K" => 10 * 3600, "L" => 11 * 3600, "M" => 12 * 3600,
    "N" => -1 * 3600, "O" => -2 * 3600, "P" => -3 * 3600, "Q" => -4 * 3600,
    "R" => -5 * 3600, "S" => -6 * 3600, "T" => -7 * 3600, "U" => -8 * 3600,
    "V" => -9 * 3600, "W" => -10 * 3600, "X" => -11 * 3600, "Y" => -12 * 3600
  }.freeze

  class << self
    #: (Integer) -> bool
    def gregorian_leap? y
      y % 4 == 0 && y % 100 != 0 || y % 400 == 0
    end
    alias leap? gregorian_leap?

    #: (Integer) -> bool
    def julian_leap? y
      y % 4 == 0
    end

    #: (Integer, Integer, Integer, ?Numeric) -> Integer
    def civil_to_jd y, m, d, sg = ITALY
      if m <= 2
        y -= 1
        m += 12
      end
      a = (y / 100.0).floor
      b = 2 - a + (a / 4.0).floor
      jd = (365.25 * (y + 4716)).floor + (30.6001 * (m + 1)).floor + d + b - 1524
      if jd < sg
        jd -= b
      end
      jd
    end

    #: (Integer, ?Numeric) -> [Integer, Integer, Integer]
    def jd_to_civil jd, sg = ITALY
      if jd < sg
        a = jd
      else
        x = ((jd - 1867216.25) / 36524.25).floor
        a = jd + 1 + x - (x / 4.0).floor
      end
      b = a + 1524
      c = ((b - 122.1) / 365.25).floor
      d = (365.25 * c).floor
      e = ((b - d) / 30.6001).floor
      dom = b - d - (30.6001 * e).floor
      if e <= 13
        m = e - 1
        y = c - 4716
      else
        m = e - 13
        y = c - 4715
      end
      [y, m, dom]
    end

    #: (Integer, Integer, ?Numeric) -> Integer
    def ordinal_to_jd y, d, sg = ITALY
      first_day_of_month_jd(y, 1, sg) + d - 1
    end

    #: (Integer, ?Numeric) -> [Integer, Integer]
    def jd_to_ordinal jd, sg = ITALY
      y, = jd_to_civil(jd, sg)
      doy = jd - first_day_of_month_jd(y, 1, sg) + 1
      [y, doy]
    end

    #: (Integer, Integer, Integer, ?Numeric) -> Integer
    def commercial_to_jd y, w, d, sg = ITALY
      jd = civil_to_jd(y, 1, 4, sg)
      jd_jan4_wday = jd_to_wday(jd)
      cwday_jan4 = jd_jan4_wday == 0 ? 7 : jd_jan4_wday
      jd - (cwday_jan4 - 1) + (w - 1) * 7 + (d - 1)
    end

    #: (Integer, ?Numeric) -> [Integer, Integer, Integer]
    def jd_to_commercial jd, sg = ITALY
      a = jd_to_civil(jd - 3, sg)[0]
      y = (jd >= commercial_to_jd(a + 1, 1, 1, sg)) ? a + 1 : a
      w = 1 + (jd - commercial_to_jd(y, 1, 1, sg)) / 7
      d = jd_to_wday(jd)
      d = 7 if d == 0
      [y, w, d]
    end

    #: (Integer) -> Integer
    def jd_to_mjd jd
      jd - 2400001
    end

    #: (Integer) -> Integer
    def mjd_to_jd mjd
      mjd + 2400001
    end

    #: (Integer) -> Integer
    def jd_to_ld jd
      jd - 2299160
    end

    #: (Integer) -> Integer
    def ld_to_jd ld
      ld + 2299160
    end

    #: (Integer) -> Integer
    def jd_to_wday jd
      (jd + 1) % 7
    end

    #: (untyped, ?Numeric) -> bool
    def valid_jd? jd, sg = ITALY
      jd.respond_to?(:to_int) || jd.is_a?(Numeric)
    end

    #: (untyped, untyped, untyped, ?Numeric) -> bool
    def valid_civil? y, m, d, sg = ITALY
      return false unless y.is_a?(Integer) && m.is_a?(Integer) && d.is_a?(Integer)
      !resolve_civil_jd(y, m, d, new_sg(sg)).nil?
    end
    alias valid_date? valid_civil?

    #: (untyped, untyped, ?Numeric) -> bool
    def valid_ordinal? y, d, sg = ITALY
      return false unless y.is_a?(Integer) && d.is_a?(Integer)
      !resolve_ordinal_jd(y, d, new_sg(sg)).nil?
    end

    #: (untyped, untyped, untyped, ?untyped) -> bool
    def valid_commercial? y, w, d, sg = ITALY
      return false unless y.is_a?(Integer) && w.is_a?(Integer) && d.is_a?(Integer)
      !resolve_commercial_jd(y, w, d, new_sg(sg)).nil?
    end

    #: (untyped) -> Numeric
    def new_sg sg
      return sg if sg.is_a?(Integer)
      if sg.is_a?(Float)
        f = sg
      elsif sg.nil?
        raise TypeError, "no implicit conversion to float from nil"
      elsif sg.equal?(true)
        raise TypeError, "no implicit conversion to float from true"
      elsif sg.equal?(false)
        raise TypeError, "no implicit conversion to float from false"
      elsif sg.is_a?(String)
        raise TypeError, "no implicit conversion to float from string"
      else
        raise TypeError, "can't convert #{sg.class} into Float" unless sg.respond_to?(:to_f, true)
        f = sg.__send__(:to_f)
        raise TypeError, "can't convert #{sg.class} to Float (#{sg.class}#to_f gives #{f.class})" unless f.is_a?(Float)
      end
      return f if f == JULIAN || f == GREGORIAN
      return ITALY if f.nan?
      f.to_i
    end

    #: (?Integer, ?Numeric) -> Date
    def jd jd = 0, sg = ITALY
      sg = new_sg(sg)
      raise Error, "invalid date" unless valid_jd?(jd, sg)
      new!(jd.to_i, 0, sg)
    end

    #: (?Integer, ?Integer, ?Integer, ?Numeric) -> Date
    def civil y = -4712, m = 1, d = 1, sg = ITALY
      sg = new_sg(sg)
      j = resolve_civil_jd(y, m, d, sg)
      raise Date::Error, "invalid date" unless j
      new!(j, 0, sg)
    end
    alias new civil

    #: (?Integer, ?Integer, ?Numeric) -> Date
    def ordinal y = -4712, d = 1, sg = ITALY
      sg = new_sg(sg)
      j = resolve_ordinal_jd(y, d, sg)
      raise Date::Error, "invalid date" unless j
      new!(j, 0, sg)
    end

    #: (?Integer, ?Integer, ?Integer, ?untyped) -> Date
    def commercial y = -4712, w = 1, d = 1, sg = ITALY
      sg = new_sg(sg)
      j = resolve_commercial_jd(y, w, d, sg)
      raise Error, "invalid date" unless j
      new!(j, 0, sg)
    end

    #: (?Numeric) -> Date
    def today sg = ITALY
      Time.now.to_date.new_start(sg)
    end

    #: (?Integer, ?Numeric, ?Numeric) -> Date
    def new! ajd_or_jd = 0, df = 0, sg = ITALY
      obj = allocate
      obj.send(:initialize_internal, ajd_or_jd, df, sg)
      obj
    end

    #: (string, ?bool) -> Hash[Symbol, untyped]
    def _parse str, comp = true
      str = coerce_str(str)
      s = str.strip
      h = {}
      return h if s.empty?

      z = nil
      if s.sub!(/(:\d\d(?:[.,]\d+)?)\s*([+-]\d{2}(?::?\d{2})?|Z)\z/i) { z = $2; $1 } ||
          s.sub!(/\s+(GMT|UTC|UT|[ECMP][DS]T)\z/i) { z = $1; "" }
        h[:zone] = z
        h[:offset] = zone_to_diff(z)
      end

      # Numeric 3-part: YYYY-MM-DD, DD-MM-YYYY, YY-MM-DD (with '-', '/', or '.')
      if s =~ /\A([+-]?\d{1,})([-\/.])(\d{1,2})\2(\d{1,4})(?:[Tt\s]+(\d{1,2}):(\d{1,2})(?::(\d{1,2})(?:[.,](\d+))?)?)?\z/
        a_s, _, b_s, c_s = $1, $2, $3, $4
        if a_s.length <= 2 && !a_s.start_with?("+", "-") && c_s.length >= 4
          # DD.MM.YYYY / DD/MM/YYYY / DD-MM-YYYY
          y = c_s.to_i
          m = b_s.to_i
          d = a_s.to_i
        else
          y = a_s.to_i
          m = b_s.to_i
          d = c_s.to_i
          y = comp_year(y, comp) if a_s.length <= 2 && !a_s.start_with?("+", "-")
        end
        h[:year] = y
        h[:mon] = m
        h[:mday] = d
        if $5
          h[:hour] = $5.to_i
          h[:min] = $6.to_i
          h[:sec] = $7 ? $7.to_i : 0
          h[:sec_fraction] = Rational($8.to_i, 10 ** $8.length) if $8
        end
        return h
      end

      # Compact digit-only dates: DD, DDD, MMDD, YYDDD, YYMMDD, YYYYDDD, YYYYMMDD
      if s =~ /\A(\d{2,8})\z/
        digits = $1
        case digits.length
        when 2
          h[:mday] = digits.to_i
        when 3
          h[:yday] = digits.to_i
        when 4
          h[:mon] = digits[0, 2].to_i
          h[:mday] = digits[2, 2].to_i
        when 5
          h[:year] = comp_year(digits[0, 2].to_i, comp)
          h[:yday] = digits[2, 3].to_i
        when 6
          h[:year] = comp_year(digits[0, 2].to_i, comp)
          h[:mon] = digits[2, 2].to_i
          h[:mday] = digits[4, 2].to_i
        when 7
          h[:year] = digits[0, 4].to_i
          h[:yday] = digits[4, 3].to_i
        when 8
          h[:year] = digits[0, 4].to_i
          h[:mon] = digits[4, 2].to_i
          h[:mday] = digits[6, 2].to_i
        end
        return h
      end

      # Ordinal day alone: "5th", "1st", "2nd", "3rd"
      if s =~ /\A(\d{1,2})(?:st|nd|rd|th)\z/i
        h[:mday] = $1.to_i
        return h
      end

      # Single word: day name or month name
      if s =~ /\A([A-Za-z]+)\z/
        if (m = month_index($1))
          h[:mon] = m
        elsif (w = wday_index($1))
          h[:wday] = w
        end
        return h
      end

      # [Wday,] DD[ord] <sep> Month <sep> [+-]YYYY [HH:MM[:SS]]
      if s =~ /\A(?:([A-Za-z]+),?\s+)?(\d{1,2})(?:st|nd|rd|th)?[\s\-\/.]+([A-Za-z]+)(?:\s+|[\/.]+|-)([+-]?\d{2,4})(?:\s+(\d{1,2}):(\d{1,2})(?::(\d{1,2})(?:[.,](\d+))?)?)?\z/i
        wday_s, d_s, mon_s, y_s = $1, $2, $3, $4
        mon = month_index(mon_s)
        if mon
          y = y_s.to_i
          y = comp_year(y, comp) if y_s.length <= 2 && !y_s.start_with?("+", "-")
          h[:year] = y
          h[:mon] = mon
          h[:mday] = d_s.to_i
          h[:wday] = wday_index(wday_s) if wday_s && wday_index(wday_s)
          if $5
            h[:hour] = $5.to_i
            h[:min] = $6.to_i
            h[:sec] = $7 ? $7.to_i : 0
            h[:sec_fraction] = Rational($8.to_i, 10 ** $8.length) if $8
          end
          return h
        end
      end

      # [+-]YYYY <sep> Month <sep> DD[ord]
      if s =~ /\A([+-]?\d{2,4})[\s\-\/.]+([A-Za-z]+)[\s\-\/.]+(\d{1,2})(?:st|nd|rd|th)?\z/i
        mon = month_index($2)
        if mon
          y = $1.to_i
          y = comp_year(y, comp) if $1.length <= 2 && !$1.start_with?("+", "-")
          h[:year] = y
          h[:mon] = mon
          h[:mday] = $3.to_i
          return h
        end
      end

      # Month <sep> DD[ord][,] <sep> [+-]YYYY
      if s =~ /\A([A-Za-z]+)[\s\-\/.]+(\d{1,2})(?:st|nd|rd|th)?,?(?:(?:\s+|[\/.]+|-)([+-]?\d{2,4}))?\z/i
        mon = month_index($1)
        if mon
          h[:mon] = mon
          h[:mday] = $2.to_i
          if $3
            y = $3.to_i
            y = comp_year(y, comp) if $3.length <= 2 && !$3.start_with?("+", "-")
            h[:year] = y
          end
          return h
        end
      end

      # Month <sep> [+-]YYYY (e.g. "feb.2008", "feb/2008", "feb 2008")
      if s =~ /\A([A-Za-z]+)[\s\-\/.]+([+-]?\d{4})\z/i
        mon = month_index($1)
        if mon
          h[:year] = $2.to_i
          h[:mon] = mon
          return h
        end
      end

      if s =~ /\A(\d{1,2}):(\d{1,2})(?::(\d{1,2})(?:[.,](\d+))?)?\z/
        h[:hour] = $1.to_i
        h[:min] = $2.to_i
        h[:sec] = $3 ? $3.to_i : 0
        h[:sec_fraction] = Rational($4.to_i, 10 ** $4.length) if $4
        return h
      end

      h
    end

    #: (?string, ?bool, ?Numeric) -> Date
    def parse str = "-4712-01-01", comp = true, sg = ITALY
      elem = _parse(str, comp)
      new_by_frags(elem, sg)
    end

    #: (string, ?string) -> Hash[Symbol, untyped]?
    def _strptime str, fmt = "%F"
      str = coerce_str(str)
      fmt = coerce_str(fmt)
      h = {}
      si = strptime_into(str, 0, fmt, h)
      return nil unless si
      if (cent = h.delete(:_cent))
        if (y2 = h[:_y2])
          h[:year] = cent * 100 + y2
        elsif h[:year]
          h[:year] = cent * 100 + h[:year]
        end
        if (g2 = h[:_g2])
          h[:cwyear] = cent * 100 + g2
        elsif h[:cwyear]
          h[:cwyear] = cent * 100 + h[:cwyear]
        end
      end
      h.delete(:_y2)
      h.delete(:_g2)
      if (merid = h.delete(:_merid)) && h[:hour]
        h[:hour] = (h[:hour] % 12) + merid
      end
      h[:leftover] = str[si..] if si < str.length
      h
    end

    #: (?string, ?string, ?Numeric) -> Date
    def strptime str = "-4712-01-01", fmt = "%F", sg = ITALY
      elem = _strptime(str, fmt)
      raise Date::Error, "invalid date" unless elem
      new_by_frags(elem, sg)
    end

    #: (untyped, ?limit: untyped) -> Hash[Symbol, untyped]
    def _iso8601 str, limit: 128
      return {} if str.nil?
      s = prepare_parse_str(str, limit)
      _iso8601_stripped(s)
    end
    alias _xmlschema _iso8601

    #: (untyped, ?limit: untyped) -> Hash[Symbol, untyped]
    def _rfc3339 str, limit: 128
      return {} if str.nil?
      s = prepare_parse_str(str, limit)
      h = {}
      if s =~ /\A([+-]?\d{4})-(\d{2})-(\d{2})[Tt\s](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|[+-]\d{2}:\d{2})\z/i
        h[:year] = $1.to_i
        h[:mon] = $2.to_i
        h[:mday] = $3.to_i
        extract_iso_time(h, $4, $5, $6, $7, $8)
      end
      h
    end

    #: (untyped, ?limit: untyped) -> Hash[Symbol, untyped]
    def _rfc2822 str, limit: 128
      return {} if str.nil?
      s = prepare_parse_str(str, limit)
      h = {}
      if s =~ /\A(?:(Sun|Mon|Tue|Wed|Thu|Fri|Sat)\s*,\s+)?(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(-?\d{2,})\s+(\d{2}):(\d{2})(?::(\d{2}))?\s+([+-]\d{4}|UT|GMT|[ECMP][DS]T|[A-IK-Z])\z/i
        h[:wday] = ABBR_DAY_MAP[$1.downcase] if $1
        h[:mday] = $2.to_i
        h[:mon] = ABBR_MONTH_MAP[$3.downcase]
        y_str = $4
        y = y_str.to_i
        y += (y < 50) ? 2000 : 1900 if y_str.length < 4
        h[:year] = y
        h[:hour] = $5.to_i
        h[:min] = $6.to_i
        h[:sec] = $7.to_i if $7
        h[:zone] = $8
        h[:offset] = zone_to_diff($8)
      end
      h
    end
    alias _rfc822 _rfc2822

    #: (untyped, ?limit: untyped) -> Hash[Symbol, untyped]
    def _httpdate str, limit: 128
      return {} if str.nil?
      s = prepare_parse_str(str, limit)
      h = {}
      if s =~ /\A(Sun|Mon|Tue|Wed|Thu|Fri|Sat),\s+(\d{2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(-?\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+(GMT)\z/i
        h[:wday] = ABBR_DAY_MAP[$1.downcase]
        h[:mday] = $2.to_i
        h[:mon] = ABBR_MONTH_MAP[$3.downcase]
        h[:year] = $4.to_i
        h[:hour] = $5.to_i
        h[:min] = $6.to_i
        h[:sec] = $7.to_i
        h[:zone] = $8
        h[:offset] = 0
      elsif s =~ /\A(Sunday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday),\s+(\d{2})-(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})\s+(GMT)\z/i
        h[:wday] = DAY_MAP[$1.downcase]
        h[:mday] = $2.to_i
        h[:mon] = ABBR_MONTH_MAP[$3.downcase]
        h[:year] = comp_year($4.to_i, true)
        h[:hour] = $5.to_i
        h[:min] = $6.to_i
        h[:sec] = $7.to_i
        h[:zone] = $8
        h[:offset] = 0
      elsif s =~ /\A(Sun|Mon|Tue|Wed|Thu|Fri|Sat)\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+(\d{4})\z/i
        h[:wday] = ABBR_DAY_MAP[$1.downcase]
        h[:mon] = ABBR_MONTH_MAP[$2.downcase]
        h[:mday] = $3.to_i
        h[:hour] = $4.to_i
        h[:min] = $5.to_i
        h[:sec] = $6.to_i
        h[:year] = $7.to_i
      end
      h
    end

    #: (untyped, ?limit: untyped) -> Hash[Symbol, untyped]
    def _jisx0301 str, limit: 128
      return {} if str.nil?
      s = prepare_parse_str(str, limit)
      if s =~ /\A([MTSHR])(\d{2})\.(\d{2})\.(\d{2})(?:[Tt](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?(Z|[+-]\d{2}(?::?\d{2})?)?)?\z/i
        h = {}
        base = case $1
        when "M", "m" then 1867
        when "T", "t" then 1911
        when "S", "s" then 1925
        when "H", "h" then 1988
        else 2018
        end
        h[:year] = base + $2.to_i
        h[:mon] = $3.to_i
        h[:mday] = $4.to_i
        extract_iso_time(h, $5, $6, $7, $8, $9) if $5
        return h
      end
      _iso8601_stripped(s)
    end

    #: (?untyped, ?untyped, ?limit: untyped) -> Date
    def iso8601 str = "-4712-01-01", sg = ITALY, limit: 128
      elem = _iso8601(str, limit: limit)
      new_by_frags(elem, sg)
    end
    alias xmlschema iso8601

    #: (?untyped, ?untyped, ?limit: untyped) -> Date
    def rfc3339 str = "-4712-01-01T00:00:00+00:00", sg = ITALY, limit: 128
      elem = _rfc3339(str, limit: limit)
      new_by_frags(elem, sg)
    end

    #: (?untyped, ?untyped, ?limit: untyped) -> Date
    def rfc2822 str = "Mon, 1 Jan -4712 00:00:00 +0000", sg = ITALY, limit: 128
      elem = _rfc2822(str, limit: limit)
      new_by_frags(elem, sg)
    end
    alias rfc822 rfc2822

    #: (?untyped, ?untyped, ?limit: untyped) -> Date
    def httpdate str = "Mon, 01 Jan -4712 00:00:00 GMT", sg = ITALY, limit: 128
      elem = _httpdate(str, limit: limit)
      new_by_frags(elem, sg)
    end

    #: (?untyped, ?untyped, ?limit: untyped) -> Date
    def jisx0301 str = "-4712-01-01", sg = ITALY, limit: 128
      elem = _jisx0301(str, limit: limit)
      new_by_frags(elem, sg)
    end

    private

    #: (String) -> Integer?
    def zone_to_diff str
      return 0 if str == "Z" || str == "z"
      return nil if str.empty?
      s = str
      last = s.getbyte(-1)
      if last == 32 || (last >= 9 && last <= 13)
        trim_end = s.bytesize - 1
        while trim_end > 0
          b = s.getbyte(trim_end - 1)
          break unless b == 32 || (b >= 9 && b <= 13)
          trim_end -= 1
        end
        return nil if trim_end == 0
        s = s.byteslice(0, trim_end)
      end
      b0 = s.getbyte(0)
      if s.bytesize > 3 && (b0 == 71 || b0 == 103 || b0 == 85 || b0 == 117) && s =~ /\A(?:GMT|UTC)([+-].+)\z/i
        s = $1
        b0 = s.getbyte(0)
      end
      if b0 == 43 || b0 == 45
        if s =~ /\A([+-])(\d{1,2})(?::(\d{1,2})(?::(\d{1,2}))?(?:[.,]\d+)?)?\z/
          sign = ($1 == "-") ? -1 : 1
          hr = $2.to_i
          if $3
            mn = $3.to_i
            sc = ($4) ? $4.to_i : 0
            return nil if hr >= 24 || mn >= 60 || sc >= 60
            return sign * (hr * 3600 + mn * 60 + sc)
          end
          return nil if hr > 24
          return sign * hr * 3600
        elsif s =~ /\A([+-])(\d{1,2})(\d{2})(\d{2})?\z/
          sign = ($1 == "-") ? -1 : 1
          hr = $2.to_i
          mn = $3.to_i
          sc = ($4) ? $4.to_i : 0
          return nil if hr >= 24 || mn >= 60 || sc >= 60
          return sign * (hr * 3600 + mn * 60 + sc)
        elsif s =~ /\A([+-])(\d{1,2})[.,](\d+)\z/
          sign = ($1 == "-") ? -1 : 1
          hr = $2.to_i
          return nil if hr >= 24
          frac_str = $3
          frac_len = frac_str.length
          frac_len -= 1 while frac_len > 0 && frac_str.getbyte(frac_len - 1) == 48
          return nil if frac_len > 4
          if frac_len == 0
            sec = hr * 3600
          else
            frac_digits = (frac_len == frac_str.length) ? frac_str : frac_str.byteslice(0, frac_len)
            denom = 10**frac_len
            num = frac_digits.to_i * 3600
            return nil unless num % denom == 0
            sec = hr * 3600 + num / denom
          end
          return nil if sec >= SECONDS_IN_DAY
          return sign * sec
        end
        return nil
      end
      ZONE_OFFSETS[s] || ZONE_OFFSETS[s.upcase]
    end

    #: (Integer, Integer, Numeric) -> Integer
    def first_day_of_month_jd y, m, sg
      fd = civil_to_jd(y, m, 1, sg)
      cy, cm, cd = jd_to_civil(fd, sg)
      (cy == y && cm == m && cd == 1) ? fd : sg.to_i
    end

    #: (Integer, Integer, Integer, Numeric) -> Integer?
    def resolve_civil_jd y, m, d, sg
      m = 13 + m if m < 0
      return nil if m < 1 || m > 12 || d == 0
      if d < 0
        ny, nm = m == 12 ? [y + 1, 1] : [y, m + 1]
        j = first_day_of_month_jd(ny, nm, sg) + d
        cy, cm, = jd_to_civil(j, sg)
        return (cy == y && cm == m) ? j : nil
      end
      last = last_day_of_month(y, m, sg)
      return nil if d > last
      j = civil_to_jd(y, m, d, sg)
      cy, cm, cd = jd_to_civil(j, sg)
      (cy == y && cm == m && cd == d) ? j : nil
    end

    #: (Integer, Integer, Numeric) -> Integer?
    def resolve_ordinal_jd y, d, sg
      return nil if d == 0
      days = days_in_year(y, sg)
      d = days + 1 + d if d < 0
      return nil if d < 1 || d > days
      j = ordinal_to_jd(y, d, sg)
      cy, cd = jd_to_ordinal(j, sg)
      (cy == y && cd == d) ? j : nil
    end

    #: (Integer, Integer, Integer, Numeric) -> Integer?
    def resolve_commercial_jd y, w, d, sg
      d = 8 + d if d < 0
      return nil if d < 1 || d > 7 || w == 0
      w = weeks_in_year(y, sg) + 1 + w if w < 0
      return nil if w < 1 || w > 53
      j = commercial_to_jd(y, w, d, sg)
      cy, cw, cd = jd_to_commercial(j, sg)
      (cy == y && cw == w && cd == d) ? j : nil
    end

    #: (untyped, untyped) -> String
    def prepare_parse_str str, limit
      s = coerce_str(str)
      len = s.bytesize
      unless limit.nil?
        limit = coerce_int(limit)
        if limit >= 0 && len > limit
          raise ArgumentError, "string length (#{len}) exceeds the limit #{limit}"
        end
      end
      return s if len == 0
      start_idx = 0
      while start_idx < len
        b = s.getbyte(start_idx)
        break unless b == 32 || (b >= 9 && b <= 13)
        start_idx += 1
      end
      return "" if start_idx == len
      end_idx = len
      while end_idx > start_idx
        b = s.getbyte(end_idx - 1)
        break unless b == 32 || (b >= 9 && b <= 13)
        end_idx -= 1
      end
      (start_idx == 0 && end_idx == len) ? s : s.byteslice(start_idx, end_idx - start_idx)
    end

    #: (String) -> Hash[Symbol, untyped]
    def _iso8601_stripped s
      h = {}
      return h if s.empty?

      if s =~ /\A([+-]?\d{4,})-(\d{2})-(\d{2})(?:[Tt](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?(Z|[+-]\d{2}(?::?\d{2})?)?)?\z/i
        h[:year] = $1.to_i
        h[:mon] = $2.to_i
        h[:mday] = $3.to_i
        extract_iso_time(h, $4, $5, $6, $7, $8) if $4
        return h
      end

      if s =~ /\A([+-]?\d{4})(\d{2})(\d{2})(?:[Tt](\d{2})(\d{2})(?:(\d{2})(?:[.,](\d+))?)?(Z|[+-]\d{2}(?::?\d{2})?)?)?\z/i
        h[:year] = $1.to_i
        h[:mon] = $2.to_i
        h[:mday] = $3.to_i
        extract_iso_time(h, $4, $5, $6, $7, $8) if $4
        return h
      end

      if s =~ /\A([+-]?\d{4,})-?W(\d{2})-?(\d)(?:[Tt](\d{2}):?(\d{2})(?::?(\d{2})(?:[.,](\d+))?)?(Z|[+-]\d{2}(?::?\d{2})?)?)?\z/i
        h[:cwyear] = $1.to_i
        h[:cweek] = $2.to_i
        h[:cwday] = $3.to_i
        extract_iso_time(h, $4, $5, $6, $7, $8) if $4
        return h
      end

      if s =~ /\A([+-]?\d{4,})-?(\d{3})(?:[Tt](\d{2}):?(\d{2})(?::?(\d{2})(?:[.,](\d+))?)?(Z|[+-]\d{2}(?::?\d{2})?)?)?\z/i
        h[:year] = $1.to_i
        h[:yday] = $2.to_i
        extract_iso_time(h, $3, $4, $5, $6, $7) if $3
        return h
      end

      if s =~ /\A([+-]?\d{4,})-(\d{2})\z/
        h[:year] = $1.to_i
        h[:mon] = $2.to_i
        return h
      end

      if s =~ /\A--(\d{2})-?(\d{2})\z/
        h[:mon] = $1.to_i
        h[:mday] = $2.to_i
        return h
      end

      h
    end

    #: (Hash[Symbol, untyped], String, String, String?, String?, String?) -> void
    def extract_iso_time h, hr, mn, sc, frac, z
      h[:hour] = hr.to_i
      h[:min] = mn.to_i
      h[:sec] = sc.to_i if sc
      h[:sec_fraction] = Rational(frac.to_i, 10 ** frac.length) if frac
      if z
        h[:zone] = z
        h[:offset] = zone_to_diff(z)
      end
    end

    #: (untyped) -> String
    def coerce_str val
      res = String.try_convert(val)
      raise TypeError, "no implicit conversion of #{val.class} into String" if res.nil?
      res
    end

    #: (untyped) -> Integer
    def coerce_int val
      res = Integer.try_convert(val)
      return res unless res.nil?
      if val.nil?
        raise TypeError, "no implicit conversion from nil to integer"
      elsif val.equal?(true)
        raise TypeError, "no implicit conversion of true into Integer"
      elsif val.equal?(false)
        raise TypeError, "no implicit conversion of false into Integer"
      else
        raise TypeError, "no implicit conversion of #{val.class} into Integer"
      end
    end

    #: (String, Integer, String, Hash[Symbol, untyped]) -> Integer?
    def strptime_into str, si, fmt, h
      fi = 0
      while fi < fmt.length
        if fmt[fi] == "%"
          fi += 1
          if fi >= fmt.length
            return nil unless str[si] == "%"
            return si + 1
          end
          spec = fmt[fi]
          fi += 1
          rest = str[si..]
          return nil unless rest
          case spec
          when "Y"
            pat = (fi < fmt.length && (fmt[fi] == "%" || (fmt[fi] >= "0" && fmt[fi] <= "9"))) ? /\A([+-]?\d{1,4})/ : /\A([+-]?\d+)/
            return nil unless rest =~ pat
            h.delete(:_y2)
            h[:year] = $1.to_i
            si += $1.length
          when "y"
            return nil unless rest =~ /\A(\d{1,2})/
            y = $1.to_i
            h[:_y2] = y
            h[:year] = comp_year(y, true)
            si += $1.length
          when "C"
            return nil unless rest =~ /\A(\d{1,2})/
            h[:_cent] = $1.to_i
            si += $1.length
          when "G"
            pat = (fi < fmt.length && (fmt[fi] == "%" || (fmt[fi] >= "0" && fmt[fi] <= "9"))) ? /\A([+-]?\d{1,4})/ : /\A([+-]?\d+)/
            return nil unless rest =~ pat
            h.delete(:_g2)
            h[:cwyear] = $1.to_i
            si += $1.length
          when "g"
            return nil unless rest =~ /\A(\d{1,2})/
            g = $1.to_i
            h[:_g2] = g
            h[:cwyear] = comp_year(g, true)
            si += $1.length
          when "V"
            return nil unless rest =~ /\A(\d{1,2})/
            v = $1.to_i
            return nil if v < 1 || v > 53
            h[:cweek] = v
            si += $1.length
          when "u"
            return nil unless rest =~ /\A([1-7])/
            h[:cwday] = $1.to_i
            si += 1
          when "w"
            return nil unless rest =~ /\A([0-6])/
            h[:wday] = $1.to_i
            si += 1
          when "j"
            return nil unless rest =~ /\A(\d{1,3})/
            v = $1.to_i
            return nil if v < 1 || v > 366
            h[:yday] = v
            si += $1.length
          when "U"
            return nil unless rest =~ /\A(\d{1,2})/
            v = $1.to_i
            return nil if v > 53
            h[:wnum0] = v
            si += $1.length
          when "W"
            return nil unless rest =~ /\A(\d{1,2})/
            v = $1.to_i
            return nil if v > 53
            h[:wnum1] = v
            si += $1.length
          when "m"
            return nil unless rest =~ /\A(\d{1,2})/
            v = $1.to_i
            return nil if v < 1 || v > 12
            h[:mon] = v
            si += $1.length
          when "d", "e"
            return nil unless rest =~ /\A(\s*\d{1,2})/
            v = $1.to_i
            return nil if v < 1 || v > 31
            h[:mday] = v
            si += $1.length
          when "H", "k"
            return nil unless rest =~ /\A(\s*\d{1,2})/
            v = $1.to_i
            return nil if v > 24
            h[:hour] = v
            si += $1.length
          when "I", "l"
            return nil unless rest =~ /\A(\s*\d{1,2})/
            v = $1.to_i
            return nil if v < 1 || v > 12
            h[:hour] = v
            si += $1.length
          when "M"
            return nil unless rest =~ /\A(\d{1,2})/
            v = $1.to_i
            return nil if v > 59
            h[:min] = v
            si += $1.length
          when "S"
            return nil unless rest =~ /\A(\d{1,2})/
            v = $1.to_i
            return nil if v > 60
            h[:sec] = v
            si += $1.length
          when "L"
            return nil unless rest =~ /\A(\d{1,3})/
            h[:sec_fraction] = Rational($1.to_i, 10 ** $1.length)
            si += $1.length
          when "N"
            return nil unless rest =~ /\A(\d{1,9})/
            h[:sec_fraction] = Rational($1.to_i, 10 ** $1.length)
            si += $1.length
          when "s"
            return nil unless rest =~ /\A([+-]?\d+)/
            h[:seconds] = $1.to_i
            si += $1.length
          when "Q"
            return nil unless rest =~ /\A([+-]?\d+)/
            h[:seconds] = Rational($1.to_i, 1000)
            si += $1.length
          when "p", "P"
            return nil unless rest =~ /\A(AM|PM)/i
            h[:_merid] = $1.upcase == "PM" ? 12 : 0
            si += 2
          when "b", "B", "h"
            return nil unless rest =~ /\A([A-Za-z]+)/
            m = month_index($1)
            return nil unless m
            h[:mon] = m
            si += $1.length
          when "a", "A"
            return nil unless rest =~ /\A([A-Za-z]+)/
            w = wday_index($1)
            return nil unless w
            h[:wday] = w
            si += $1.length
          when "z", "Z"
            return nil unless rest =~ /\A([+-]\d{2}(?::?\d{2})?|Z|[A-Za-z]{2,4})/i
            h[:zone] = $1
            h[:offset] = zone_to_diff($1)
            si += $1.length
          when "F"
            si = strptime_into(str, si, "%Y-%m-%d", h)
            return nil unless si
          when "T", "X"
            si = strptime_into(str, si, "%H:%M:%S", h)
            return nil unless si
          when "R"
            si = strptime_into(str, si, "%H:%M", h)
            return nil unless si
          when "r"
            si = strptime_into(str, si, "%I:%M:%S %p", h)
            return nil unless si
          when "D", "x"
            si = strptime_into(str, si, "%m/%d/%y", h)
            return nil unless si
          when "v"
            si = strptime_into(str, si, "%e-%b-%Y", h)
            return nil unless si
          when "c"
            si = strptime_into(str, si, "%a %b %e %H:%M:%S %Y", h)
            return nil unless si
          when "+"
            si = strptime_into(str, si, "%a %b %e %H:%M:%S %Z %Y", h)
            return nil unless si
          when "n", "t"
            start_si = si
            si += 1 while si < str.length && str[si] =~ /\s/
            return nil if si == start_si
          when "%"
            return nil unless str[si] == "%"
            si += 1
          else
            return nil
          end
        elsif fmt[fi] =~ /\s/
          fi += 1
          start_si = si
          si += 1 while si < str.length && str[si] =~ /\s/
          return nil if si == start_si
        else
          return nil unless str[si] == fmt[fi]
          fi += 1
          si += 1
        end
      end
      si
    end

    #: (Hash[Symbol, untyped], Numeric, ?allow_time_only: bool) -> Integer
    def frags_to_jd elem, sg, allow_time_only: false
      raise Date::Error, "invalid date" if elem.empty?

      if (sec = elem[:seconds])
        return 2440588 + (sec.to_r + (elem[:offset] || 0)).div(SECONDS_IN_DAY)
      end

      if elem[:wnum0] || (elem[:year] && !elem[:mon] && !elem[:mday] && !elem[:yday] && !elem[:wnum1] && elem[:wday])
        y = elem[:year] || Date.today(sg).year
        wnum0 = elem[:wnum0] || 0
        w = elem[:wday] || (elem[:cwday] ? elem[:cwday] % 7 : 0)
        jan1 = first_day_of_month_jd(y, 1, sg)
        first_sun = jan1 + ((0 - jd_to_wday(jan1)) % 7)
        j = first_sun + (wnum0 - 1) * 7 + w
        raise Date::Error, "invalid date" if jd_to_civil(j, sg)[0] != y
        return j
      end

      if elem[:wnum1]
        y = elem[:year] || Date.today(sg).year
        w = elem[:wday] || (elem[:cwday] ? elem[:cwday] % 7 : nil)
        dw = w ? (w == 0 ? 6 : w - 1) : 0
        jan1 = first_day_of_month_jd(y, 1, sg)
        first_mon = jan1 + ((1 - jd_to_wday(jan1)) % 7)
        j = first_mon + (elem[:wnum1] - 1) * 7 + dw
        raise Date::Error, "invalid date" if jd_to_civil(j, sg)[0] != y
        return j
      end

      if elem[:cwyear] || elem[:cweek]
        t = Date.today(sg)
        return Date.commercial(elem[:cwyear] || t.cwyear, elem[:cweek] || 1, elem[:cwday] || 1, sg).jd
      end

      if elem[:yday]
        y = elem[:year] || Date.today(sg).year
        return Date.ordinal(y, elem[:yday], sg).jd
      end

      if elem[:year] || elem[:mon] || elem[:mday]
        raise Date::Error, "invalid date" if elem[:year] && !elem[:mon] && !elem[:mday] && elem[:cwday]
        if elem[:year]
          y = elem[:year]
          m = elem[:mon] || 1
          d = elem[:mday] || 1
        elsif elem[:mon]
          y = Date.today(sg).year
          m = elem[:mon]
          d = elem[:mday] || 1
        else
          t = Date.today(sg)
          y = t.year
          m = t.mon
          d = elem[:mday]
        end
        return Date.civil(y, m, d, sg).jd
      end

      if elem[:cwday]
        t = Date.today(sg)
        return Date.commercial(t.cwyear, t.cweek, elem[:cwday], sg).jd
      end

      if elem[:wday]
        t = Date.today(sg)
        return t.jd - t.wday + elem[:wday]
      end

      if allow_time_only && (elem[:hour] || elem[:min] || elem[:sec])
        return Date.today(sg).jd
      end

      raise Date::Error, "invalid date"
    end

    #: (Hash[Symbol, untyped], untyped) -> Date
    def new_by_frags elem, sg
      sg = new_sg(sg)
      j = frags_to_jd(elem, sg)
      new!(j, 0, sg)
    end

    #: (Integer, Integer, Numeric) -> Integer
    def last_day_of_month y, m, sg
      return 31 if m == 1 || m == 3 || m == 5 || m == 7 || m == 8 || m == 10 || m == 12
      return 30 if m != 2
      leap = if sg == JULIAN
        julian_leap?(y)
      elsif sg == GREGORIAN
        gregorian_leap?(y)
      else
        civil_to_jd(y, 2, 28, sg) < sg ? julian_leap?(y) : gregorian_leap?(y)
      end
      leap ? 29 : 28
    end

    #: (Integer, Numeric) -> Integer
    def days_in_year y, sg
      first_day_of_month_jd(y + 1, 1, sg) - first_day_of_month_jd(y, 1, sg)
    end

    #: (Integer, Numeric) -> Integer
    def weeks_in_year y, sg
      (commercial_to_jd(y + 1, 1, 1, sg) - commercial_to_jd(y, 1, 1, sg)) / 7
    end

    #: (Integer, bool) -> Integer
    def comp_year y, comp
      return y unless comp
      y >= 69 ? 1900 + y : 2000 + y
    end

    #: (String) -> Integer?
    def month_index name
      n = name.downcase
      ABBR_MONTHNAMES.each_with_index do |abbr, i|
        next unless abbr
        return i if abbr.downcase == n || MONTHNAMES[i].downcase == n
      end
      nil
    end

    #: (String) -> Integer?
    def wday_index name
      n = name.downcase
      ABBR_DAYNAMES.each_with_index do |abbr, i|
        return i if abbr.downcase == n || DAYNAMES[i].downcase == n
      end
      nil
    end
  end

  #: (Integer, Numeric, Numeric) -> void
  def initialize_internal jd, df, sg
    @jd = jd
    @df = df
    @sg = sg
    @of = 0
  end
  private :initialize_internal

  #: () -> Integer
  def jd
    @jd
  end

  #: () -> Integer
  def mjd
    @jd - 2400001
  end

  #: () -> Integer
  def ld
    @jd - 2299160
  end

  #: () -> Rational
  def ajd
    Rational(@jd * 2 - 1, 2) + Rational(@df, SECONDS_IN_DAY) - Rational(@of, SECONDS_IN_DAY)
  end

  #: () -> Rational
  def amjd
    ajd - Rational(4800001, 2)
  end

  #: () -> Rational
  def day_fraction
    Rational(@df, SECONDS_IN_DAY)
  end

  #: () -> Numeric
  def start
    @sg
  end

  #: (?Numeric) -> Date
  def new_start sg = ITALY
    self.class.new!(@jd, @df, self.class.new_sg(sg))
  end

  #: () -> Date
  def italy
    new_start(ITALY)
  end

  #: () -> Date
  def england
    new_start(ENGLAND)
  end

  #: () -> Date
  def julian
    new_start(JULIAN)
  end

  #: () -> Date
  def gregorian
    new_start(GREGORIAN)
  end

  #: () -> bool
  def julian?
    @jd < @sg
  end

  #: () -> bool
  def gregorian?
    !julian?
  end

  #: () -> Integer
  def year
    self.class.jd_to_civil(@jd, @sg)[0]
  end

  #: () -> Integer
  def mon
    self.class.jd_to_civil(@jd, @sg)[1]
  end
  alias month mon

  #: () -> Integer
  def mday
    self.class.jd_to_civil(@jd, @sg)[2]
  end
  alias day mday

  #: () -> Integer
  def yday
    self.class.jd_to_ordinal(@jd, @sg)[1]
  end

  #: () -> Integer
  def wday
    (@jd + 1) % 7
  end

  #: () -> Integer
  def cwyear
    self.class.jd_to_commercial(@jd, @sg)[0]
  end

  #: () -> Integer
  def cweek
    self.class.jd_to_commercial(@jd, @sg)[1]
  end

  #: () -> Integer
  def cwday
    w = wday
    w == 0 ? 7 : w
  end

  #: () -> bool
  def leap?
    y = year
    julian? ? self.class.julian_leap?(y) : self.class.gregorian_leap?(y)
  end

  #: () -> bool
  def sunday?;    wday == 0; end
  #: () -> bool
  def monday?;    wday == 1; end
  #: () -> bool
  def tuesday?;   wday == 2; end
  #: () -> bool
  def wednesday?; wday == 3; end
  #: () -> bool
  def thursday?;  wday == 4; end
  #: () -> bool
  def friday?;    wday == 5; end
  #: () -> bool
  def saturday?;  wday == 6; end

  #: (Numeric) -> Date
  def + n
    raise TypeError, "expected numeric" unless n.is_a?(Numeric)
    case n
    when Integer
      self.class.new!(@jd + n, @df, @sg)
    else
      total = @jd * SECONDS_IN_DAY + @df + (n * SECONDS_IN_DAY).to_r
      new_jd, new_df = total.divmod(SECONDS_IN_DAY)
      self.class.new!(new_jd, new_df, @sg)
    end
  end

  #: (Numeric) -> Date
  #: (Date) -> Rational
  def - x
    case x
    when Numeric
      self + (-x)
    when Date
      ajd - x.ajd
    else
      raise TypeError, "expected numeric or date"
    end
  end

  #: (?Numeric) -> Date
  def next_day n = 1
    self + n
  end

  #: (?Numeric) -> Date
  def prev_day n = 1
    self - n
  end

  #: () -> Date
  def succ
    self + 1
  end
  alias next succ

  #: (Numeric) -> Date
  def >> n
    self.class.new!(shift_months_jd(n), @df, @sg)
  end

  #: (Numeric) -> Date
  def << n
    raise TypeError, "expected numeric" unless n.is_a?(Numeric)
    self >> (-n)
  end

  #: (?Numeric) -> Date
  def next_month n = 1
    self >> n
  end

  #: (?Numeric) -> Date
  def prev_month n = 1
    self << n
  end

  #: (?Numeric) -> Date
  def next_year n = 1
    self >> (n * 12)
  end

  #: (?Numeric) -> Date
  def prev_year n = 1
    self << (n * 12)
  end

  #: (untyped) -> Integer?
  def <=> other
    case other
    when Date
      ajd <=> other.ajd
    when Numeric
      ajd <=> other
    else
      begin
        l, r = other.coerce(self)
        l <=> r
      rescue NoMethodError
        nil
      end
    end
  end

  #: (untyped) -> bool?
  def === other
    case other
    when Date
      @jd == other.jd
    when Numeric
      @jd == other
    else
      begin
        l, r = other.coerce(self)
        l === r
      rescue NoMethodError
        nil
      end
    end
  end

  #: (untyped) -> Hash[Symbol, Integer]
  def deconstruct_keys keys
    if keys.nil?
      y, m, d = self.class.jd_to_civil(@jd, @sg)
      return { year: y, month: m, day: d, yday: yday, wday: wday }
    end
    unless keys.is_a?(Array)
      raise TypeError, "wrong argument type #{keys.class} (expected Array or nil)"
    end
    y = m = d = nil
    h = {}
    keys.each do |k|
      case k
      when :year
        y, m, d = self.class.jd_to_civil(@jd, @sg) if y.nil?
        h[:year] = y
      when :month
        y, m, d = self.class.jd_to_civil(@jd, @sg) if y.nil?
        h[:month] = m
      when :day
        y, m, d = self.class.jd_to_civil(@jd, @sg) if y.nil?
        h[:day] = d
      when :yday then h[:yday] = yday
      when :wday then h[:wday] = wday
      end
    end
    h
  end

  #: (untyped) -> bool
  def eql? other
    other.is_a?(Date) && self == other
  end

  #: () -> Integer
  def hash
    ajd.hash
  end

  #: (Date, ?Numeric) { (Date) -> void } -> self
  #: (Date, ?Numeric) -> Enumerator[Date, self]
  def step limit, step = 1
    return enum_for(:step, limit, step) unless block_given?
    raise ArgumentError, "step can't be 0" if step == 0
    cur = self
    if step > 0
      while cur <= limit
        yield cur
        cur += step
      end
    else
      while cur >= limit
        yield cur
        cur += step
      end
    end
    self
  end

  #: (Date) { (Date) -> void } -> self
  #: (Date) -> Enumerator[Date, self]
  def upto max, &block
    step(max, 1, &block)
  end

  #: (Date) { (Date) -> void } -> self
  #: (Date) -> Enumerator[Date, self]
  def downto min, &block
    step(min, -1, &block)
  end

  #: () -> String
  def to_s
    format("%.4d-%02d-%02d", year, mon, mday)
  end

  #: () -> String
  def inspect
    # CRuby's format: UTC day number and seconds, nanoseconds, offset, calendar reform day.
    jd, df = (@jd * SECONDS_IN_DAY + @df - @of).divmod(SECONDS_IN_DAY)
    ns = ((df - df.floor) * 1_000_000_000).floor
    "#<#{self.class}: #{to_s} ((#{jd}j,#{df.floor}s,#{ns}n),#{format("%+d", @of)}s,#{format("%.0f", @sg)}j)>"
  end

  #: () -> String
  def iso8601
    to_s
  end
  alias xmlschema iso8601
  alias rfc3339 iso8601

  #: () -> String
  def asctime
    strftime("%a %b %e %H:%M:%S %Y")
  end
  alias ctime asctime

  #: () -> String
  def rfc2822
    strftime("%a, %-d %b %Y %T %z")
  end
  alias rfc822 rfc2822

  #: () -> String
  def httpdate
    new_offset_utc = self.class == Date ? self : new_offset(0)
    new_offset_utc.strftime("%a, %d %b %Y %T GMT")
  end

  #: () -> String
  def jisx0301
    return strftime("%F") if @jd < 2405160
    y, m, d = self.class.jd_to_civil(@jd, @sg)
    if @jd >= 2458605
      era = "R"
      base = 2018
    elsif @jd >= 2447535
      era = "H"
      base = 1988
    elsif @jd >= 2424875
      era = "S"
      base = 1925
    elsif @jd >= 2419614
      era = "T"
      base = 1911
    else
      era = "M"
      base = 1867
    end
    format("%s%02d.%02d.%02d", era, y - base, m, d)
  end

  #: (?String) -> String
  def strftime fmt = "%F"
    y = year
    m = mon
    d = mday
    w = wday
    yd = yday
    cwy = cwyear
    cww = cweek
    cwwd = cwday
    hr = hour_val
    mn = min_val
    sc = sec_val
    sf = sec_fraction_val

    out = +""
    i = 0
    while i < fmt.length
      ch = fmt[i]
      if ch != "%"
        out << ch
        i += 1
        next
      end
      pct_start = i
      i += 1
      if i >= fmt.length
        out << "%"
        break
      end

      flags = +""
      while i < fmt.length && fmt[i] =~ /[-_0^#]/
        flags << fmt[i]
        i += 1
      end
      width = 0
      while i < fmt.length && fmt[i] >= "0" && fmt[i] <= "9"
        width = width * 10 + fmt[i].to_i
        i += 1
      end
      colons = 0
      while i < fmt.length && fmt[i] == ":"
        colons += 1
        i += 1
      end
      if i >= fmt.length
        out << fmt[pct_start..]
        break
      end
      spec = fmt[i]
      i += 1

      piece = case spec
      when "%" then format_str("%", width, flags)
      when "n" then format_str("\n", width, flags)
      when "t" then format_str("\t", width, flags)
      when "Y" then format_year(y, width, flags)
      when "y" then format_num(y % 100, width > 0 ? width : 2, flags, "0")
      when "C" then format_num(y / 100, width > 0 ? width : 2, flags, "0")
      when "m" then format_num(m, width > 0 ? width : 2, flags, "0")
      when "d" then format_num(d, width > 0 ? width : 2, flags, "0")
      when "e" then format_num(d, width > 0 ? width : 2, flags, " ")
      when "j" then format_num(yd, width > 0 ? width : 3, flags, "0")
      when "u" then cwwd.to_s
      when "w" then w.to_s
      when "A" then format_str(DAYNAMES[w], width, flags)
      when "a" then format_str(ABBR_DAYNAMES[w], width, flags)
      when "B" then format_str(MONTHNAMES[m], width, flags)
      when "b", "h" then format_str(ABBR_MONTHNAMES[m], width, flags)
      when "G" then format_year(cwy, width, flags)
      when "g" then format_num(cwy % 100, width > 0 ? width : 2, flags, "0")
      when "V" then format_num(cww, width > 0 ? width : 2, flags, "0")
      when "U" then format_num((yd + 6 - w) / 7, width > 0 ? width : 2, flags, "0")
      when "W" then format_num((yd + 6 - ((w + 6) % 7)) / 7, width > 0 ? width : 2, flags, "0")
      when "H" then format_num(hr, width > 0 ? width : 2, flags, "0")
      when "k" then format_num(hr, width > 0 ? width : 2, flags, " ")
      when "I" then format_num((hr % 12) == 0 ? 12 : (hr % 12), width > 0 ? width : 2, flags, "0")
      when "l" then format_num((hr % 12) == 0 ? 12 : (hr % 12), width > 0 ? width : 2, flags, " ")
      when "M" then format_num(mn, width > 0 ? width : 2, flags, "0")
      when "S" then format_num(sc, width > 0 ? width : 2, flags, "0")
      when "L" then format("%03d", (sf * 1000).to_i)
      when "N"
        digits = width > 0 ? width : 9
        format("%0#{digits}d", (sf * (10 ** digits)).to_i)
      when "p" then format_str(hr < 12 ? "AM" : "PM", width, flags, hash_downcase: true)
      when "P" then format_str(hr < 12 ? "am" : "pm", width, flags)
      when "z"
        sign = @of < 0 ? "-" : "+"
        abs_of = @of.abs
        oh, rem = abs_of.divmod(3600)
        om, os = rem.divmod(60)
        case colons
        when 0 then format("%s%02d%02d", sign, oh, om)
        when 1 then format("%s%02d:%02d", sign, oh, om)
        else        format("%s%02d:%02d:%02d", sign, oh, om, os)
        end
      when "Z" then format_str(zone, width, flags)
      when "s" then format_num(((@jd - 2440588) * SECONDS_IN_DAY + @df - @of).floor, width, flags, "0")
      when "Q" then format_num((((@jd - 2440588) * SECONDS_IN_DAY + @df - @of) * 1000).floor, width, flags, "0")
      when "F" then format("%.4d-%02d-%02d", y, m, d)
      when "T", "X" then format("%02d:%02d:%02d", hr, mn, sc)
      when "R" then format("%02d:%02d", hr, mn)
      when "r" then format("%02d:%02d:%02d %s", (hr % 12) == 0 ? 12 : (hr % 12), mn, sc, hr < 12 ? "AM" : "PM")
      when "D", "x" then format("%02d/%02d/%02d", m, d, y % 100)
      when "v" then format("%2d-%s-%4d", d, ABBR_MONTHNAMES[m].upcase, y)
      when "c" then format_str(strftime("%a %b %e %T %Y"), width, flags.delete("#"))
      when "+" then format_str(strftime("%a %b %e %H:%M:%S %Z %Y"), width, flags.delete("#"))
      else "%#{spec}"
      end
      out << piece
    end
    out
  end

  #: () -> String
  def zone
    return "+00:00" if @of == 0
    sign = @of < 0 ? "-" : "+"
    oh, rem = @of.abs.divmod(3600)
    om = rem / 60
    format("%s%02d:%02d", sign, oh, om)
  end

  #: () -> Date
  def to_date
    self.class == Date ? self : Date.new!(@jd, 0, @sg)
  end

  #: () -> DateTime
  def to_datetime
    DateTime.new!(@jd, @df, @sg, @of)
  end

  # Local midnight of the proleptic Gregorian day.
  #: () -> Time
  def to_time
    d = julian? ? gregorian : self
    Time.local(d.year, d.mon, d.mday)
  end

  #: () -> [Integer, Numeric, Numeric, Integer]
  def marshal_dump
    [@jd, @df, @sg, @of]
  end

  #: ([Integer, Numeric, Numeric, Integer]) -> void
  def marshal_load ary
    @jd, @df, @sg, @of = ary
  end

  private

  #: () -> Integer
  def hour_val; 0; end
  #: () -> Integer
  def min_val; 0; end
  #: () -> Integer
  def sec_val; 0; end
  #: () -> Numeric
  def sec_fraction_val; 0; end

  #: (Numeric) -> Integer
  def shift_months_jd n
    raise TypeError, "expected numeric" unless n.is_a?(Numeric)
    y, m, d = self.class.jd_to_civil(@jd, @sg)
    total_m = (y * 12 + (m - 1)) + n
    ny, nm0 = total_m.divmod(12)
    nm = nm0.to_i + 1
    nd = d
    until self.class.valid_civil?(ny, nm, nd, @sg)
      nd -= 1
      raise Date::Error, "invalid date" if nd < 1
    end
    self.class.civil_to_jd(ny, nm, nd, @sg)
  end

  #: (Integer, Integer, String) -> String
  def format_year y, width, flags
    if width > 0
      format_num(y, width, flags, "0")
    else
      # Default %Y pads to 4 digits excluding the minus sign (e.g. -1 -> "-0001").
      s = y.abs.to_s
      sign = y < 0 ? "-" : ""
      return "#{sign}#{s}" if flags.include?("-") || s.length >= 4
      pad = last_pad_flag(flags) || "0"
      if pad == "0"
        "#{sign}#{"0" * (4 - s.length)}#{s}"
      else
        "#{" " * (4 - s.length)}#{sign}#{s}"
      end
    end
  end

  #: (Integer, Integer, String, String) -> String
  def format_num num, width, flags, default_pad
    s = num.abs.to_s
    sign = num < 0 ? "-" : ""
    return "#{sign}#{s}" if flags.include?("-")
    pad = last_pad_flag(flags) || default_pad
    if s.length + sign.length < width
      if pad == "0"
        "#{sign}#{"0" * (width - s.length - sign.length)}#{s}"
      else
        "#{" " * (width - s.length - sign.length)}#{sign}#{s}"
      end
    else
      "#{sign}#{s}"
    end
  end

  #: (String, Integer, String, ?hash_downcase: bool) -> String
  def format_str str, width, flags, hash_downcase: false
    s = if flags.include?("^")
      str.upcase
    elsif flags.include?("#")
      hash_downcase ? str.downcase : str.upcase
    else
      str
    end
    return s if width <= s.length || flags.include?("-")
    pad = last_pad_flag(flags) || " "
    "#{pad * (width - s.length)}#{s}"
  end

  #: (String) -> String?
  def last_pad_flag flags
    i = flags.length - 1
    while i >= 0
      c = flags[i]
      return "0" if c == "0"
      return " " if c == "_"
      i -= 1
    end
    nil
  end
end

class DateTime < Date
  OMITTED = Object.new.freeze
  private_constant :OMITTED

  class << self
    #: (?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped) -> DateTime
    def civil y = -4712, m = 1, d = 1, h = OMITTED, min = OMITTED, s = OMITTED, of = 0, sg = Date::ITALY
      sg = new_sg(sg)
      y_int = coerce_year_int(y)
      m_int = coerce_num_int(m)
      if d.is_a?(Integer)
        d_int = d
        d_frac = 0
        d_float = false
      else
        d_int, d_frac, d_float = split_non_int_frac(d)
      end
      j = resolve_civil_jd(y_int, m_int, d_int, sg)
      build_datetime(j, d_frac, d_float, h, min, s, of, sg)
    end
    alias new civil

    #: (?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped) -> DateTime
    def jd jd = 0, h = OMITTED, min = OMITTED, s = OMITTED, of = 0, sg = Date::ITALY
      sg = new_sg(sg)
      if jd.is_a?(Integer)
        jd_int = jd
        jd_frac = 0
        jd_float = false
      else
        jd_int, jd_frac, jd_float = split_non_int_frac(jd)
      end
      build_datetime(jd_int, jd_frac, jd_float, h, min, s, of, sg)
    end

    #: (?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped) -> DateTime
    def ordinal y = -4712, d = 1, h = OMITTED, min = OMITTED, s = OMITTED, of = 0, sg = Date::ITALY
      sg = new_sg(sg)
      y_int = coerce_year_int(y)
      if d.is_a?(Integer)
        d_int = d
        d_frac = 0
        d_float = false
      else
        d_int, d_frac, d_float = split_non_int_frac(d)
      end
      j = resolve_ordinal_jd(y_int, d_int, sg)
      build_datetime(j, d_frac, d_float, h, min, s, of, sg)
    end

    #: (?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped, ?untyped) -> DateTime
    def commercial y = -4712, w = 1, d = 1, h = OMITTED, min = OMITTED, s = OMITTED, of = 0, sg = Date::ITALY
      sg = new_sg(sg)
      y_int = coerce_year_int(y)
      w_int = coerce_num_int(w)
      if d.is_a?(Integer)
        d_int = d
        d_frac = 0
        d_float = false
      else
        d_int, d_frac, d_float = split_non_int_frac(d)
      end
      j = resolve_commercial_jd(y_int, w_int, d_int, sg)
      build_datetime(j, d_frac, d_float, h, min, s, of, sg)
    end

    #: (?Numeric) -> DateTime
    def now sg = Date::ITALY
      Time.now.to_datetime.new_start(sg)
    end

    #: (?Integer, ?Numeric, ?Numeric, ?Integer) -> DateTime
    def new! jd = 0, df = 0, sg = Date::ITALY, of = 0
      obj = allocate
      obj.send(:initialize_dt, jd, df, sg, of)
      obj
    end

    #: (?string, ?bool, ?Numeric) -> DateTime
    def parse str = "-4712-01-01T00:00:00+00:00", comp = true, sg = Date::ITALY
      elem = _parse(str, comp)
      dt_from_frags(elem, sg)
    end

    #: (?string, ?string, ?Numeric) -> DateTime
    def strptime str = "-4712-01-01T00:00:00+00:00", fmt = "%FT%T%z", sg = Date::ITALY
      elem = _strptime(str, fmt)
      raise Date::Error, "invalid date" unless elem
      dt_from_frags(elem, sg)
    end

    #: (?untyped, ?untyped, ?limit: untyped) -> DateTime
    def iso8601 str = "-4712-01-01T00:00:00+00:00", sg = Date::ITALY, limit: 128
      elem = _iso8601(str, limit: limit)
      dt_from_frags(elem, sg)
    end
    alias xmlschema iso8601

    #: (?untyped, ?untyped, ?limit: untyped) -> DateTime
    def rfc3339 str = "-4712-01-01T00:00:00+00:00", sg = Date::ITALY, limit: 128
      elem = _rfc3339(str, limit: limit)
      dt_from_frags(elem, sg)
    end

    #: (?untyped, ?untyped, ?limit: untyped) -> DateTime
    def rfc2822 str = "Mon, 1 Jan -4712 00:00:00 +0000", sg = Date::ITALY, limit: 128
      elem = _rfc2822(str, limit: limit)
      dt_from_frags(elem, sg)
    end
    alias rfc822 rfc2822

    #: (?untyped, ?untyped, ?limit: untyped) -> DateTime
    def httpdate str = "Mon, 01 Jan -4712 00:00:00 GMT", sg = Date::ITALY, limit: 128
      elem = _httpdate(str, limit: limit)
      dt_from_frags(elem, sg)
    end

    #: (?untyped, ?untyped, ?limit: untyped) -> DateTime
    def jisx0301 str = "-4712-01-01T00:00:00+00:00", sg = Date::ITALY, limit: 128
      elem = _jisx0301(str, limit: limit)
      dt_from_frags(elem, sg)
    end

    private

    #: (untyped) -> Integer
    def coerce_year_int val
      raise TypeError, "expected numeric" unless val.is_a?(Numeric)
      return val if val.is_a?(Integer)
      val.floor
    end

    #: (untyped) -> Integer
    def coerce_num_int val
      raise TypeError, "expected numeric" unless val.is_a?(Numeric)
      return val if val.is_a?(Integer)
      val.to_i
    end

    #: (untyped, ?String) -> [Integer, Numeric, bool]
    def split_non_int_frac val, label = "numeric"
      raise TypeError, "invalid #{label} (not numeric)" unless val.is_a?(Numeric)
      q, rem = val.divmod(1)
      [q, rem, val.is_a?(Float)]
    end

    #: (Numeric, bool, Integer) -> Numeric
    def scale_frac frac, is_float, scale
      return Rational((frac * scale * 1_000_000_000).round, 1_000_000_000) if is_float
      frac * scale
    end

    #: (Integer?, Numeric, bool, untyped, untyped, untyped, untyped, untyped) -> DateTime
    def build_datetime base_jd, d_frac, d_float, h, min, s, of, sg
      of_sec = normalize_offset(of)
      has_h = !h.equal?(OMITTED)
      has_min = !min.equal?(OMITTED)
      has_s = !s.equal?(OMITTED)

      h_frac = 0
      h_float = false
      if !has_h
        h_int = 0
      elsif h.is_a?(Integer)
        h_int = h
      else
        h_int, h_frac, h_float = split_non_int_frac(h, "hour")
      end

      min_frac = 0
      min_float = false
      if !has_min
        min_int = 0
      elsif min.is_a?(Integer)
        min_int = min
      else
        min_int, min_frac, min_float = split_non_int_frac(min, "minute")
      end

      s_frac = 0
      s_float = false
      if !has_s
        s_int = 0
      elsif s.is_a?(Integer)
        s_int = s
      else
        s_int, s_frac, s_float = split_non_int_frac(s, "second")
      end

      raise Date::Error, "invalid fraction" if d_frac != 0 && (has_h || has_min || has_s)
      raise Date::Error, "invalid fraction" if h_frac != 0 && (has_min || has_s)
      raise Date::Error, "invalid fraction" if min_frac != 0 && has_s
      raise Date::Error, "invalid date" unless base_jd

      if d_frac != 0
        df = scale_frac(d_frac, d_float, Date::SECONDS_IN_DAY)
      else
        h_int += 24 if h_int < 0
        min_int += 60 if min_int < 0
        s_int += 60 if s_int < 0
        raise Date::Error, "invalid date" if h_int < 0 || h_int > 24 || min_int < 0 || min_int >= 60 || s_int < 0 || s_int >= 60
        raise Date::Error, "invalid date" if h_int == 24 && (min_int != 0 || s_int != 0)

        df = h_int * 3600 + min_int * 60 + s_int
        df += scale_frac(h_frac, h_float, 3600) if h_frac != 0
        df += scale_frac(min_frac, min_float, 60) if min_frac != 0
        df += scale_frac(s_frac, s_float, 1) if s_frac != 0
      end

      if df >= 0 && df < Date::SECONDS_IN_DAY
        new!(base_jd, df, sg, of_sec)
      else
        jd_adj, df_adj = df.divmod(Date::SECONDS_IN_DAY)
        new!(base_jd + jd_adj, df_adj, sg, of_sec)
      end
    end

    #: (Hash[Symbol, untyped], untyped) -> DateTime
    def dt_from_frags elem, sg
      sg = new_sg(sg)
      if (sec = elem[:seconds])
        of_sec = elem[:offset] || 0
        total = sec.to_r + of_sec
        days, df = total.divmod(Date::SECONDS_IN_DAY)
        return new!(2440588 + days, df, sg, of_sec)
      end
      j = frags_to_jd(elem, sg, allow_time_only: true)
      hr = elem[:hour] || 0
      mn = elem[:min] || 0
      sc = (elem[:sec] || 0) + (elem[:sec_fraction] || 0)
      raise Date::Error, "invalid date" if hr < 0 || hr > 24 || mn < 0 || mn >= 60 || sc < 0 || sc >= 60
      raise Date::Error, "invalid date" if hr == 24 && (mn != 0 || sc != 0)
      of_sec = elem[:offset] || 0
      df = hr * 3600 + mn * 60 + sc
      jd_adj, df_adj = df.divmod(Date::SECONDS_IN_DAY)
      new!(j + jd_adj, df_adj, sg, of_sec)
    end

    #: (untyped) -> Integer
    def normalize_offset of
      case of
      when String
        d = zone_to_diff(of)
        (d.nil? || d.abs > Date::SECONDS_IN_DAY) ? 0 : d
      when Integer
        (of.abs > 1) ? 0 : of * Date::SECONDS_IN_DAY
      when Float
        return 0 unless of >= -1 && of <= 1
        (of * Date::SECONDS_IN_DAY).round
      when Numeric
        sec = (of.to_r * Date::SECONDS_IN_DAY).round
        (sec.abs > Date::SECONDS_IN_DAY) ? 0 : sec
      else
        raise TypeError, "expected numeric or string"
      end
    end
  end

  #: (Integer, Numeric, Numeric, Integer) -> void
  def initialize_dt jd, df, sg, of
    @jd = jd
    @df = df
    @sg = sg
    @of = of
  end
  private :initialize_dt

  #: () -> Integer
  def hour
    @df.to_i / 3600
  end

  #: () -> Integer
  def min
    (@df.to_i % 3600) / 60
  end
  alias minute min

  #: () -> Integer
  def sec
    @df.to_i % 60
  end
  alias second sec

  #: () -> Rational
  def sec_fraction
    (@df - @df.to_i).to_r
  end
  alias second_fraction sec_fraction

  #: () -> Rational
  def offset
    Rational(@of, SECONDS_IN_DAY)
  end

  #: (?untyped) -> DateTime
  def new_offset of = 0
    new_of = self.class.send(:normalize_offset, of)
    total = @jd * SECONDS_IN_DAY + @df - @of + new_of
    new_jd, new_df = total.divmod(SECONDS_IN_DAY)
    self.class.new!(new_jd, new_df, @sg, new_of)
  end

  #: (?Numeric) -> DateTime
  def new_start sg = ITALY
    self.class.new!(@jd, @df, self.class.new_sg(sg), @of)
  end

  #: (Numeric) -> DateTime
  def + n
    raise TypeError, "expected numeric" unless n.is_a?(Numeric)
    case n
    when Integer
      self.class.new!(@jd + n, @df, @sg, @of)
    else
      total = @jd * SECONDS_IN_DAY + @df + (n * SECONDS_IN_DAY).to_r
      new_jd, new_df = total.divmod(SECONDS_IN_DAY)
      self.class.new!(new_jd, new_df, @sg, @of)
    end
  end

  #: (Numeric) -> DateTime
  def >> n
    self.class.new!(shift_months_jd(n), @df, @sg, @of)
  end

  #: (untyped) -> Hash[Symbol, untyped]
  def deconstruct_keys keys
    if keys.nil?
      y, m, d = self.class.jd_to_civil(@jd, @sg)
      return {
        year: y, month: m, day: d, yday: yday, wday: wday,
        hour: hour, min: min, sec: sec, sec_fraction: sec_fraction, zone: zone
      }
    end
    h = super(keys)
    keys.each do |k|
      case k
      when :hour         then h[:hour] = hour
      when :min          then h[:min] = min
      when :sec          then h[:sec] = sec
      when :sec_fraction then h[:sec_fraction] = sec_fraction
      when :zone         then h[:zone] = zone
      end
    end
    h
  end

  #: () -> String
  def to_s
    strftime("%FT%T%:z")
  end

  #: (?untyped) -> String
  def iso8601 n = 0
    n = self.class.send(:coerce_int, n) unless n.is_a?(Integer)
    if n > 0
      strftime("%FT%T.%#{n}N%:z")
    else
      to_s
    end
  end
  alias xmlschema iso8601
  alias rfc3339 iso8601

  #: (?untyped) -> String
  def jisx0301 n = 0
    n = self.class.send(:coerce_int, n) unless n.is_a?(Integer)
    date_part = super()
    if n > 0
      "#{date_part}#{strftime("T%T.%#{n}N%:z")}"
    else
      "#{date_part}#{strftime("T%T%:z")}"
    end
  end

  #: (?String) -> String
  def strftime fmt = "%FT%T%:z"
    super(fmt)
  end

  #: () -> DateTime
  def to_datetime
    self
  end

  #: () -> Time
  def to_time
    epoch = (@jd - 2440588) * SECONDS_IN_DAY + @df - @of
    Time.at(epoch, in: @of)
  end

  private

  #: () -> Integer
  def hour_val; hour; end
  #: () -> Integer
  def min_val; min; end
  #: () -> Integer
  def sec_val; sec; end
  #: () -> Numeric
  def sec_fraction_val; sec_fraction; end
end

class Time
  #: () -> Date
  def to_date
    days, = (to_i + utc_offset).divmod(Date::SECONDS_IN_DAY)
    Date.new!(2440588 + days, 0, Date::ITALY)
  end

  #: () -> DateTime
  def to_datetime
    of = utc_offset
    days, sec_of_day = (to_i + of).divmod(Date::SECONDS_IN_DAY)
    df = sec_of_day + Rational(nsec, 1_000_000_000)
    DateTime.new!(2440588 + days, df, Date::ITALY, of)
  end

  #: () -> Time
  def to_time
    self
  end
end
