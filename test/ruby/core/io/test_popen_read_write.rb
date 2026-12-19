require_relative "../../helper"

class TestIOPopenReadWrite < ZRuby::TestCase
  # The child waits for the first line, answers and exits, leaving the second line
  # unread. CRuby sees end of file after the answer.
  CHILD = "read -r line; echo hi"

  def test_read_after_child_left_input_unread
    IO.popen(CHILD, "r+") do |io|
      io.write "first\nunread\n"
      assert_equal ["hi\n"], io.readlines
    end
  end

  def test_eof_and_readpartial_after_child_left_input_unread
    IO.popen(CHILD, "r+") do |io|
      io.write "first\nunread\n"
      assert_equal "hi\n", io.readpartial(10)
      assert io.eof?
      assert_raise(EOFError) { io.readpartial(10) }
    end
  end
end
