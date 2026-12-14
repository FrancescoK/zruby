require_relative "../../helper"

class TestMatchDataOffset < ZRuby::TestCase
  def test_offset_returns_character_offsets_for_ascii_and_multibyte
    m = /(.)(.)(\d+)(\d)/.match("THX1138.")
    assert_equal [1, 7], m.offset(0)
    assert_equal [1, 2], m.offset(1)
    assert_equal [2, 3], m.offset(2)
    assert_equal [3, 6], m.offset(3)
    assert_equal [6, 7], m.offset(4)

    mb = /\Aあ(.)(.)?(.)\z/.match("あいえ")
    assert_equal [0, 3], mb.offset(0)
    assert_equal [1, 2], mb.offset(1)
    assert_equal [nil, nil], mb.offset(2)
    assert_equal [2, 3], mb.offset(3)
  end

  def test_offset_accepts_named_captures_and_to_int
    m = /(?<f>foo)(?<b>bar)/.match("foobar")
    assert_equal [0, 3], m.offset("f")
    assert_equal [3, 6], m.offset(:b)
    assert_equal [0, 3], m.offset(1.9)

    obj = Object.new
    def obj.to_int
      2
    end
    assert_equal [3, 6], m.offset(obj)
  end

  def test_offset_raises_for_invalid_index_or_name
    m = /(?<f>foo)(?<b>bar)/.match("foobar")
    assert_raise(IndexError) { m.offset(-1) }
    assert_raise(IndexError) { m.offset(3) }
    assert_raise(IndexError) { m.offset("missing") }
    assert_raise(IndexError) { m.offset(:missing) }
    assert_raise(TypeError) { m.offset([]) }
  end
end
