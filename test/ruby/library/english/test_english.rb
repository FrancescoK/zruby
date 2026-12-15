# frozen_string_literal: true

require_relative "../../helper"
require "English"

class TestEnglishAndGlobalAlias < ZRuby::TestCase
  class CountingToStr
    attr_reader :calls

    def initialize(str)
      @str = str
      @calls = 0
    end

    def to_str
      @calls += 1
      @str
    end
  end

  def test_english_exception_aliases
    assert_nil $ERROR_INFO
    assert_nil $ERROR_POSITION
    assert_equal "global-variable", defined?($ERROR_INFO)
    assert_equal "global-variable", defined?($ERROR_POSITION)

    begin
      raise "boom"
    rescue
      assert_same $!, $ERROR_INFO
      assert_equal "boom", $ERROR_INFO.message
      assert_equal $@, $ERROR_POSITION
      assert_kind_of Array, $ERROR_POSITION

      $ERROR_POSITION = ["custom:1:in 'test'"]
      assert_equal ["custom:1:in 'test'"], $@
      assert_equal ["custom:1:in 'test'"], $ERROR_POSITION
    end

    assert_nil $ERROR_INFO
    assert_nil $ERROR_POSITION
    assert_raise(ArgumentError) { $ERROR_POSITION = ["no:1"] }
  end

  def test_english_error_position_custom_backtrace_side_effects
    # Regression test: reading an aliased global targeting $@ invokes Ruby
    # (`Exception#backtrace`), so MemorySSA must not forward ivars or captured
    # locals across a global read.
    @mutated = :before
    captured = :before
    mutator = -> { @mutated = :after; captured = :after }
    custom_err_class = Class.new(StandardError) do
      define_method(:backtrace) do
        mutator.call
        ["custom:1"]
      end
    end

    begin
      raise custom_err_class, "custom"
    rescue custom_err_class
      @mutated = :before
      captured = :before
      before_iv = @mutated
      before_loc = captured
      bt = $ERROR_POSITION
      assert_equal [:before, :before], [before_iv, before_loc]
      assert_equal ["custom:1"], bt
      assert_equal :after, @mutated
      assert_equal :after, captured
    end
  end

  def test_english_match_aliases
    assert_equal "global-variable", defined?($LAST_MATCH_INFO)
    assert_equal "global-variable", defined?($MATCH)
    assert_equal "global-variable", defined?($PREMATCH)
    assert_equal "global-variable", defined?($POSTMATCH)
    assert_equal "global-variable", defined?($LAST_PAREN_MATCH)

    "hello world" =~ /(l+)o (w)/
    assert_same $~, $LAST_MATCH_INFO
    assert_equal "llo w", $MATCH
    assert_equal "he", $PREMATCH
    assert_equal "orld", $POSTMATCH
    assert_equal "w", $LAST_PAREN_MATCH

    # Each read of $MATCH returns a fresh String (not CSE'd across reads)
    m1 = $MATCH
    m2 = $MATCH
    refute_same m1, m2

    # $LAST_MATCH_INFO is writable with MatchData or nil
    assert_raise(TypeError) { $LAST_MATCH_INFO = 123 }
    $LAST_MATCH_INFO = nil
    assert_nil $~
    assert_nil $LAST_MATCH_INFO
    assert_nil $MATCH
  end

  def test_english_predefined_globals
    assert_equal $$, $PID
    assert_equal $$, $PROCESS_ID
    assert_same ARGV, $ARGV
    assert_same $*, $ARGV
    assert_same ARGF, $DEFAULT_INPUT
    assert_same $<, $DEFAULT_INPUT
    assert_same $stdout, $DEFAULT_OUTPUT
    assert_same $>, $DEFAULT_OUTPUT
    assert_equal $/, $RS
    assert_equal $/, $INPUT_RECORD_SEPARATOR
    assert_equal $., $NR
    assert_equal $., $INPUT_LINE_NUMBER
    assert_kind_of Integer, $NR

    # $LAST_READ_LINE ($_)
    orig_last = $_
    begin
      $LAST_READ_LINE = "line"
      assert_equal "line", $_
      assert_equal "line", $LAST_READ_LINE
    ensure
      $_ = orig_last
    end

    # $CHILD_STATUS ($?)
    system("true")
    refute_nil $CHILD_STATUS
    assert_equal $?, $CHILD_STATUS
  end

  def test_global_alias_semantics
    $zruby_ga_a = 1
    ret = (alias $zruby_ga_b $zruby_ga_a)
    assert_nil ret
    assert_equal 1, $zruby_ga_b
    assert_equal "global-variable", defined?($zruby_ga_b)
    assert global_variables.include?(:$zruby_ga_b)

    $zruby_ga_b = 2
    assert_equal 2, $zruby_ga_a
    assert_equal 2, $zruby_ga_b

    # Compound, multi-assign, and rescue target writes through aliases
    $zruby_ga_b += 5
    assert_equal 7, $zruby_ga_a
    $zruby_ga_b &&= 11
    assert_equal 11, $zruby_ga_a
    $zruby_ga_b = nil
    $zruby_ga_b ||= 13
    assert_equal 13, $zruby_ga_a
    $zruby_ga_b, _other = 17, 19
    assert_equal 17, $zruby_ga_a

    begin
      raise "rescue_target"
    rescue => $zruby_ga_b
      assert_equal "rescue_target", $zruby_ga_a.message
    end

    # Aliasing twice and self-realias keep link to original target
    alias $zruby_ga_b $zruby_ga_a
    alias $zruby_ga_b $zruby_ga_b
    $zruby_ga_a = 3
    assert_equal 3, $zruby_ga_b

    # Transitive alias is snapshot at alias time, not chained
    alias $zruby_ga_c $zruby_ga_b
    $zruby_ga_d = 42
    alias $zruby_ga_b $zruby_ga_d
    assert_equal [3, 42, 3, 42], [$zruby_ga_a, $zruby_ga_b, $zruby_ga_c, $zruby_ga_d]

    # Re-aliasing the target itself leaves existing aliases pointing at the old slot
    $zruby_ga_x = 10
    alias $zruby_ga_y $zruby_ga_x
    $zruby_ga_z = 20
    alias $zruby_ga_x $zruby_ga_z
    assert_equal [20, 10, 20], [$zruby_ga_x, $zruby_ga_y, $zruby_ga_z]
    $zruby_ga_x = 30
    assert_equal [30, 10, 30], [$zruby_ga_x, $zruby_ga_y, $zruby_ga_z]
    $zruby_ga_y = 40
    assert_equal [30, 40, 30], [$zruby_ga_x, $zruby_ga_y, $zruby_ga_z]
  end

  def test_global_alias_to_undefined_variable
    alias $zruby_ga_undef_alias $zruby_ga_undef_orig
    assert_nil defined?($zruby_ga_undef_orig)
    assert_nil defined?($zruby_ga_undef_alias)
    assert global_variables.include?(:$zruby_ga_undef_orig)
    assert global_variables.include?(:$zruby_ga_undef_alias)

    $zruby_ga_undef_alias = 77
    assert_equal 77, $zruby_ga_undef_orig
    assert_equal "global-variable", defined?($zruby_ga_undef_orig)
    assert_equal "global-variable", defined?($zruby_ga_undef_alias)
  end

  def test_global_alias_read_only_and_setters
    err = assert_raise(NameError) { $PID = 1 }
    assert_equal "$PID is a read-only variable", err.message

    err = assert_raise(NameError) { $ERROR_INFO = 1 }
    assert_equal "$ERROR_INFO is a read-only variable", err.message

    err = assert_raise(NameError) { $MATCH = "x" }
    assert_equal "$MATCH is a read-only variable", err.message

    err = assert_raise(NameError) { $PREMATCH = "x" }
    assert_equal "$PREMATCH is a read-only variable", err.message

    err = assert_raise(NameError) { $POSTMATCH = "x" }
    assert_equal "$POSTMATCH is a read-only variable", err.message

    err = assert_raise(NameError) { $LAST_PAREN_MATCH = "x" }
    assert_equal "$LAST_PAREN_MATCH is a read-only variable", err.message

    err = assert_raise(NameError) { $DEFAULT_INPUT = 1 }
    assert_equal "$DEFAULT_INPUT is a read-only variable", err.message

    err = assert_raise(NameError) { $ARGV = [] }
    assert_equal "$ARGV is a read-only variable", err.message

    err = assert_raise(TypeError) { $FS = 123 }
    assert_equal "value of $FS must be String or Regexp", err.message

    err = assert_raise(TypeError) { $DEFAULT_OUTPUT = 123 }
    assert_equal "$DEFAULT_OUTPUT must have write method, Integer given", err.message

    # Setter value transformation (not falsely store-forwarded as raw RHS)
    orig_v = $VERBOSE
    begin
      alias $zruby_ga_verbose $VERBOSE
      $zruby_ga_verbose = 1
      assert_equal true, $zruby_ga_verbose
      assert_equal true, $VERBOSE
    ensure
      $VERBOSE = orig_v
    end

    # Aliasing one setter global to another must invoke the setter only once
    orig_prog = $0
    orig_inplace = $-i
    alias $zruby_saved_inplace $-i
    begin
      alias $-i $0
      coercible = CountingToStr.new(orig_prog)
      $-i = coercible
      assert_equal 1, coercible.calls
    ensure
      alias $-i $zruby_saved_inplace
      $-i = orig_inplace
      $0 = orig_prog
    end

    # Re-aliasing a built-in alias ($>) must not overwrite its twin ($stdout)
    orig_out = $stdout
    $zruby_ga_alt_out = :alt
    begin
      alias $> $zruby_ga_alt_out
      assert_equal :alt, $>
      assert_same orig_out, $stdout
    ensure
      alias $> $stdout
    end
  end

  def test_global_alias_ractor_isolation
    r = Ractor.new do
      begin
        alias $zruby_ractor_a $zruby_ractor_b
        :ok
      rescue Ractor::IsolationError => e
        e.class.name
      end
    end
    assert_equal "Ractor::IsolationError", r.value

    # Reading or checking `defined?` on an English alias from a non-main Ractor raises
    r2 = Ractor.new do
      [
        (begin; $PID; rescue Ractor::IsolationError; :isolated; end),
        (begin; defined?($PID); rescue Ractor::IsolationError; :isolated; end),
      ]
    end
    assert_equal [:isolated, :isolated], r2.value

    # A Ractor-local global aliased to a non-local global must still enforce Ractor isolation on `defined?`
    if RUBY_ENGINE == "zruby"
      $zruby_ractor_nonlocal = 1
      orig_d = $DEBUG
      alias $zruby_saved_debug $DEBUG
      begin
        alias $DEBUG $zruby_ractor_nonlocal
        r3 = Ractor.new do
          [
            (begin; $DEBUG; rescue Ractor::IsolationError; :isolated; end),
            (begin; defined?($DEBUG); rescue Ractor::IsolationError; :isolated; end),
          ]
        end
        assert_equal [:isolated, :isolated], r3.value
      ensure
        alias $DEBUG $zruby_saved_debug
        $DEBUG = orig_d
      end

      # A non-local setter global aliased to a Ractor-local global must raise IsolationError before running the setter
      alias $zruby_saved_prog $0
      begin
        alias $0 $stdout
        r4 = Ractor.new do
          begin
            $0 = 123
            :ok
          rescue Ractor::IsolationError
            :isolated
          end
        end
        assert_equal :isolated, r4.value
      ensure
        alias $0 $zruby_saved_prog
      end
    end
  end
end
