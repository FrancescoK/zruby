# frozen_string_literal: true

require_relative "../../helper"
require "date"

class TestDateTime < ZRuby::TestCase
  def test_constructors_negative_and_fractional_components
    # Negative h, min, s
    assert_equal "2020-01-01T14:00:00+00:00", DateTime.civil(2020, 1, 1, -10).iso8601
    assert_equal "2020-01-01T00:00:00+00:00", DateTime.civil(2020, 1, 1, -24).iso8601
    assert_equal "2020-01-01T00:50:00+00:00", DateTime.civil(2020, 1, 1, 0, -10).iso8601
    assert_equal "2020-01-01T00:00:00+00:00", DateTime.civil(2020, 1, 1, 0, -60).iso8601
    assert_equal "2020-01-01T00:00:50+00:00", DateTime.civil(2020, 1, 1, 0, 0, -10).iso8601
    assert_equal "2020-01-01T00:00:00+00:00", DateTime.civil(2020, 1, 1, 0, 0, -60).iso8601
    assert_equal "2020-01-01T14:00:00+00:00", DateTime.jd(2458850, -10).iso8601
    assert_equal "2020-01-01T14:00:00+00:00", DateTime.ordinal(2020, 1, -10).iso8601
    assert_equal "2019-12-30T14:00:00+00:00", DateTime.commercial(2020, 1, 1, -10).iso8601

    # Fractional values allowed on the finest supplied component
    assert_equal "2020-01-01T12:00:00+00:00", DateTime.civil(2020, 1, Rational(3, 2)).iso8601
    assert_equal "2020-01-30T12:00:00+00:00", DateTime.civil(2020, 1, -1.5).iso8601
    assert_equal "-4713-12-31T12:00:00+00:00", DateTime.jd(-0.5).iso8601
    assert_equal "2020-01-01T01:30:00+00:00", DateTime.civil(2020, 1, 1, 1.5).iso8601
    assert_equal "2020-01-01T22:30:00+00:00", DateTime.civil(2020, 1, 1, -1.5).iso8601
    assert_equal "2020-01-01T23:30:00+00:00", DateTime.civil(2020, 1, 1, -0.5).iso8601
    assert_equal "2020-01-02T00:30:00+00:00", DateTime.civil(2020, 1, 1, 24.5).iso8601
    assert_equal "2020-01-01T00:05:30+00:00", DateTime.civil(2020, 1, 1, 0, 5.5).iso8601
    assert_equal "2020-01-01T00:58:30+00:00", DateTime.civil(2020, 1, 1, 0, -1.5).iso8601
    assert_equal "2020-01-01T00:00:59.500+00:00", DateTime.civil(2020, 1, 1, 0, 0, -0.5).iso8601(3)
    assert_equal "2020-01-02T00:00:00.500+00:00", DateTime.civil(2020, 1, 1, 24, 0, 0.5).iso8601(3)

    # Zero-fractional Float/Rational allowed even with finer args
    assert_equal "2020-01-01T02:00:00+00:00", DateTime.civil(2020, 1, 1, 2.0, 0, 0).iso8601
    assert_equal "2020-01-01T02:00:00+00:00", DateTime.civil(2020, 1, 1, Rational(2, 1), 0, 0).iso8601

    # Non-zero fraction with finer args raises Date::Error
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1.5, 0 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 1.5, 0 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 0, 5.5, 0 }
    assert_raise(Date::Error) { DateTime.jd 2458850.5, 0 }
    assert_raise(Date::Error) { DateTime.ordinal 2020, 1.5, 0 }
    assert_raise(Date::Error) { DateTime.commercial 2020, 1, 1.5, 0 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 1e-12, 0 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1 + 1e-12, 0 }
    e = assert_raise(Date::Error) { DateTime.civil 2020, 1, 1 - 1e-12, 0 }
    assert_equal "invalid fraction", e.message
    e = assert_raise(Date::Error) { DateTime.civil 2020, 1, 0.5, 0 }
    assert_equal "invalid fraction", e.message
    e = assert_raise(Date::Error) { DateTime.civil 2020, 2, 30.5, 0 }
    assert_equal "invalid fraction", e.message
    e = assert_raise(Date::Error) { DateTime.civil 2020, 2, 30, 1.5, 0 }
    assert_equal "invalid fraction", e.message
    assert_equal "2020-01-02T00:00:30+00:00", DateTime.civil(2020, 1, 1, 24, 0.5).iso8601
    assert_equal "2020-01-02T00:00:00+00:00", DateTime.civil(2020, 1, 1, 24, -60).iso8601
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 24, 0, -0.5 }
    assert_equal "2020-01-01T00:00:00.000000000+00:00", DateTime.civil(2020, 1, 1, 0, 0, 1e-12).iso8601(9)
    assert_equal "2020-01-01T00:01:00.000000000+00:00", DateTime.civil(2020, 1, 1, 0, 0, -1e-12).iso8601(9)

    # Out-of-range h, min, s
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, -25 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, -24.5 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 25 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 24, 1 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 24, -1 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 0, -61 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 0, 60 }
    assert_raise(Date::Error) { DateTime.civil 2020, 1, 1, 0, 0, -60.5 }
    # Float nanosecond rounding & carry-over parity with CRuby
    assert_equal Rational(123456789, 1_000_000_000), DateTime.civil(2020, 1, 1, 0, 0, 0.123456789).sec_fraction
    assert_equal 123456789, DateTime.new(2020, 1, 1, 0, 0, 0.123456789, "+03:00").to_time.nsec
    assert_equal Rational(333333333, 1_000_000_000), DateTime.civil(2020, 1, 1, 0, 0, 1.0 / 3).sec_fraction
    assert_equal "2020-01-01T00:00:01.000000000+00:00", DateTime.civil(2020, 1, 1, 0, 0, 0.9999999999).iso8601(9)
    assert_equal "2020-01-02T00:00:00.000000000+00:00", DateTime.civil(2020, 1, 1, 23, 59, 59.9999999999).iso8601(9)
    assert_equal "2020-01-01T00:01:00.000000000+00:00", DateTime.civil(2020, 1, 1, 0, 0, -0.0000000001).iso8601(9)

    # Non-Integer y/m/w coercion, Complex rejection, and TypeError before invalid date/fraction
    assert_equal "2020-01-01T00:00:00+00:00", DateTime.civil(2020.0, 1.0, 1).iso8601
    assert_equal "2020-01-01T00:00:00+00:00", DateTime.civil(Rational(2020, 1), 1, 1).iso8601
    assert_equal "-0002-01-01T00:00:00+00:00", DateTime.civil(-1.5, 1, 1).iso8601
    assert_equal "-0001-01-01T00:00:00+00:00", DateTime.civil(-0.5, 1, 1).iso8601
    assert_equal "-0002-01-01T00:00:00+00:00", DateTime.civil(Rational(-3, 2), 1, 1).iso8601
    assert_equal "2020-12-01T00:00:00+00:00", DateTime.civil(2020, -1.5, 1).iso8601
    assert_equal "2020-01-01T00:00:00+00:00", DateTime.ordinal(2020.0, 1).iso8601
    assert_equal "-0002-01-01T00:00:00+00:00", DateTime.ordinal(-1.5, 1).iso8601
    assert_equal "2019-12-30T00:00:00+00:00", DateTime.commercial(2020.0, 1.0, 1).iso8601
    assert_equal "-0003-12-31T00:00:00+00:00", DateTime.commercial(-1.5, 1, 1).iso8601
    assert_equal "2020-12-28T00:00:00+00:00", DateTime.commercial(2020, -1.5, 1).iso8601
    assert_raise(NoMethodError) { DateTime.civil Complex(2020, 0), 1, 1 }
    assert_raise(NoMethodError) { DateTime.civil 2020, 1, 1, Complex(1, 0) }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1.5, nil }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 1.5, nil }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 1.5, nil }
    assert_raise(TypeError) { DateTime.civil 2020, 2, 30, nil }
    assert_raise(TypeError) { DateTime.civil 2020, 2, 30, 0, 0, 0, nil }
    assert_raise(TypeError) { DateTime.new.deconstruct_keys 1 }
    assert_raise(TypeError) { Date.new.deconstruct_keys 1 }
  end

  def test_sec_fraction_is_rational
    dt0 = DateTime.new(2020, 1, 1)
    assert_instance_of Rational, dt0.sec_fraction
    assert_equal Rational(0, 1), dt0.sec_fraction

    dt1 = DateTime.new(2020, 1, 1, 0, 0, 0.1)
    assert_instance_of Rational, dt1.sec_fraction
    assert_equal Rational(1, 10), dt1.sec_fraction

    dt3 = DateTime.new(2020, 1, 1, 0, 0, Rational(1, 3))
    assert_equal Rational(1, 3), dt3.sec_fraction
  end

  def test_offsets_and_new_offset
    assert_equal Rational(7, 10), DateTime.new(2020, 1, 1, 0, 0, 0, 0.7).offset
    assert_equal Rational(-7, 10), DateTime.new(2020, 1, 1, 0, 0, 0, -0.7).offset
    assert_equal Rational(12343, 86400), DateTime.new(2020, 1, 1, 0, 0, 0, Rational(1, 7)).offset
    assert_equal Rational(1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, 1).offset
    assert_equal Rational(-1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, -1).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, 1.1).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, -1.1).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, 1.000001).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, -1.000001).offset
    assert_equal Rational(1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, Rational(864001, 864000)).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, Rational(864006, 864000)).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, Float::INFINITY).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, Float::NAN).offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, Complex(0, 0)).offset
    assert_raise(RangeError) { DateTime.new 2020, 1, 1, 0, 0, 0, Complex(0, 1) }
    assert_raise(TypeError) { DateTime.new 2020, 1, 1, 0, 0, 0, nil }
    assert_equal Rational(86399, 86400), DateTime.new(2020, 1, 1, 0, 0, 0, "+23:59:59").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+24:00").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "bogus").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "JST").offset
    assert_equal Rational(1, 24), DateTime.new(2020, 1, 1, 0, 0, 0, "CET").offset
    assert_equal Rational(11, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "IST").offset
    assert_equal Rational(-5, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "NST").offset
    assert_equal Rational(-1, 16), DateTime.new(2020, 1, 1, 0, 0, 0, "NDT").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "+9").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "+9:00").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.5").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "+09,5").offset
    assert_equal Rational(73, 192), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.125").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.1234").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.001").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+23.999").offset
    assert_equal Rational(1801, 4800), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.005").offset
    assert_equal Rational(3601, 9600), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.0025").offset
    assert_equal Rational(4799, 4800), DateTime.new(2020, 1, 1, 0, 0, 0, "+23.995").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "+09.0000").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:0").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:00:0").offset
    assert_equal Rational(6541, 17280), DateTime.new(2020, 1, 1, 0, 0, 0, "+9:5:5").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "+930").offset
    assert_equal Rational(-19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "-930").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "+93000").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "GMT+930").offset
    assert_equal Rational(1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+24").offset
    assert_equal Rational(-1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "-24").offset
    assert_equal Rational(1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "GMT+24").offset
    assert_equal Rational(-1, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "UTC-24").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+2400").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+24.0").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:30.5").offset
    assert_equal Rational(19, 48), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:30,5").offset
    assert_equal Rational(1141, 2880), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:30:30.5").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:00 ").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, " +09:00").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "JST ").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, " JST").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "GMT+09:00").offset
    assert_equal Rational(3, 8), DateTime.new(2020, 1, 1, 0, 0, 0, "UTC+9").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+0930:00").offset
    assert_equal Rational(0, 1), DateTime.new(2020, 1, 1, 0, 0, 0, "+09:3000").offset
    refute Date.respond_to?(:zone_to_diff)

    dt = DateTime.new(2020, 1, 1, 12, 0, 0, "+03:00")
    assert_equal "2020-01-01T09:00:00+00:00", dt.new_offset.iso8601
    assert_equal "2020-01-01T04:00:00-05:00", dt.new_offset("-05:00").iso8601
    assert_equal "2020-01-01T09:00:00+00:00", dt.new_offset("bogus").iso8601
    assert_equal "2020-01-02T09:00:00+24:00", dt.new_offset(1).iso8601
  end

  def test_to_time_preserves_offset
    dt = DateTime.new(2012, 12, 24, 12, 23, 0, "+03:00")
    t = dt.to_time
    assert_instance_of Time, t
    assert_equal 10800, t.utc_offset
    assert_equal [2012, 12, 24, 12, 23, 0], [t.year, t.mon, t.day, t.hour, t.min, t.sec]
    refute_predicate DateTime.new(2020, 1, 1, 0, 0, 0, 0).to_time, :utc?

    assert_raise(ArgumentError) { DateTime.new(2020, 1, 1, 0, 0, 0, 1).to_time }
  end

  def test_rfc2822_httpdate_and_jisx0301
    # RFC 2822 / RFC 822
    assert_equal "2001-02-03T04:05:06+07:00", DateTime.rfc2822("Sat, 3 Feb 2001 04:05:06 +0700").iso8601
    assert_equal "2001-02-03T04:05:00+07:00", DateTime.rfc822("3 Feb 2001 04:05 +0700").iso8601
    assert_equal "2001-02-03T04:05:06+00:00", DateTime.rfc2822("Sat, 3 Feb 01 04:05:06 GMT").iso8601
    assert_equal "1999-02-03T04:05:06-05:00", DateTime.rfc2822("Sat, 3 Feb 99 04:05:06 EST").iso8601
    assert_equal 2000, Date._rfc2822("Sat, 3 Feb 100 04:05:06 +0000")[:year]
    assert_equal 2899, Date._rfc2822("Sat, 3 Feb 999 04:05:06 +0000")[:year]
    assert_equal 2000, Date._rfc2822("Sat, 3 Feb 000 04:05:06 +0000")[:year]
    assert_equal 1950, Date._rfc2822("Sat, 3 Feb -50 04:05:06 +0000")[:year]
    assert_equal 1901, Date._rfc2822("Sat, 3 Feb -99 04:05:06 +0000")[:year]
    assert_equal({}, Date._rfc2822("Sat, 3 Feb +2001 04:05:06 +0000"))
    assert_equal({}, Date._rfc2822("Sat,3 Feb 2001 04:05:06 +0700"))
    assert_equal({}, Date._rfc2822("Sat, 3 Feb 2001 04:05:06 UTC"))
    assert_equal({}, Date._rfc2822("Sat, 3 Feb 2001 04:05:06 J"))
    assert_equal({}, Date._rfc2822("Sat, 3 Feb 2001 04:05:06 FOO"))
    assert_equal({}, Date._rfc2822("Sat, 3 Feb 2001 04:05:06 +0700\0"))
    bad_off = Date._rfc2822("Sat, 3 Feb 2001 04:05:06 +2400")
    assert bad_off.key?(:offset)
    assert_nil bad_off[:offset]
    assert_raise(ArgumentError) { Date._rfc2822 "x" * 200 }
    assert_equal 2001, Date._rfc2822("Sat, 3 Feb 2001 04:05:06 +0700", limit: -1)[:year]
    assert_equal({}, Date._rfc2822("x" * 200, limit: -1))
    assert_equal 2001, Date._rfc2822("Sat, 3 Feb 2001 04:05:06 +0700", limit: 128.5)[:year]
    assert_raise(ArgumentError) { Date._rfc2822 "a", limit: 0 }
    assert_raise(TypeError) { Date._rfc2822 "Sat, 3 Feb 2001 04:05:06 +0700", limit: "bad" }
    assert_equal({}, Date._rfc2822(nil))
    assert_equal({}, Date._rfc2822("2001-02-03"))
    assert_raise(Date::Error) { DateTime.rfc2822 nil }
    assert_raise(Date::Error) { DateTime.rfc2822 "2001-02-03" }
    assert_raise(Date::Error) { Date.rfc2822 nil }

    # HTTP-date (IMF-fixdate, RFC 850, asctime)
    assert_equal "2001-02-03T04:05:06+00:00", DateTime.httpdate("Sat, 03 Feb 2001 04:05:06 GMT").iso8601
    assert_equal "2001-02-03T04:05:06+00:00", DateTime.httpdate("Saturday, 03-Feb-01 04:05:06 GMT").iso8601
    assert_equal "1969-02-03T04:05:06+00:00", DateTime.httpdate("Saturday, 03-Feb-69 04:05:06 GMT").iso8601
    assert_equal "2001-02-03T04:05:06+00:00", DateTime.httpdate("Sat Feb  3 04:05:06 2001").iso8601
    assert_equal({}, Date._httpdate("Sat, 03 Feb +2001 04:05:06 GMT"))
    assert_equal({}, Date._httpdate("Sat Feb  3 04:05:06 -4712"))
    assert_equal({}, Date._httpdate("Sat Feb  3 04:05:06 +2001"))
    assert_equal({}, Date._httpdate(nil))
    assert_equal({}, Date._httpdate("2001-02-03"))
    assert_raise(Date::Error) { DateTime.httpdate nil }
    assert_raise(Date::Error) { DateTime.httpdate "2001-02-03" }

    # JIS X 0301 parsing and formatting
    assert_equal "2001-02-03T04:05:06+09:00", DateTime.jisx0301("H13.02.03T04:05:06+09:00").iso8601
    assert_equal "2001-02-03T04:05:06.123+00:00", DateTime.jisx0301("h13.02.03T04:05:06.123Z").iso8601(3)
    assert_equal "2019-05-01T00:00:00+00:00", DateTime.jisx0301("R01.05.01").iso8601
    assert_equal "2001-02-03T04:05:06+09:00", DateTime.jisx0301("2001-02-03T04:05:06+09:00").iso8601
    assert_equal({}, Date._jisx0301(nil))
    assert_raise(Date::Error) { DateTime.jisx0301 nil }
    assert_raise(Date::Error) { DateTime.jisx0301 "not a date" }

    assert_equal "1872-12-31", Date.new(1872, 12, 31).jisx0301
    assert_equal "M06.01.01", Date.new(1873, 1, 1).jisx0301
    assert_equal "T01.07.30", Date.new(1912, 7, 30).jisx0301
    assert_equal "S01.12.25", Date.new(1926, 12, 25).jisx0301
    assert_equal "H01.01.08", Date.new(1989, 1, 8).jisx0301
    assert_equal "R01.05.01", Date.new(2019, 5, 1).jisx0301
    assert_equal "M06.01.01", Date.new(1873, 1, 1, Date::JULIAN).jisx0301
    assert_equal "R01.05.01", Date.new(2019, 5, 1, Date::JULIAN).jisx0301
    assert_equal "M05.12.20", Date.new(1872, 12, 20, Date::JULIAN).jisx0301

    dt = DateTime.new(2001, 2, 3, 4, 5, 6, "+09:00")
    assert_equal "H13.02.03T04:05:06+09:00", dt.jisx0301
    assert_equal "H13.02.03T04:05:06.000+09:00", dt.jisx0301(3)
    assert_equal "H13.02.03T04:05:06.000+09:00", dt.jisx0301(3.5)
    assert_equal "H13.02.03T04:05:06+09:00", dt.jisx0301(-1)
    assert_raise(TypeError) { dt.jisx0301 nil }
    assert_equal "2001-02-03T04:05:06.000+09:00", dt.iso8601(3.5)
    n_duck = Object.new
    def n_duck.to_int
      2
    end
    assert_equal "2001-02-03T04:05:06.00+09:00", dt.iso8601(n_duck)
    assert_raise(TypeError) { dt.iso8601 nil }
    assert_equal({year: 2020, mon: 1, mday: 1}, Date._iso8601(" \t2020-01-01\r\n "))
    assert_equal({}, Date._iso8601("2020-01-01\0"))
    assert_equal({}, Date._iso8601("2020-01-01\0 "))
    assert_equal "R01.05.01T04:05:06+09:00", DateTime.new(2019, 5, 1, 4, 5, 6, "+09:00", Date::JULIAN).jisx0301
    assert_equal "1872-12-31T04:05:06+09:00", DateTime.new(1872, 12, 31, 4, 5, 6, "+09:00").jisx0301
    assert_equal "Fri, 02 Feb 2001 19:05:06 GMT", dt.httpdate
    assert_equal "Sat, 3 Feb 2001 04:05:06 +0900", dt.rfc2822
  end

  def test_sg_coercion_and_strict_mode_errors
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, nil }
    assert_raise(TypeError) { DateTime.jd 2458850, 0, 0, 0, 0, nil }
    assert_raise(TypeError) { DateTime.ordinal 2020, 1, 0, 0, 0, 0, nil }
    assert_raise(TypeError) { DateTime.commercial 2020, 1, 1, 0, 0, 0, 0, nil }
    assert_raise(TypeError) { DateTime.iso8601 "2020-01-01T00:00:00+00:00", nil }
    assert_raise(TypeError) { DateTime.rfc3339 "2020-01-01T00:00:00+00:00", nil }
    assert_raise(TypeError) { DateTime.rfc2822 "Sat, 3 Feb 2001 04:05:06 +0700", nil }
    assert_raise(TypeError) { DateTime.httpdate "Sat, 03 Feb 2001 04:05:06 GMT", nil }
    assert_raise(TypeError) { DateTime.jisx0301 "H13.02.03T04:05:06+09:00", nil }
    assert_raise(TypeError) { Date.iso8601 "2020-01-01", nil }
    assert_raise(TypeError) { Date.rfc3339 "2020-01-01T00:00:00+00:00", nil }
    assert_raise(TypeError) { Date.rfc2822 "Sat, 3 Feb 2001 04:05:06 +0700", nil }
    assert_raise(TypeError) { Date.httpdate "Sat, 03 Feb 2001 04:05:06 GMT", nil }
    assert_raise(TypeError) { Date.jisx0301 "H13.02.03", nil }
    assert_raise(TypeError) { Date.valid_commercial? 2020, 1, 1, nil }
    assert_raise(TypeError) { Date.commercial 2020, 1, 1, nil }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, "2299161" }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, Object.new }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, true }
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, false }

    sg_england = Object.new
    def sg_england.to_f
      Date::ENGLAND.to_f
    end
    assert_equal Date::ENGLAND, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, sg_england).start
    assert_equal Date::ENGLAND, DateTime.iso8601("2020-01-01T00:00:00+00:00", sg_england).start
    assert_equal Date::ENGLAND, Date.iso8601("2020-01-01", sg_england).start

    sg_eq = Object.new
    def sg_eq.== _other
      true
    end

    def sg_eq.to_f
      Date::ENGLAND.to_f
    end
    assert_equal Date::ENGLAND, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, sg_eq).start

    sg_priv = Object.new
    sg_priv.singleton_class.class_eval do
      private

      def to_f
        Date::ENGLAND.to_f
      end
    end
    assert_equal Date::ENGLAND, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, sg_priv).start

    sg_julian = Object.new
    def sg_julian.to_f
      Float::INFINITY
    end
    assert_equal Date::JULIAN, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, sg_julian).start

    sg_nan = Object.new
    def sg_nan.to_f
      Float::NAN
    end
    assert_equal Date::ITALY, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, sg_nan).start

    sg_bad = Object.new
    def sg_bad.to_f
      "bad"
    end
    assert_raise(TypeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, sg_bad }
    assert_equal Date::ITALY, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, Float::NAN).start
    assert_equal Date::GREGORIAN, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, -Float::INFINITY).start
    assert_equal Date::ENGLAND, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, Rational(Date::ENGLAND, 1)).start
    assert_equal Date::ENGLAND, DateTime.civil(2020, 1, 1, 0, 0, 0, 0, Complex(Date::ENGLAND, 0)).start
    assert_raise(RangeError) { DateTime.civil 2020, 1, 1, 0, 0, 0, 0, Complex(Date::ENGLAND, 1) }
  end
end
