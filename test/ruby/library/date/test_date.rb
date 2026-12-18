# frozen_string_literal: true

require_relative "../../helper"
require "date"

class TestDate < ZRuby::TestCase
  def test_calendar_reform_negative_days_and_ordinals
    # October 1582 in Italy has 21 days: 1..4, 15..31.
    refute Date.valid_date?(1582, 10, -22)
    assert Date.valid_date?(1582, 10, -21)
    assert Date.valid_date?(1582, 10, -18)
    assert_equal Date.civil(1582, 10, 4), Date.civil(1582, 10, -18)
    assert_equal Date.civil(1582, 10, 15), Date.civil(1582, 10, -17)
    assert_equal Date.civil(1582, 10, 1), Date.civil(1582, 10, -21)
    assert_raise(Date::Error) { Date.civil(1582, 10, -22) }

    # 1582 in Italy has 355 days.
    assert Date.valid_ordinal?(1582, 277)
    assert Date.valid_ordinal?(1582, 278)
    assert Date.valid_ordinal?(1582, 355)
    refute Date.valid_ordinal?(1582, 356)
    assert_equal Date.civil(1582, 10, 4), Date.ordinal(1582, 277)
    assert_equal Date.civil(1582, 10, 15), Date.ordinal(1582, 278)
    assert_equal Date.civil(1582, 10, 4), Date.ordinal(1582, -79)
    assert_equal Date.civil(1582, 10, 15), Date.ordinal(1582, -78)
  end

  def test_month_and_year_shifts_across_calendar_reform
    assert_equal Date.civil(1582, 10, 4), Date.civil(1582, 9, 9) >> 1
    assert_equal Date.civil(1582, 10, 4), Date.civil(1582, 9, 10) >> 1
    assert_equal Date.civil(1582, 10, 4), Date.civil(1581, 10, 10).next_year
    assert_equal Date.civil(1582, 10, 4), Date.civil(1583, 10, 10).prev_year
    assert_equal DateTime.civil(1582, 10, 4, 12, 30, 0), DateTime.civil(1582, 9, 9, 12, 30, 0) >> 1

    # England calendar reform (1752-09-03..13 skipped)
    assert_equal Date.civil(1752, 9, 2, Date::ENGLAND), Date.civil(1752, 8, 10, Date::ENGLAND) >> 1

    # Reform skipping the start of a month (Russia: 1918-02-01..13 skipped, sg = 2421639)
    russia_sg = 2421639
    assert Date.valid_civil?(1918, 2, 14, russia_sg)
    refute Date.valid_civil?(1918, 2, 1, russia_sg)
    assert_equal Date.civil(1918, 2, 14, russia_sg), Date.civil(1918, 2, -15, russia_sg)
    assert_raise(Date::Error) { Date.civil(1918, 1, 10, russia_sg) >> 1 }

    # Reform skipping Jan 1..4 of a year (1917-12-22 Julian -> 1918-01-05 Gregorian, sg = 2421599)
    jan_skip_sg = 2421599
    assert Date.valid_ordinal?(1918, 1, jan_skip_sg)
    assert_equal 1, Date.civil(1918, 1, 5, jan_skip_sg).yday
    assert_equal Date.civil(1918, 1, 5, jan_skip_sg), Date.ordinal(1918, 1, jan_skip_sg)
    assert_equal Date.civil(1918, 12, 31, jan_skip_sg), Date.ordinal(1918, 361, jan_skip_sg)
    refute Date.valid_ordinal?(1918, 362, jan_skip_sg)

    # Fractional/negative month shifts floor like CRuby
    assert_equal Date.civil(1999, 12, 31), Date.civil(2000, 1, 31) >> Rational(-1, 2)
    assert_equal Date.civil(1999, 11, 30), Date.civil(2000, 1, 31) << 1.5
    assert_equal Date.civil(1999, 12, 31), Date.civil(2000, 1, 31).next_month(Rational(-1, 2))
    assert_equal Date.civil(1999, 11, 30), Date.civil(2000, 1, 31).prev_month(1.5)
  end

  def test_spaceship_and_case_equality_with_numeric
    d = Date.civil(2000, 4, 6)
    assert_equal(-1, d <=> d.jd)
    assert_equal(-1, d <=> (d.jd + 1))
    assert_equal 1, d <=> (d.jd - 1)
    assert_nil(d <=> "not a date")

    assert d === d.jd
    refute d === (d.jd + 1)
    assert d === Date.civil(2000, 4, 6)
    assert_nil(d === "not a date")
  end

  def test_deconstruct_keys
    d = Date.civil(2022, 10, 5)
    assert_equal({ year: 2022, month: 10, day: 5, yday: 278, wday: 3 }, d.deconstruct_keys(nil))
    assert_equal({ year: 2022, day: 5 }, d.deconstruct_keys([:year, :day, :nope, "month"]))
    assert_equal({}, d.deconstruct_keys([]))

    dt = DateTime.civil(2022, 10, 5, 1, 2, 3)
    assert_equal(
      { year: 2022, month: 10, day: 5, yday: 278, wday: 3, hour: 1, min: 2, sec: 3, sec_fraction: Rational(0, 1), zone: "+00:00" },
      dt.deconstruct_keys(nil)
    )
    assert_equal({ hour: 1, zone: "+00:00" }, dt.deconstruct_keys([:hour, :zone]))
  end

  def test_iso8601_and_rfc3339
    assert_equal Date.civil(2018, 1, 1), Date.iso8601("2018-01-01")
    assert_equal Date.civil(2018, 7, 15), Date.iso8601("20180715")
    assert_equal Date.civil(2018, 1, 1), Date.iso8601("2018-01-01T12:34:56z")
    assert_equal Date.civil(2018, 1, 1), Date.iso8601("20180101T123456z")
    assert_equal Date.civil(-4712, 1, 1), Date.iso8601("-4712-01-01")
    assert_equal Date.civil(-4712, 1, 1), Date.rfc3339
    assert_equal Date.civil(2018, 1, 1), Date.rfc3339("2018-01-01T12:34:56Z")
    assert_raise(Date::Error) { Date.iso8601(nil) }
    assert_raise(Date::Error) { Date.iso8601("invalid") }
    assert_equal({}, Date._iso8601(nil))
    assert_equal({}, Date._iso8601("invalid"))
    assert_equal({}, Date._iso8601("2018-01-01 12:34:56"))
    assert_equal({ year: 2018, mon: 1 }, Date._iso8601("2018-01"))
    assert_equal({ mon: 1, mday: 15 }, Date._iso8601("--01-15"))
    assert_equal({ year: 2018, mon: 1, mday: 1, hour: 12, min: 34 }, Date._iso8601("2018-01-01T12:34"))
    assert_equal(
      { year: 2018, mon: 1, mday: 1, hour: 12, min: 34, sec: 56, zone: "+09", offset: 32400 },
      Date._iso8601("2018-01-01T12:34:56+09")
    )
    assert_equal(
      { cwyear: 2018, cweek: 1, cwday: 1, hour: 12, min: 34, sec: 56, zone: "Z", offset: 0 },
      Date._iso8601("2018-W01-1T12:34:56Z")
    )
    assert_equal(
      { year: 2018, yday: 1, hour: 12, min: 34, sec: 56, zone: "Z", offset: 0 },
      Date._iso8601("2018-001T12:34:56Z")
    )
    assert_equal({}, Date._rfc3339(nil))
    assert_equal({}, Date._rfc3339("invalid"))
    assert_equal({ year: 2018, mon: 1, mday: 1, hour: 12, min: 34, sec: 56, zone: "Z", offset: 0 }, Date._rfc3339("2018-01-01T12:34:56Z"))

    # DateTime.iso8601 / rfc3339 / parse / strptime
    assert_equal DateTime.civil(2018, 1, 1, 12, 34, 56, "+09:00"), DateTime.iso8601("2018-01-01T12:34:56+09:00")
    assert_equal DateTime.civil(2018, 1, 1, 12, 34, 56, "+00:00"), DateTime.rfc3339("2018-01-01T12:34:56Z")
    assert_equal DateTime.civil(-4712, 1, 1, 0, 0, 0), DateTime.rfc3339
    assert_raise(Date::Error) { DateTime.iso8601("invalid") }
    assert_raise(Date::Error) { DateTime.rfc3339("invalid") }
    assert_equal DateTime.civil(2018, 1, 1, 12, 34, 56), DateTime.strptime("2018-01-01 12:34:56", "%Y-%m-%d %H:%M:%S")
    assert_raise(Date::Error) { DateTime.strptime("invalid", "%Y-%m-%d") }
    today = Date.today
    assert_equal DateTime.civil(today.year, today.mon, today.mday, 12, 34, 56), DateTime.parse("12:34:56")
  end

  def test_strftime_weeks_millis_full_and_gnu_modifiers
    d = Date.civil(2000, 4, 9)
    assert_equal "15", d.strftime("%U")
    assert_equal "14", d.strftime("%W")
    assert_equal "955238400000", d.strftime("%Q")
    assert_equal "Sun Apr  9 00:00:00 +00:00 2000", d.strftime("%+")
    assert_equal "SUN APR  9 00:00:00 +00:00 2000", d.strftime("%^+")
    assert_equal "0000%", d.strftime("%05%")
    assert_equal "%", d.strftime("%")

    d2 = Date.civil(2001, 2, 3)
    assert_equal "0000000Feb", d2.strftime("%_010h")
    assert_equal "       Feb", d2.strftime("%0_10h")
    assert_equal "Feb", d2.strftime("%0_-10h")
    assert_equal "  FEB", d2.strftime("%^_5h")
    assert_equal "00FEB", d2.strftime("%0^5h")
    assert_equal "FEB", d2.strftime("%#h")
    assert_equal "SATURDAY", d2.strftime("%#A")
    assert_equal "FEBRUARY", d2.strftime("%#B")
    assert_equal "am", d2.strftime("%#p")
    assert_equal "AM", d2.strftime("%#P")
    assert_equal "   AM", d2.strftime("%5p")
    assert_equal "   am", d2.strftime("%5P")
    assert_equal "Sat Feb  3 00:00:00 2001", d2.strftime("%#c")
    assert_equal "Sat Feb  3 00:00:00 +00:00 2001", d2.strftime("%#+")

    # Negative years keep sign outside width padding
    neg = Date.civil(-1, 1, 1)
    assert_equal "-0001", neg.strftime("%Y")
    assert_equal "-00001", neg.strftime("%06Y")
    assert_equal "-0001", neg.strftime("%G")
    assert_equal "   -1", neg.strftime("%_G")

    # Pre-1970 sub-second DateTime floors %s / %Q toward -Infinity
    pre_epoch = DateTime.civil(1969, 12, 31, 23, 59, 59 + Rational(1, 2))
    assert_equal "-1", pre_epoch.strftime("%s")
    assert_equal "-500", pre_epoch.strftime("%Q")
  end

  def test_strptime_specifiers_and_completion
    assert_equal Date.civil(2006, 1, 1), Date.strptime("06 20", "%y %C")
    assert_equal Date.civil(4006, 1, 1), Date.strptime("20 2006", "%C %Y")
    assert_equal Date.civil(1968, 1, 1), Date.strptime("19 68", "%C %g")
    assert_equal Date.commercial(3900, 1, 1), Date.strptime("19 2000", "%C %G")
    assert_nil Date._strptime("-1 06", "%C %y")
    assert_nil Date._strptime("20", "%C")[:year]
    assert_raise(Date::Error) { Date.strptime("20", "%C") }
    assert_equal Date.civil(2000, 1, 3), Date.strptime("2000", "%G")
    assert_equal Date.civil(2068, 1, 2), Date.strptime("68", "%g")
    assert_equal Date.civil(1968, 12, 30), Date.strptime("69", "%g")
    assert_equal Date.civil(2010, 1, 3), Date.strptime("2010/1", "%Y/%U")
    assert_equal Date.civil(2010, 1, 4), Date.strptime("2010/1", "%Y/%W")
    assert_equal Date.civil(2010, 1, 4), Date.strptime("2010/1/1", "%Y/%U/%u")
    assert_raise(Date::Error) { Date.strptime("2010/0", "%Y/%U") }
    assert_equal Date.civil(2007, 12, 31), Date.strptime("2008 1", "%G %u")
    assert_equal Date.civil(2007, 1, 1), Date.strptime("2007 1", "%Y %w")
    assert_equal Date.civil(2007, 1, 4), Date.strptime("2007 4", "%Y %w")
    assert_raise(Date::Error) { Date.strptime("2007 0", "%Y %w") }
    assert_equal Date.civil(2000, 4, 6), Date.strptime("Thu Apr  6 00:00:00 2000", "%c")
    assert_equal Date.civil(2000, 4, 6), Date.strptime("04/06/00", "%D")
    assert_equal Date.civil(2000, 4, 9), Date.strptime(" 9-Apr-2000", "%v")
    assert_equal Date.civil(2000, 4, 9), Date.strptime("Sun Apr  9 00:00:00 +00:00 2000", "%+")

    # 12-hour clock and epoch specifiers
    assert_equal({ hour: 13, min: 30, sec: 0 }, Date._strptime("01:30:00 PM", "%r"))
    assert_equal({ hour: 0, min: 0, sec: 0 }, Date._strptime("12:00:00 AM", "%r"))
    assert_equal({ hour: 12, min: 0, sec: 0 }, Date._strptime("12:00:00 PM", "%r"))
    assert_equal Date.civil(1970, 1, 1), Date.strptime("0", "%s")
    assert_equal Date.civil(1970, 1, 1), Date.strptime("0", "%Q")
    assert_equal Date.civil(1970, 1, 2), Date.strptime("86399 +0900", "%s %z")
    assert_equal Date.civil(2000, 1, 2), Date.strptime("20000102", "%Y%m%d")
    assert_equal Date.commercial(2000, 1, 1), Date.strptime("2000011", "%G%V%u")
    assert_equal Date.civil(10000, 1, 1), Date.strptime("10000-01-01", "%Y-%m-%d")
    assert_equal({ year: 2000 }, Date._strptime("2000%", "%Y%"))
    assert_nil Date._strptime("2000", "%Y%")
    assert_equal({ zone: "+09", offset: 32400 }, Date._strptime("+09", "%z"))
    assert_nil Date._strptime("13", "%m")
    assert_nil Date._strptime(" 5", "%m")
    assert_nil Date._strptime("00", "%d")
  end

  def test_parse_formats_and_to_str
    assert_equal Date.civil(2010, 4, 10), Date.parse("10100")
    assert_equal Date.civil(2020, 10, 23), Date.parse("201023")
    assert_equal Date.civil(1910, 4, 10), Date.parse("1910100")
    assert_equal Date.civil(1910, 11, 1), Date.parse("19101101")
    assert_equal Date.civil(2007, 1, 10), Date.parse("10-01-2007")
    assert_equal Date.civil(2007, 1, 10), Date.parse("10.01.2007")
    assert_equal Date.civil(2007, 1, 10), Date.parse("10/01/2007")
    assert_equal Date.civil(2010, 1, 7), Date.parse("10.01.07", true)
    assert_equal Date.civil(10, 1, 7), Date.parse("10-01-07", false)
    assert_equal Date.civil(-2005, 11, 5), Date.parse("5th.november.-2005")
    assert_equal Date.civil(-2005, 11, 5), Date.parse("5th/november/-2005")
    assert_equal Date.civil(-2005, 11, 5), Date.parse("5th november -2005")
    assert_equal Date.civil(-2005, 11, 5), Date.parse("november 5th, -2005")
    assert_equal Date.civil(-2005, 11, 5), Date.parse("november.5th.-2005")
    assert_equal Date.civil(2008, 2, 1), Date.parse("feb.2008")
    assert_equal Date.civil(Date.today.year, 11, 5), Date.parse("november.5th")
    assert_equal Date.civil(2018, 1, 1), Date.parse("2018-01-01T12:34:56.123Z")
    assert_equal Date.civil(2018, 1, 1), Date.parse("2018-01-01T12:34:56.123456+09:00")
    assert_equal Date.civil(2018, 1, 1), Date.parse("2018-01-01t12:34:56z")
    assert_raise(Date::Error) { Date.parse("12:34:56") }

    wrapper = Object.new
    def wrapper.to_str = "2024-03-15"
    assert_equal Date.civil(2024, 3, 15), Date.parse(wrapper)
  end

  def test_inspect
    assert_equal "#<Date: 2024-02-29 ((2460370j,0s,0n),+0s,2299161j)>", Date.new(2024, 2, 29).inspect
    assert_equal "#<Date: 2024-02-29 ((2460370j,0s,0n),+0s,-Infj)>", Date.new(2024, 2, 29, Date::GREGORIAN).inspect
    assert_equal "#<DateTime: 2017-01-15T23:00:01-03:30 ((2457770j,9001s,500000000n),-12600s,2299161j)>",
      DateTime.new(2017, 1, 15, 23, 0, Rational(3, 2), "-03:30").inspect
  end

  def test_to_time_returns_local_midnight
    assert_equal Time.local(2026, 12, 17), Date.new(2026, 12, 17).to_time
    assert_equal Time.local(1582, 10, 15), Date.new(1582, 10, 15).to_time
  end

  def test_to_time_converts_julian_dates_to_gregorian
    assert_equal Time.local(1000, 1, 6), Date.new(1000, 1, 1).to_time
    assert_equal Time.local(2026, 12, 30), Date.new(2026, 12, 17, Date::JULIAN).to_time
  end
end
