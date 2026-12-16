# frozen_string_literal: true

require "stringio"
require_relative "csv/version"
require_relative "csv/row"
require_relative "csv/table"

class CSV
  class MalformedCSVError < RuntimeError
    attr_reader :line_number
    alias lineno line_number

    #: (untyped, untyped) -> void
    def initialize message, line_number
      @line_number = line_number
      super "#{message} in line #{line_number}."
    end
  end

  class InvalidEncodingError < MalformedCSVError
  end

  FieldInfo = Struct.new(:index, :line, :header, :quoted?)

  DateMatcher = /\A(?:(\w+,?\s+)?\w+\s+\d{1,2},?\s+\d{2,4}|\d{4}-\d{2}-\d{2})\z/
  DateTimeMatcher = /\A(?:\w+,?\s+)?\w+\s+\d{1,2}\s+\d{1,2}:\d{1,2}(?::\d{1,2})?(?:\.\d+)?\s+\w+\s+\d{2,4}\z|\A\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?\z/

  Converters = {
    integer: ->(f) {
      begin
        Integer(f)
      rescue ArgumentError, TypeError
        f
      end
    },
    float: ->(f) {
      begin
        Float(f)
      rescue ArgumentError, TypeError
        f
      end
    },
    numeric: %i[integer float],
    date: ->(f) {
      begin
        if f.is_a?(String) && DateMatcher.match?(f)
          require "date"
          Date.parse f
        else
          f
        end
      rescue ArgumentError
        f
      end
    },
    date_time: ->(f) {
      begin
        if f.is_a?(String) && DateTimeMatcher.match?(f)
          require "date"
          defined?(DateTime) ? DateTime.parse(f) : Date.parse(f)
        else
          f
        end
      rescue ArgumentError
        f
      end
    },
    time: ->(f) {
      begin
        if f.is_a?(String) && DateTimeMatcher.match?(f)
          require "time"
          Time.parse f
        else
          f
        end
      rescue ArgumentError
        f
      end
    },
    all: %i[date_time numeric]
  }

  HeaderConverters = {
    downcase: ->(h) { h.downcase },
    symbol: ->(h) { h.encode(Encoding::UTF_8).downcase.strip.gsub(/\s+/, "_").gsub(/\W+/, "").to_sym },
    symbol_raw: ->(h) { h.to_sym }
  }

  DEFAULT_OPTIONS = {
    col_sep: ",",
    row_sep: :auto,
    quote_char: '"',
    field_size_limit: nil,
    max_field_size: nil,
    converters: nil,
    unconverted_fields: nil,
    headers: false,
    return_headers: false,
    header_converters: nil,
    skip_blanks: false,
    skip_lines: nil,
    liberal_parsing: false,
    nil_value: nil,
    empty_value: "",
    strip: false,
    write_headers: nil,
    quote_empty: true,
    force_quotes: false,
    write_converters: nil,
    write_nil_value: nil,
    write_empty_value: ""
  }.freeze

  FILE_OPEN_OPTIONS = %i[
    encoding external_encoding internal_encoding binmode textmode flags perm
    autoclose universal_newline cr_newline crlf_newline newline invalid undef
    replace fallback xml
  ].freeze
  private_constant :FILE_OPEN_OPTIONS

  include Enumerable

  class << self
    #: (?untyped, **untyped) ?{ (CSV) -> untyped } -> untyped
    def instance data = $stdout, **options
      sig = [data.object_id, options.hash]
      instances = (Thread.current[:__csv_instances__] ||= {})
      inst = (instances[sig] ||= new(data, **options))
      if block_given?
        yield inst
      else
        inst
      end
    end

    #: (?untyped, ?untyped, **untyped) ?{ (untyped) -> untyped } -> untyped
    def filter input = nil, output = nil, **options
      in_options = {}
      out_options = {}
      options.each do |key, value|
        case key.to_s
        when /\Ain(?:put)?_(.+)\z/
          in_options[$1.to_sym] = value
        when /\Aout(?:put)?_(.+)\z/
          out_options[$1.to_sym] = value
        else
          in_options[key] = value
          out_options[key] = value
        end
      end

      input ||= ARGF
      output ||= $stdout

      reader = new(input, **in_options)
      writer = new(output, **out_options)
      wrote_auto_headers = false
      reader.each do |row|
        yield row
        if out_options[:write_headers] && !wrote_auto_headers && writer.headers == true && row.is_a?(Row)
          wrote_auto_headers = true
          writer << row.headers
        end
        writer << row
      end
    end

    #: (untyped, ?untyped, **untyped) ?{ (untyped) -> untyped } -> untyped
    def foreach path, mode = "r", **options, &block
      return to_enum(__method__, path, mode, **options) unless block_given?
      open path, mode, **options do |csv|
        csv.each(&block)
      end
    end

    #: (?untyped, **untyped) { (CSV) -> untyped } -> untyped
    def generate str = nil, **options
      if str.nil?
        str = +""
      else
        coerced = String.try_convert(str)
        raise TypeError, "no implicit conversion of #{str.class} into String" if coerced.nil?
        str = coerced
        raise IOError, "not opened for writing" if str.frozen?
      end
      io = StringIO.new(str)
      io.seek 0, IO::SEEK_END
      csv = new(io, **options)
      yield csv
      str
    end

    #: (untyped, **untyped) -> String
    def generate_line row, **options
      str = +""
      csv = new(str, **options)
      csv << row
      str
    end

    #: (untyped, **untyped) -> String
    def generate_lines rows, **options
      generate(**options) do |csv|
        rows.each { |row| csv << row }
      end
    end

    #: (untyped, ?untyped, **untyped) ?{ (CSV) -> untyped } -> untyped
    def open filename, mode = "r", **options
      opened_here = false
      if filename.respond_to?(:read) || filename.respond_to?(:write)
        io = filename
        csv_opts = options
      else
        file_opts = {}
        csv_opts = {}
        options.each do |k, v|
          if FILE_OPEN_OPTIONS.include?(k)
            file_opts[k] = v
          else
            csv_opts[k] = v
          end
        end
        opened_here = true
        io = File.open(filename, mode, **file_opts)
      end

      begin
        csv = new(io, **csv_opts)
      rescue Exception
        io.close if opened_here
        raise
      end
      if block_given?
        begin
          yield csv
        ensure
          csv.close if opened_here
        end
      else
        csv
      end
    end

    #: (untyped, **untyped) ?{ (untyped) -> untyped } -> untyped
    def parse str, **options, &block
      csv = new(str, **options)
      if block_given?
        csv.each(&block)
      else
        csv.read
      end
    end

    #: (untyped, **untyped) -> untyped
    def parse_line line, **options
      new(line, **options).shift
    end

    #: (untyped, **untyped) -> untyped
    def read path, **options
      open(path, "r", **options) { |csv| csv.read }
    end

    alias readlines read

    #: (untyped, **untyped) -> untyped
    def table path, **options
      read(
        path,
        headers: true,
        converters: :numeric,
        header_converters: :symbol,
        **options
      )
    end
  end

  #: (untyped, **untyped) -> void
  def initialize data, **options
    raise ArgumentError, "Cannot parse nil as CSV" if data.nil?

    options.each_key do |k|
      raise ArgumentError, "unknown keyword: #{k.inspect}" unless DEFAULT_OPTIONS.key?(k)
    end

    if data.is_a?(String)
      @raw_string = data
      @io = StringIO.new(data)
    else
      @raw_string = nil
      @io = data
    end

    opts = DEFAULT_OPTIONS.merge(options)
    @col_sep = opts[:col_sep].to_s
    raise ArgumentError, ":col_sep must be 1 or more characters: #{@col_sep.inspect}" if @col_sep.empty?

    @row_sep = opts[:row_sep]
    @detected_row_sep = nil
    @quote_char = opts[:quote_char].nil? ? nil : opts[:quote_char].to_s
    if @quote_char && @quote_char.length != 1
      raise ArgumentError, ":quote_char has to be nil or a single character String"
    end

    @field_size_limit = opts[:field_size_limit]
    @max_field_size = opts[:max_field_size]
    @effective_max_field_size = if !@max_field_size.nil?
      @max_field_size
    elsif !@field_size_limit.nil?
      @field_size_limit - 1
    end
    @unconverted_fields = !!opts[:unconverted_fields]
    @use_headers = opts[:headers]
    @return_headers = !!opts[:return_headers]
    @write_headers = !!opts[:write_headers]
    @skip_blanks = !!opts[:skip_blanks]
    @skip_lines = opts[:skip_lines]
    if @skip_lines.is_a?(String)
      @skip_lines = Regexp.new(@skip_lines)
    end
    @liberal_parsing = !!opts[:liberal_parsing]
    @nil_value = opts[:nil_value]
    @empty_value = opts[:empty_value]
    @strip = opts[:strip]
    validate_strip_option!
    @quote_empty = !!opts[:quote_empty]
    @force_quotes = !!opts[:force_quotes]
    @write_nil_value = opts[:write_nil_value]
    @write_empty_value = opts[:write_empty_value]

    @converters = []
    add_converters @converters, opts[:converters], Converters if opts[:converters]

    @header_converters = []
    add_converters @header_converters, opts[:header_converters], HeaderConverters if opts[:header_converters]

    @write_converters = []
    if opts[:write_converters]
      Array(opts[:write_converters]).each { |c| @write_converters << c }
    end

    @lineno = 0
    @line = nil
    @headers = nil
    @raw_headers = nil
    @headers_written = false
    @returned_header_row = false
    @buffer = nil
    @io_start_pos = 0
    @pos = 0
    @eof = false

    init_headers if @use_headers
    if @write_headers && @headers.is_a?(Array) && !@headers_written
      @headers_written = true
      write_raw_row @headers
    end
  end

  attr_reader :col_sep, :quote_char, :field_size_limit, :max_field_size,
    :lineno, :line, :skip_lines

  #: () -> untyped
  def row_sep
    (@row_sep == :auto) ? detect_row_sep : @row_sep.to_s
  end

  #: () -> Array[untyped]
  def converters
    @converters.dup
  end

  #: () -> Array[untyped]
  def header_converters
    @header_converters.dup
  end

  #: () -> bool
  def unconverted_fields?
    @unconverted_fields
  end

  #: () -> untyped
  def headers
    @headers || (@use_headers ? true : nil)
  end

  #: () -> bool
  def return_headers?
    @return_headers
  end

  #: () -> bool
  def write_headers?
    @write_headers
  end

  #: () -> bool
  def skip_blanks?
    @skip_blanks
  end

  #: () -> bool
  def force_quotes?
    @force_quotes
  end

  #: () -> bool
  def liberal_parsing?
    @liberal_parsing
  end

  #: () -> bool
  def header_row?
    !!(@use_headers && @headers.nil?)
  end

  #: (?untyped) ?{ (untyped, ?FieldInfo) -> untyped } -> void
  def convert name = nil, &converter
    if name
      add_converters @converters, name, Converters
    elsif converter
      @converters << converter
    else
      raise ArgumentError, "No converter specified"
    end
  end

  #: (?untyped) ?{ (untyped, ?FieldInfo) -> untyped } -> void
  def header_convert name = nil, &converter
    if name
      add_converters @header_converters, name, HeaderConverters
    elsif converter
      @header_converters << converter
    else
      raise ArgumentError, "No converter specified"
    end
  end

  #: (untyped) -> self
  def << row
    if @write_headers && @headers.is_a?(Array) && !@headers_written
      @headers_written = true
      write_raw_row @headers
    end

    fields = case row
    when Row
      row.fields
    when Hash
      if @headers.is_a?(Array)
        @headers.map { |h| row[h] }
      else
        row.values
      end
    when Array
      row
    else
      row.to_a
    end

    write_raw_row fields
    self
  end

  alias add_row <<
  alias puts <<

  #: () ?{ (untyped) -> untyped } -> untyped
  def each
    return to_enum(__method__) unless block_given?
    while (row = shift)
      yield row
    end
    @raw_string || @io
  end

  #: () -> untyped
  def read
    rows = to_a
    if @use_headers
      Table.new rows, headers: @headers || []
    else
      rows
    end
  end

  alias readlines read

  #: () -> untyped
  def shift
    if @use_headers && @headers.nil?
      raw = parse_next_record
      return nil if raw.nil?
      @raw_headers = raw[0].dup
      @headers = convert_headers(raw)
      if @return_headers
        @returned_header_row = true
        return build_header_row
      end
    elsif @use_headers && @return_headers && !@returned_header_row
      @returned_header_row = true
      return build_header_row
    end

    raw = parse_next_record
    return nil if raw.nil?

    fields, quoted_flags = raw
    converted = apply_converters(fields, quoted_flags)

    result = if @use_headers
      Row.new @headers, converted, false
    else
      converted
    end

    if @unconverted_fields
      orig = fields.dup
      result.define_singleton_method(:unconverted_fields) { orig }
    end

    result
  end

  alias gets shift
  alias readline shift

  #: () -> Integer
  def rewind
    @lineno = 0
    @line = nil
    @buffer = nil
    @io_start_pos = 0
    @pos = 0
    @eof = false
    @detected_row_sep = nil
    @returned_header_row = false
    if @use_headers && !@use_headers.is_a?(Array) && !@use_headers.is_a?(String)
      @headers = nil
      @raw_headers = nil
    end
    @io.rewind
    0
  end

  #: () -> untyped
  def close
    @io.close
  end

  #: () -> untyped
  def closed?
    @io.closed?
  end

  #: () -> untyped
  def close_read
    @io.close_read
  end

  #: () -> untyped
  def close_write
    @io.close_write
  end

  #: () -> untyped
  def eof?
    @eof
  end

  alias eof eof?

  #: () -> untyped
  def to_io
    @io
  end

  #: () -> untyped
  def string
    @raw_string || (@io.respond_to?(:string) ? @io.string : nil)
  end

  #: () -> untyped
  def path
    @io.respond_to?(:path) ? @io.path : nil
  end

  #: () -> untyped
  def pos
    if @buffer
      @io_start_pos + @buffer[0...@pos].bytesize
    else
      @io.pos
    end
  end

  alias tell pos

  #: (untyped) -> untyped
  def pos= value
    @buffer = nil
    @pos = 0
    @eof = false
    @io.pos = value
  end

  #: (*untyped) -> untyped
  def seek *args
    @buffer = nil
    @pos = 0
    @eof = false
    @io.seek(*args)
  end

  #: (*untyped) -> untyped
  def reopen *args
    @buffer = nil
    @pos = 0
    @eof = false
    @detected_row_sep = nil
    @io.reopen(*args)
  end

  #: () -> self
  def binmode
    @io.binmode
    self
  end

  #: () -> untyped
  def binmode?
    @io.binmode?
  end

  #: () -> self
  def flush
    @io.flush
    self
  end

  #: () -> untyped
  def fsync
    @io.fsync
  end

  #: () -> untyped
  def fileno
    @io.fileno
  end

  #: () -> untyped
  def to_i
    @io.to_i
  end

  #: (*untyped) -> untyped
  def flock *args
    @io.flock(*args)
  end

  #: (*untyped) -> untyped
  def ioctl *args
    @io.ioctl(*args)
  end

  #: (*untyped) -> untyped
  def fcntl *args
    @io.fcntl(*args)
  end

  #: () -> untyped
  def isatty
    @io.isatty
  end

  alias tty? isatty

  #: () -> untyped
  def pid
    @io.pid
  end

  #: () -> untyped
  def stat
    @io.stat
  end

  #: (untyped) -> untyped
  def truncate integer
    @buffer = nil
    @pos = 0
    @io.truncate integer
  end

  #: () -> untyped
  def sync
    @io.sync
  end

  #: (untyped) -> untyped
  def sync= value
    @io.sync = value
  end

  #: () -> untyped
  def external_encoding
    @io.respond_to?(:external_encoding) ? @io.external_encoding : nil
  end

  #: () -> untyped
  def internal_encoding
    @io.respond_to?(:internal_encoding) ? @io.internal_encoding : nil
  end

  #: () -> untyped
  def encoding
    if @raw_string
      @raw_string.encoding
    elsif @io.respond_to?(:external_encoding) && @io.external_encoding
      @io.external_encoding
    else
      Encoding.default_external
    end
  end

  #: () -> String
  def inspect
    "#<#{self.class} io_type:#{@io.class} encoding:#{encoding.name} lineno:#{@lineno} col_sep:#{@col_sep.inspect} row_sep:#{row_sep.inspect} quote_char:#{@quote_char.inspect}>"
  end

  private

  #: () -> void
  def validate_strip_option!
    if @strip == true
      if @col_sep == " " || @col_sep == "\t"
        raise ArgumentError, "Cannot use strip: true with whitespace col_sep: #{@col_sep.inspect}"
      end
    elsif @strip.is_a?(String)
      if @strip.length > 1
        raise ArgumentError, "strip must be a single character String or boolean: #{@strip.inspect}"
      end
      if !@strip.empty? && @col_sep.include?(@strip)
        raise ArgumentError, "Cannot use strip: #{@strip.inspect} with col_sep: #{@col_sep.inspect}"
      end
    end
  end

  #: () -> void
  def init_headers
    case @use_headers
    when Array
      @raw_headers = @use_headers.dup
      @headers = convert_headers([@use_headers.dup, Array.new(@use_headers.length, false)])
    when String
      parsed = CSV.parse_line(@use_headers, col_sep: @col_sep, quote_char: @quote_char)
      @raw_headers = parsed ? parsed.dup : []
      @headers = parsed ? convert_headers([parsed, Array.new(parsed.length, false)]) : []
    end
  end

  #: () -> Row
  def build_header_row
    fields = @raw_headers || @headers
    row = Row.new(@headers, fields, true)
    if @unconverted_fields
      orig = fields.dup
      row.define_singleton_method(:unconverted_fields) { orig }
    end
    row
  end

  #: (Array[untyped], untyped, Hash[Symbol, untyped]) -> void
  def add_converters target, spec, builtins
    items = spec.is_a?(Array) ? spec : [spec]
    items.each do |item|
      if item.is_a?(Symbol)
        builtin = builtins[item]
        if builtin.is_a?(Array)
          add_converters target, builtin, builtins
        elsif builtin
          target << builtin
        end
      elsif item
        target << item
      end
    end
  end

  #: () -> String
  def output_row_sep
    (@row_sep == :auto) ? "\n" : @row_sep.to_s
  end

  #: () -> String
  def detect_row_sep
    return @detected_row_sep if @detected_row_sep
    if @buffer
      found = scan_row_sep(@buffer[@pos..])
      return @detected_row_sep = found || "\n"
    elsif @raw_string
      found = scan_row_sep(@raw_string)
      return @detected_row_sep = found || "\n"
    elsif @io.respond_to?(:string)
      found = scan_row_sep(@io.string.byteslice(@io.pos..-1))
      return @detected_row_sep = found || "\n"
    elsif @io.respond_to?(:pos) && @io.respond_to?(:pos=)
      begin
        saved = @io.pos
        begin
          prev_cr = false
          while (chunk = @io.read(1024))
            break if chunk.empty?
            if prev_cr
              @detected_row_sep = chunk.start_with?("\n") ? "\r\n" : "\r"
              return @detected_row_sep
            end
            found = scan_row_sep(chunk)
            if found
              if found == "\r" && chunk.end_with?("\r") && chunk.index("\r") == chunk.length - 1
                prev_cr = true
                next
              end
              return @detected_row_sep = found
            end
          end
          return @detected_row_sep = "\r" if prev_cr
        ensure
          @io.pos = saved
        end
      rescue IOError, Errno::ESPIPE
        # Write-only or non-seekable IO: fall back to default "\n".
      end
    end

    @detected_row_sep = "\n"
  end

  #: (String?) -> String?
  def scan_row_sep sample
    return nil unless sample
    i = 0
    len = sample.length
    while i < len
      ch = sample[i]
      if ch == "\r"
        return (i + 1 < len && sample[i + 1] == "\n") ? "\r\n" : "\r"
      elsif ch == "\n"
        return "\n"
      end
      i += 1
    end
    nil
  end

  #: () -> String
  def ensure_buffer
    if @buffer.nil?
      @io_start_pos = if @io.respond_to?(:pos)
        begin
          @io.pos
        rescue Errno::ESPIPE
          0
        end
      else
        0
      end
      @buffer = @io.read || ""
      @pos = 0
    end
    @buffer
  end

  #: () -> void
  def sync_io_pos
    return unless @buffer && @io.respond_to?(:pos=)
    @io.pos = @io_start_pos + @buffer[0...@pos].bytesize
  rescue Errno::ESPIPE
    # Non-seekable IO (pipe, socket, tty).
  end

  #: () -> Array[untyped]?
  def parse_next_record
    buf = ensure_buffer
    len = buf.length
    sep = (@row_sep == :auto) ? detect_row_sep : @row_sep.to_s

    loop do
      if @pos >= len
        @eof = true
        sync_io_pos
        return nil
      end

      record_start = @pos
      error_lineno = @lineno + 1

      if @skip_lines
        line_end = find_raw_line_end(buf, @pos, len, sep)
        raw_line = buf[@pos...line_end]
        if @skip_lines.match?(raw_line)
          @pos = skip_line_ending(buf, line_end, len, sep)
          sync_io_pos
          next
        end
      end

      fields, quoted_flags = parse_record(buf, len, sep, error_lineno)
      if fields.nil?
        @eof = true
        sync_io_pos
        return nil
      end

      if @skip_blanks && fields.empty?
        sync_io_pos
        next
      end

      @lineno += 1
      @line = buf[record_start...@pos]
      @eof = true if @pos >= len
      sync_io_pos
      return [fields, quoted_flags]
    end
  end

  #: (String, Integer, Integer, String) -> Integer
  def find_raw_line_end buf, start, len, sep
    return len if sep.empty?
    idx = buf.index(sep, start)
    idx || len
  end

  #: (String, Integer, Integer, String) -> Integer
  def skip_line_ending buf, pos, len, sep
    return pos if pos >= len || sep.empty?
    (buf[pos, sep.length] == sep) ? pos + sep.length : pos
  end

  #: (String, Integer, String) -> Integer
  def row_sep_at buf, pos, sep
    return 0 if sep.empty? || pos >= buf.length
    (buf[pos, sep.length] == sep) ? sep.length : 0
  end

  #: (String, Integer, String, Integer) -> Array[Array[untyped]]
  def parse_record buf, len, sep, error_lineno
    col_sep = @col_sep
    col_sep_len = col_sep.length
    quote_char = @quote_char

    skip_strip_chars buf, len, col_sep, col_sep_len, sep if @strip
    return [nil, nil] if @pos >= len

    sep_len = row_sep_at(buf, @pos, sep)
    if sep_len > 0
      @pos += sep_len
      return [[], []]
    end

    fields = []
    quoted_flags = []

    loop do
      skip_strip_chars buf, len, col_sep, col_sep_len, sep if @strip && !fields.empty?

      if quote_char && @pos < len && buf[@pos] == quote_char
        value, was_quoted = parse_quoted_field(buf, len, col_sep, col_sep_len, quote_char, sep, error_lineno)
      else
        value = parse_unquoted_field(buf, len, col_sep, col_sep_len, quote_char, sep, error_lineno)
        was_quoted = false
      end

      if was_quoted
        value = @empty_value if value.empty?
      else
        value = apply_strip(value) if @strip && value
        value = @nil_value if value.empty?
      end

      if @effective_max_field_size && value.is_a?(String) && value.length > @effective_max_field_size
        raise MalformedCSVError.new("Field size exceeded: #{value.length} > #{@effective_max_field_size}", error_lineno)
      end

      fields << value
      quoted_flags << was_quoted

      if @pos < len && buf[@pos, col_sep_len] == col_sep
        @pos += col_sep_len
        next
      end

      sep_len = row_sep_at(buf, @pos, sep)
      if sep_len > 0
        @pos += sep_len
      end
      break
    end

    [fields, quoted_flags]
  end

  #: (String, Integer, String, Integer, String, String, Integer) -> Array[untyped]
  def parse_quoted_field buf, len, col_sep, col_sep_len, quote_char, sep, error_lineno
    @pos += 1 # skip opening quote
    out = +""
    closed = false

    while @pos < len
      ch = buf[@pos]
      if ch == quote_char
        if @pos + 1 < len && buf[@pos + 1] == quote_char
          out << quote_char
          @pos += 2
        else
          @pos += 1
          closed = true
          break
        end
      else
        out << ch
        @pos += 1
      end
    end

    unless closed
      raise MalformedCSVError.new("Unclosed quoted field", error_lineno)
    end

    pos_after_quote = @pos
    skip_strip_chars buf, len, col_sep, col_sep_len, sep if @strip

    if @pos < len && buf[@pos, col_sep_len] != col_sep && row_sep_at(buf, @pos, sep) == 0
      if @liberal_parsing
        @pos = pos_after_quote
        rest = parse_unquoted_field(buf, len, col_sep, col_sep_len, nil, sep, error_lineno)
        return ["#{quote_char}#{out}#{quote_char}#{rest}", false]
      end
      raise MalformedCSVError.new("Any value after quoted field isn't allowed", error_lineno)
    end

    [out, true]
  end

  #: (String, Integer, String, Integer, String?, String, Integer) -> String
  def parse_unquoted_field buf, len, col_sep, col_sep_len, quote_char, sep, error_lineno
    start = @pos
    crlf_mode = sep == "\r\n"
    while @pos < len
      break if buf[@pos, col_sep_len] == col_sep
      break if row_sep_at(buf, @pos, sep) > 0
      ch = buf[@pos]
      if crlf_mode && (ch == "\n" || ch == "\r")
        raise MalformedCSVError.new("Unquoted fields do not allow new line <#{ch.inspect}>", error_lineno)
      end
      if quote_char && !@liberal_parsing && ch == quote_char
        raise MalformedCSVError.new("Illegal quoting", error_lineno)
      end
      @pos += 1
    end
    buf[start...@pos]
  end

  #: (String, Integer, String, Integer, String) -> void
  def skip_strip_chars buf, len, col_sep, col_sep_len, sep
    if @strip == true
      while @pos < len
        break if buf[@pos, col_sep_len] == col_sep || row_sep_at(buf, @pos, sep) > 0
        ch = buf[@pos]
        break unless ch == " " || ch == "\t" || ch == "\f" || ch == "\v"
        @pos += 1
      end
    else
      s = @strip.to_s
      return if s.empty?
      slen = s.length
      while @pos < len && buf[@pos, slen] == s
        break if buf[@pos, col_sep_len] == col_sep || row_sep_at(buf, @pos, sep) > 0
        @pos += slen
      end
    end
  end

  #: (String) -> String
  def apply_strip value
    if @strip == true
      value.strip
    else
      s = @strip.to_s
      return value if s.empty?
      res = value
      res = res.delete_prefix(s) while res.start_with?(s)
      res = res.delete_suffix(s) while res.end_with?(s)
      res
    end
  end

  #: (Array[Array[untyped]]) -> Array[untyped]
  def convert_headers raw
    fields, quoted_flags = raw
    return fields if @header_converters.empty?
    fields.each_with_index.map do |header, i|
      next header if header.nil?
      info = FieldInfo.new(i, @lineno, nil, quoted_flags[i])
      @header_converters.reduce header do |val, conv|
        break val if val.nil?
        (conv.arity == 1) ? conv.call(val) : conv.call(val, info)
      end
    end
  end

  #: (Array[untyped], Array[bool]) -> Array[untyped]
  def apply_converters fields, quoted_flags
    return fields if @converters.empty?
    fields.each_with_index.map do |field, i|
      info = FieldInfo.new(i, @lineno, @headers ? @headers[i] : nil, quoted_flags[i])
      val = field
      @converters.each do |conv|
        val = (conv.arity == 1) ? conv.call(val) : conv.call(val, info)
        break unless val.is_a?(String)
      end
      val
    end
  end

  #: (Array[untyped]) -> void
  def write_raw_row fields
    sep = output_row_sep
    formatted = fields.map do |field|
      if !@write_converters.empty?
        field = @write_converters.reduce(field) { |val, conv| conv.call val }
      end
      format_field field
    end
    line_str = formatted.join(@col_sep) + sep
    @io.write line_str
    @buffer = nil
    @pos = 0
    @lineno += 1
  end

  #: (untyped) -> String
  def format_field field
    if field.nil?
      if @write_nil_value.nil?
        return (@force_quotes && @quote_char) ? "#{@quote_char}#{@quote_char}" : ""
      else
        field = @write_nil_value
      end
    end

    str = field.to_s
    if str.empty?
      if @write_empty_value.nil?
        return (@force_quotes && @quote_char) ? "#{@quote_char}#{@quote_char}" : ""
      end
      str = @write_empty_value.to_s
      if str.empty?
        return ((@force_quotes || @quote_empty) && @quote_char) ? "#{@quote_char}#{@quote_char}" : ""
      end
    end

    if @quote_char
      needs_quote = @force_quotes ||
        str.include?(@col_sep) ||
        str.include?(@quote_char) ||
        str.include?("\r") ||
        str.include?("\n")
      if needs_quote
        escaped = str.gsub(@quote_char, "#{@quote_char}#{@quote_char}")
        "#{@quote_char}#{escaped}#{@quote_char}"
      else
        str
      end
    else
      str
    end
  end
end

class Array
  #: (**untyped) -> String
  def to_csv **options
    CSV.generate_line self, **options
  end
end

class String
  #: (**untyped) -> untyped
  def parse_csv **options
    CSV.parse_line self, **options
  end
end

module Kernel
  private

  #: (*untyped, **untyped) ?{ (CSV) -> untyped } -> untyped
  def CSV *args, **options, &block
    CSV.instance(*args, **options, &block)
  end
end
