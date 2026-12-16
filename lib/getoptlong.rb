# frozen_string_literal: true

# Adapted for ZRuby from the getoptlong gem (0.2.1).
#
# Copyright (C) 1998, 1999, 2000  Motoyuki Kasahara.
#
# You may redistribute and/or modify this library under the same license
# terms as Ruby.

class GetoptLong
  VERSION = "0.2.1"

  ORDERINGS = [REQUIRE_ORDER = 0, PERMUTE = 1, RETURN_IN_ORDER = 2]

  ARGUMENT_FLAGS = [NO_ARGUMENT = 0, REQUIRED_ARGUMENT = 1, OPTIONAL_ARGUMENT = 2]

  STATUS_YET, STATUS_STARTED, STATUS_TERMINATED = 0, 1, 2

  class Error < StandardError; end
  class AmbiguousOption < Error; end
  class NeedlessArgument < Error; end
  class MissingArgument < Error; end
  class InvalidOption < Error; end

  #: (*untyped) -> void
  def initialize *arguments
    @ordering = ENV.include?("POSIXLY_CORRECT") ? REQUIRE_ORDER : PERMUTE
    @canonical_names = {}
    @argument_flags = {}
    @quiet = false
    @status = STATUS_YET
    @error = nil
    @error_message = nil
    @rest_singles = ""
    @non_option_arguments = []

    set_options(*arguments) unless arguments.empty?
  end

  #: (untyped) -> untyped
  def ordering= ordering
    if @status != STATUS_YET
      set_error ArgumentError, "argument error"
      raise RuntimeError, "invoke ordering=, but option processing has already started"
    end

    unless ORDERINGS.include?(ordering)
      raise ArgumentError, "invalid ordering `#{ordering}'"
    end

    @ordering = if ordering == PERMUTE && ENV.include?("POSIXLY_CORRECT")
      REQUIRE_ORDER
    else
      ordering
    end
  end

  attr_reader :ordering

  #: (*untyped) -> self
  def set_options *arguments
    if @status != STATUS_YET
      raise RuntimeError, "invoke set_options, but option processing has already started"
    end

    @canonical_names.clear
    @argument_flags.clear

    arguments.each do |arg|
      unless arg.is_a?(Array)
        raise ArgumentError, "the option list contains non-Array argument"
      end

      argument_flag = nil
      arg.each do |i|
        if ARGUMENT_FLAGS.include?(i)
          raise ArgumentError, "too many argument-flags" unless argument_flag.nil?
          argument_flag = i
        end
      end

      raise ArgumentError, "no argument-flag" if argument_flag.nil?

      canonical_name = nil
      arg.each do |i|
        next if i == argument_flag
        begin
          if !i.is_a?(String) || !i.match?(/\A-([^-]|-.+)\z/)
            raise ArgumentError, "an invalid option `#{i}'"
          end
          if @canonical_names.include?(i)
            raise ArgumentError, "option redefined `#{i}'"
          end
        rescue
          @canonical_names.clear
          @argument_flags.clear
          raise
        end

        canonical_name = i if canonical_name.nil?
        @canonical_names[i] = canonical_name
        @argument_flags[i] = argument_flag
      end
      raise ArgumentError, "no option name" if canonical_name.nil?
    end
    self
  end

  attr_accessor :quiet
  alias_method :quiet?, :quiet

  #: () -> self?
  def terminate
    return nil if @status == STATUS_TERMINATED
    raise RuntimeError, "an error has occurred" unless @error.nil?

    @status = STATUS_TERMINATED
    ARGV[0, 0] = @non_option_arguments unless @non_option_arguments.empty?

    @canonical_names = nil
    @argument_flags = nil
    @rest_singles = nil
    @non_option_arguments = nil

    self
  end

  #: () -> untyped
  def terminated?
    @status == STATUS_TERMINATED
  end

  #: (untyped, untyped) -> bot
  def set_error type, message
    $stderr.print "#{$0}: #{message}\n" unless @quiet

    @error = type
    @error_message = message
    @canonical_names = nil
    @argument_flags = nil
    @rest_singles = nil
    @non_option_arguments = nil

    raise type, message
  end
  protected :set_error

  attr_reader :error
  alias_method :error?, :error

  attr_reader :error_message

  #: () -> Array[untyped]?
  def get
    option_name = nil
    option_argument = ""

    return nil unless @error.nil?
    case @status
    when STATUS_YET
      @status = STATUS_STARTED
    when STATUS_TERMINATED
      return nil
    end

    if !@rest_singles.empty?
      argument = "-" + @rest_singles
    elsif ARGV.empty?
      terminate
      return nil
    elsif @ordering == PERMUTE
      while !ARGV.empty? && !/\A-./.match?(ARGV[0])
        @non_option_arguments.push ARGV.shift
      end
      if ARGV.empty?
        terminate
        return nil
      end
      argument = ARGV.shift
    elsif @ordering == REQUIRE_ORDER
      unless /\A-./.match?(ARGV[0])
        terminate
        return nil
      end
      argument = ARGV.shift
    else
      argument = ARGV.shift
    end

    if @rest_singles.empty? && argument == "--"
      terminate
      return nil
    end

    if @rest_singles.empty? && argument =~ /\A(--[^=]+)/
      pattern = $1
      if @canonical_names.include?(pattern)
        option_name = pattern
      else
        matches = []
        @canonical_names.each_key do |key|
          if key.start_with?(pattern)
            option_name = key
            matches << key
          end
        end
        if matches.length >= 2
          set_error AmbiguousOption, "option `#{argument}' is ambiguous between #{matches.join(", ")}"
        elsif matches.empty?
          set_error InvalidOption, "unrecognized option `#{argument}'"
        end
      end

      case @argument_flags[option_name]
      when REQUIRED_ARGUMENT
        if argument =~ /=(.*)/m
          option_argument = $1
        elsif !ARGV.empty?
          option_argument = ARGV.shift
        else
          set_error MissingArgument, "option `#{argument}' requires an argument"
        end
      when OPTIONAL_ARGUMENT
        if argument =~ /=(.*)/m
          option_argument = $1
        elsif !ARGV.empty? && !/\A-./.match?(ARGV[0])
          option_argument = ARGV.shift
        end
      else
        if argument.include?("=")
          set_error NeedlessArgument, "option `#{option_name}' doesn't allow an argument"
        end
      end
    elsif argument =~ /\A(-(.))(.*)/m
      option_name = $1
      ch = $2
      @rest_singles = $3

      if @canonical_names.include?(option_name)
        case @argument_flags[option_name]
        when REQUIRED_ARGUMENT
          if !@rest_singles.empty?
            option_argument = @rest_singles
            @rest_singles = ""
          elsif !ARGV.empty?
            option_argument = ARGV.shift
          else
            set_error MissingArgument, "option requires an argument -- #{ch}"
          end
        when OPTIONAL_ARGUMENT
          if !@rest_singles.empty?
            option_argument = @rest_singles
            @rest_singles = ""
          elsif !ARGV.empty? && !/\A-./.match?(ARGV[0])
            option_argument = ARGV.shift
          end
        end
      else
        set_error InvalidOption, "invalid option -- #{ch}"
      end
    else
      return "", argument
    end

    [@canonical_names[option_name], option_argument]
  end
  alias_method :get_option, :get

  #: () ?{ (String, untyped) -> untyped } -> untyped
  def each
    loop do
      option_name, option_argument = get_option
      break if option_name.nil?
      yield option_name, option_argument
    end
  end
  alias_method :each_option, :each
end
