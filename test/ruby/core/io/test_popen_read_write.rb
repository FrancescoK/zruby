require_relative "../../helper"

class TestIOPopenReadWrite < ZRuby::TestCase
  # The child exits without reading what was written to it. CRuby sees end of file.
  CHILD = "echo hi; sleep 0.2"

  def test_read_after_child_ignored_its_input
    IO.popen(CHILD, "r+") do |io|
      io.puts "unread input"
      io.close_write
      sleep 0.5
      assert_equal ["hi\n"], io.readlines
    end
  end

  def test_eof_and_readpartial_after_child_ignored_its_input
    IO.popen(CHILD, "r+") do |io|
      io.puts "unread input"
      sleep 0.5
      assert_equal "hi\n", io.readpartial(10)
      assert io.eof?
      assert_raise(EOFError) { io.readpartial(10) }
    end
  end
end
