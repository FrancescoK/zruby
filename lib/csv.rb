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

    #: (?untyped, **untyped) { (CSV) -> untyped } -> String
    def generate str = nil, **options
      encoding = options[:encoding]
      if str.nil?
        str = +""
        str.force_encoding encoding if encoding
        io = StringIO.new(str)
      else
        coerced = String.try_convert(str)
        raise TypeError, "no implicit conversion of #{str.class} into String" if coerced.nil?
        str = coerced
        raise IOError, "not opened for writing" if str.frozen?
        io = StringIO.new(str)
        io.seek 0, IO::SEEK_END
        io.set_encoding encoding if encoding
      end
      csv = new(io, **options)
      yield csv
      str
    end

    #: (untyped, **untyped) -> String
    def generate_line row, **options
      str = +""
      if options[:encoding]
        str.force_encoding options[:encoding]
      else
        fallback_encoding = nil
        output_encoding = nil
        row.each do |field|
          next unless field.is_a?(String)
          fallback_encoding ||= field.encoding
          next if field.ascii_only?
          output_encoding = field.encoding
          break
        end
        output_encoding ||= fallback_encoding
        str.force_encoding output_encoding if output_encoding
      end
      csv = new(StringIO.new(str), **options)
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
      path_like = filename.is_a?(String) || (!filename.is_a?(IO) && filename.respond_to?(:to_path))
      if !path_like && (filename.respond_to?(:read) || filename.respond_to?(:write))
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

  #: (untyped, ?col_sep: untyped, ?row_sep: untyped, ?quote_char: untyped, ?field_size_limit: untyped, ?max_field_size: untyped, ?converters: untyped, ?unconverted_fields: untyped, ?headers: untyped, ?return_headers: untyped, ?write_headers: untyped, ?header_converters: untyped, ?skip_blanks: untyped, ?force_quotes: untyped, ?skip_lines: untyped, ?liberal_parsing: untyped, ?internal_encoding: untyped, ?external_encoding: untyped, ?encoding: untyped, ?nil_value: untyped, ?empty_value: untyped, ?strip: untyped, ?quote_empty: untyped, ?write_converters: untyped, ?write_nil_value: untyped, ?write_empty_value: untyped) -> void
  def initialize data,
    col_sep: ",",
    row_sep: :auto,
    quote_char: '"',
    field_size_limit: nil,
    max_field_size: nil,
    converters: nil,
    unconverted_fields: nil,
    headers: false,
    return_headers: false,
    write_headers: nil,
    header_converters: nil,
    skip_blanks: false,
    force_quotes: false,
    skip_lines: nil,
    liberal_parsing: false,
    internal_encoding: nil,
    external_encoding: nil,
    encoding: nil,
    nil_value: nil,
    empty_value: "",
    strip: false,
    quote_empty: true,
    write_converters: nil,
    write_nil_value: nil,
    write_empty_value: ""
    raise ArgumentError, "Cannot parse nil as CSV" if data.nil?
    _ = external_encoding

    if data.is_a?(String)
      if encoding
        if encoding.is_a?(String)
          data_external_encoding, data_internal_encoding = encoding.split(":", 2)
          data = if data_internal_encoding
            data.encode data_internal_encoding, data_external_encoding
          else
            data.dup.force_encoding data_external_encoding
          end
        else
          data = data.dup.force_encoding(encoding)
        end
      end
      @raw_string = data
      @io = StringIO.new(data)
    else
      @raw_string = nil
      @io = data
    end
    @encoding = determine_encoding(encoding, internal_encoding)

    @col_sep = col_sep.to_s
    raise ArgumentError, ":col_sep must be 1 or more characters: #{@col_sep.inspect}" if @col_sep.empty?

    @row_sep = row_sep
    @detected_row_sep = nil
    @quote_char = quote_char.nil? ? nil : quote_char.to_s
    if @quote_char && @quote_char.length != 1
      raise ArgumentError, ":quote_char has to be nil or a single character String"
    end

    @field_size_limit = field_size_limit
    @max_field_size = max_field_size
    @effective_max_field_size = if !@max_field_size.nil?
      @max_field_size
    elsif !@field_size_limit.nil?
      @field_size_limit - 1
    end
    @unconverted_fields = !!unconverted_fields
    @use_headers = headers
    @return_headers = !!return_headers
    @write_headers = !!write_headers
    @skip_blanks = !!skip_blanks
    @skip_lines = skip_lines
    @liberal_parsing = !!liberal_parsing
    @nil_value = nil_value
    @empty_value = empty_value
    @strip = normalize_strip_option(strip)
    @quote_empty = !!quote_empty
    @force_quotes = !!force_quotes
    @write_nil_value = write_nil_value
    @write_empty_value = write_empty_value

    @converters = []
    add_converters @converters, converters, Converters if converters

    @header_converters = []
    add_converters @header_converters, header_converters, HeaderConverters if header_converters

    @write_converters = []
    if write_converters
      Array(write_converters).each { |c| @write_converters << c }
    end

    @lineno = 0
    @line = nil
    @headers = nil
    @raw_headers = nil
    @headers_written = false
    @returned_header_row = false
    @buffer = nil
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
    @eof = false
    @unquoted_stop_re = nil
    @unquoted_stop_re_sep = nil
    @unquoted_noquote_stop_re = nil
    @unquoted_noquote_stop_re_sep = nil

    init_headers if @use_headers
    if @write_headers && @headers.is_a?(Array) && !@headers_written
      @headers_written = true
      write_raw_row @headers, convert: false
    end
  end

  attr_reader :col_sep, :quote_char, :field_size_limit, :max_field_size,
    :lineno, :line, :skip_lines, :encoding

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

  #: (?untyped) ?{ (untyped, ?FieldInfo) -> untyped } -> Array[untyped]
  def convert name = nil, &converter
    if name
      add_converters @converters, name, Converters
    elsif converter
      @converters << converter
    else
      raise ArgumentError, "No converter specified"
    end
    @converters
  end

  #: (?untyped) ?{ (untyped, ?FieldInfo) -> untyped } -> Array[untyped]
  def header_convert name = nil, &converter
    if name
      add_converters @header_converters, name, HeaderConverters
    elsif converter
      @header_converters << converter
    else
      raise ArgumentError, "No converter specified"
    end
    @header_converters
  end

  #: (untyped) -> self
  def << row
    if @write_headers && @headers.is_a?(Array) && !@headers_written
      @headers_written = true
      write_raw_row @headers, convert: false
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
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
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

  #: () -> bool
  def eof?
    return true if @eof
    return false if @buffer.nil?
    return false if @pos < @buffer.bytesize
    return true if @io_eof
    (@io.is_a?(File) || (defined?(Tempfile) && @io.is_a?(Tempfile))) ? !!@io.eof? : false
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
      @buffer_io_offset + @pos
    else
      @io.pos
    end
  end

  alias tell pos

  #: (untyped) -> untyped
  def pos= value
    @buffer = nil
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
    @eof = false
    @io.pos = value
  end

  #: (*untyped) -> untyped
  def seek *args
    @buffer = nil
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
    @eof = false
    @io.seek(*args)
  end

  #: (*untyped) -> untyped
  def reopen *args
    @buffer = nil
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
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
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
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

  #: () -> String
  def inspect
    "#<#{self.class} io_type:#{@io.class} encoding:#{@encoding.name} lineno:#{@lineno} col_sep:#{@col_sep.inspect} row_sep:#{row_sep.inspect} quote_char:#{@quote_char.inspect}>"
  end

  private

  #: () -> untyped
  def raw_encoding
    if @io.respond_to?(:internal_encoding) && @io.internal_encoding
      @io.internal_encoding
    elsif @io.respond_to?(:external_encoding) && @io.external_encoding
      @io.external_encoding
    elsif @io.respond_to?(:encoding)
      @io.encoding
    end
  end

  #: (untyped, untyped) -> untyped
  def determine_encoding encoding, internal_encoding
    io_encoding = raw_encoding
    return io_encoding if io_encoding

    return Encoding.find(internal_encoding) if internal_encoding

    if encoding
      enc = encoding.is_a?(String) ? encoding.split(":", 2).first : encoding
      return Encoding.find(enc)
    end

    Encoding.default_internal || Encoding.default_external
  end

  #: (untyped) -> untyped
  def normalize_strip_option strip
    if strip.is_a?(String)
      if strip.empty?
        raise ArgumentError, ":strip must not be an empty String"
      elsif strip.length > 1
        raise ArgumentError, ":strip doesn't support 2 or more characters yet"
      elsif @col_sep.include?(strip)
        raise ArgumentError, "The provided strip (#{strip}) and col_sep (#{@col_sep}) options are incompatible."
      end
      strip
    elsif strip
      if /[ \t\f\v]/.match?(@col_sep)
        raise ArgumentError, "The provided strip (true) and col_sep (#{@col_sep}) options are incompatible."
      end
      true
    else
      false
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
    if @buffer && @pos < @buffer.bytesize
      found = scan_row_sep(@buffer, @pos)
      return @detected_row_sep = found || "\n"
    elsif @io.respond_to?(:string)
      found = scan_row_sep(@io.string, @io.pos)
      return @detected_row_sep = found || "\n"
    elsif @io.respond_to?(:pos) && @io.respond_to?(:pos=)
      begin
        saved = @io.pos
        begin
          prev_cr = false
          while (chunk = @io.read(1024))
            break if chunk.empty?
            if prev_cr
              @detected_row_sep = (chunk.getbyte(0) == 10) ? "\r\n" : "\r"
              return @detected_row_sep
            end
            found = scan_row_sep(chunk)
            if found
              if found == "\r" && chunk.getbyte(chunk.bytesize - 1) == 13 && chunk.byteindex("\r") == chunk.bytesize - 1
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

  #: (String?, ?Integer) -> String?
  def scan_row_sep sample, start = 0
    return nil unless sample
    idx = sample.byteindex(/[\r\n]/, start)
    return nil unless idx
    if sample.getbyte(idx) == 13
      (sample.getbyte(idx + 1) == 10) ? "\r\n" : "\r"
    else
      "\n"
    end
  end

  #: () -> untyped
  def current_io_pos
    return 0 unless @io.respond_to?(:pos)
    @io.pos
  rescue Errno::ESPIPE
    0
  end

  #: () -> void
  def ensure_buffer
    return unless @buffer.nil?
    @buffer_io_offset = current_io_pos
    @pos = 0
    @io_pos_rewound = false
    if @io.is_a?(StringIO)
      chunk = @io.read
      @buffer = chunk ? (chunk.frozen? ? +chunk : chunk) : +""
      @io_eof = true
    else
      @buffer = +""
      @io_eof = false
    end
  end

  #: () -> void
  def compact_buffer
    if @pos > 0 && @pos >= @buffer.bytesize
      @buffer_io_offset += @pos
      @buffer = +""
      @pos = 0
    end
  end

  #: (String?) -> bool
  def fill_buffer sep
    return false if @io_eof
    if @io_pos_rewound
      @io.pos = @buffer_io_offset + @buffer.bytesize
      @io_pos_rewound = false
    end
    chunk = if @io.is_a?(StringIO)
      @io_eof = true
      @io.read
    elsif @io.respond_to?(:gets)
      if sep && !sep.empty?
        @io.gets sep
      elsif @row_sep == :auto
        @io.gets "\n"
      else
        @io_eof = true
        @io.read
      end
    else
      @io_eof = true
      @io.read
    end

    if chunk.nil? || chunk.empty?
      @io_eof = true
      return false
    end

    if @buffer.empty?
      @buffer = chunk.frozen? ? +chunk : chunk
    else
      @buffer << chunk
    end
    true
  end

  #: () -> void
  def sync_io_pos
    return unless @buffer && @io.respond_to?(:pos=)
    if @io.is_a?(StringIO)
      @io.pos = @buffer_io_offset + @pos
    elsif @pos < @buffer.bytesize
      @io.pos = @buffer_io_offset + @pos
      @io_pos_rewound = true
    elsif @io_pos_rewound
      @io.pos = @buffer_io_offset + @pos
      @io_pos_rewound = false
    end
  rescue Errno::ESPIPE
    # Non-seekable IO (pipe, socket, tty).
  end

  #: (String, Integer, String) -> bool
  def bytes_match_at? buf, pos, sub
    slen = sub.bytesize
    return false if pos + slen > buf.bytesize
    i = 0
    while i < slen
      return false unless buf.getbyte(pos + i) == sub.getbyte(i)
      i += 1
    end
    true
  end

  #: (String) -> untyped
  def skip_line? raw_line
    if @skip_lines.is_a?(String)
      raw_line.include? @skip_lines
    elsif @skip_lines.respond_to?(:match?)
      @skip_lines.match? raw_line
    else
      @skip_lines.match raw_line
    end
  end

  #: (String, bool) -> Regexp
  def unquoted_stop_regexp sep, check_quote
    if check_quote && @quote_char && !@liberal_parsing
      return @unquoted_stop_re if @unquoted_stop_re && @unquoted_stop_re_sep == sep
      parts = [@col_sep, @quote_char]
      if sep == "\r\n"
        parts << "\r\n" << "\r" << "\n"
      elsif !sep.empty?
        parts << sep
      end
      @unquoted_stop_re_sep = sep
      @unquoted_stop_re = Regexp.union(parts)
    else
      return @unquoted_noquote_stop_re if @unquoted_noquote_stop_re && @unquoted_noquote_stop_re_sep == sep
      parts = [@col_sep]
      if sep == "\r\n"
        parts << "\r\n" << "\r" << "\n"
      elsif !sep.empty?
        parts << sep
      end
      @unquoted_noquote_stop_re_sep = sep
      @unquoted_noquote_stop_re = Regexp.union(parts)
    end
  end

  #: () -> Array[untyped]?
  def parse_next_record
    ensure_buffer

    while true
      compact_buffer
      if @pos >= @buffer.bytesize
        read_sep = (@row_sep == :auto) ? @detected_row_sep : @row_sep.to_s
        unless fill_buffer(read_sep)
          @eof = true
          sync_io_pos
          return nil
        end
      end

      sep = (@row_sep == :auto) ? detect_row_sep : @row_sep.to_s
      record_start = @pos
      error_lineno = @lineno + 1

      if @skip_lines
        line_end = find_raw_line_end(@pos, sep)
        raw_line = @buffer.byteslice(@pos, line_end - @pos)
        if skip_line?(raw_line)
          @pos = skip_line_ending(@buffer, line_end, sep)
          sync_io_pos
          next
        end
      end

      fields, quoted_flags = parse_record(sep, error_lineno)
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
      @line = @buffer.byteslice(record_start, @pos - record_start)
      @eof = true if @pos >= @buffer.bytesize && @io_eof
      sync_io_pos
      return [fields, quoted_flags]
    end
  end

  #: (Integer, String) -> Integer
  def find_raw_line_end start, sep
    if sep.empty?
      fill_buffer sep while !@io_eof
      return @buffer.bytesize
    end
    while true
      idx = @buffer.byteindex(sep, start)
      return idx if idx
      return @buffer.bytesize unless fill_buffer(sep)
    end
  end

  #: (String, Integer, String) -> Integer
  def skip_line_ending buf, pos, sep
    return pos if pos >= buf.bytesize || sep.empty?
    bytes_match_at?(buf, pos, sep) ? pos + sep.bytesize : pos
  end

  #: (String, Integer, String) -> Integer
  def row_sep_at buf, pos, sep
    return 0 if sep.empty? || pos >= buf.bytesize
    bytes_match_at?(buf, pos, sep) ? sep.bytesize : 0
  end

  #: (String, Integer) -> void
  def check_field_size value, error_lineno
    if @effective_max_field_size && value.length > @effective_max_field_size
      raise MalformedCSVError.new("Field size exceeded: #{value.length} > #{@effective_max_field_size}", error_lineno)
    end
  end

  #: (String, Integer) -> Array[Array[untyped]?]
  def parse_record sep, error_lineno
    col_sep = @col_sep
    col_sep_len = col_sep.bytesize
    quote_char = @quote_char

    skip_strip_chars sep if @strip
    if @pos >= @buffer.bytesize
      return [nil, nil] unless fill_buffer(sep)
      skip_strip_chars sep if @strip
      return [nil, nil] if @pos >= @buffer.bytesize
    end

    sep_len = row_sep_at(@buffer, @pos, sep)
    if sep_len > 0
      @pos += sep_len
      return [[], []]
    end

    fields = []
    quoted_flags = []

    while true
      skip_strip_chars sep if @strip && !fields.empty?

      if quote_char && @pos < @buffer.bytesize && bytes_match_at?(@buffer, @pos, quote_char)
        value, was_quoted = parse_quoted_field(sep, error_lineno)
      else
        value = parse_unquoted_field(sep, error_lineno, true)
        was_quoted = false
      end

      if was_quoted
        check_field_size value, error_lineno
        value = @empty_value if value.empty?
      else
        value = apply_strip(value) if @strip
        check_field_size value, error_lineno
        value = @nil_value if value.empty?
      end

      fields << value
      quoted_flags << was_quoted

      if @pos < @buffer.bytesize && bytes_match_at?(@buffer, @pos, col_sep)
        @pos += col_sep_len
        next
      end

      sep_len = row_sep_at(@buffer, @pos, sep)
      if sep_len > 0
        @pos += sep_len
      end
      break
    end

    [fields, quoted_flags]
  end

  #: (String, Integer) -> Array[untyped]
  def parse_quoted_field sep, error_lineno
    quote_char = @quote_char
    qlen = quote_char.bytesize
    @pos += qlen # skip opening quote
    out = nil
    chunk_start = @pos
    closed = false

    while true
      idx = @buffer.byteindex(quote_char, @pos)
      if idx.nil?
        @pos = @buffer.bytesize
        next if !@io_eof && fill_buffer(sep)
        break
      end

      after_q = idx + qlen
      if after_q >= @buffer.bytesize && !@io_eof
        fill_buffer sep
      end

      if after_q < @buffer.bytesize && bytes_match_at?(@buffer, after_q, quote_char)
        if out.nil?
          out = @buffer.byteslice(chunk_start, idx - chunk_start)
        else
          out << @buffer.byteslice(chunk_start, idx - chunk_start)
        end
        out << quote_char
        @pos = after_q + qlen
        chunk_start = @pos
      else
        if out.nil?
          out = @buffer.byteslice(chunk_start, idx - chunk_start)
        else
          out << @buffer.byteslice(chunk_start, idx - chunk_start)
        end
        @pos = after_q
        closed = true
        break
      end
    end

    unless closed
      raise MalformedCSVError.new("Unclosed quoted field", error_lineno)
    end

    skip_strip_chars sep if @strip

    if @pos < @buffer.bytesize && !bytes_match_at?(@buffer, @pos, @col_sep) && row_sep_at(@buffer, @pos, sep) == 0
      if @liberal_parsing
        rest = parse_unquoted_field(sep, error_lineno, false)
        return ["#{quote_char}#{out}#{quote_char}#{rest}", false]
      end
      raise MalformedCSVError.new("Any value after quoted field isn't allowed", error_lineno)
    end

    [out, true]
  end

  #: (String, Integer, bool) -> String
  def parse_unquoted_field sep, error_lineno, check_quote
    start = @pos
    col_sep = @col_sep
    crlf_mode = sep == "\r\n"
    stop_re = unquoted_stop_regexp(sep, check_quote)

    while true
      idx = @buffer.byteindex(stop_re, @pos)
      if idx.nil?
        @pos = @buffer.bytesize
        next if !@io_eof && fill_buffer(sep)
        break
      end

      if bytes_match_at?(@buffer, idx, col_sep) || row_sep_at(@buffer, idx, sep) > 0
        @pos = idx
        break
      end

      if crlf_mode
        b = @buffer.getbyte(idx)
        if b == 10 || b == 13
          ch = (b == 10) ? "\n" : "\r"
          raise MalformedCSVError.new("Unquoted fields do not allow new line <#{ch.inspect}>", error_lineno)
        end
      end

      raise MalformedCSVError.new("Illegal quoting", error_lineno)
    end

    @buffer.byteslice start, @pos - start
  end

  #: (String) -> void
  def skip_strip_chars sep
    buf = @buffer
    len = buf.bytesize
    if @strip == true
      while @pos < len
        b = buf.getbyte(@pos)
        break unless b == 32 || b == 9 || b == 12 || b == 11
        break if row_sep_at(buf, @pos, sep) > 0
        @pos += 1
      end
    else
      s = @strip
      slen = s.bytesize
      while @pos < len && bytes_match_at?(buf, @pos, s)
        break if row_sep_at(buf, @pos, sep) > 0
        @pos += slen
      end
    end
  end

  #: (String) -> String
  def apply_strip value
    len = value.bytesize
    start = 0
    finish = len
    if @strip == true
      while start < len
        b = value.getbyte(start)
        break unless b == 32 || b == 9 || b == 12 || b == 11
        start += 1
      end
      while finish > start
        b = value.getbyte(finish - 1)
        break unless b == 32 || b == 9 || b == 12 || b == 11
        finish -= 1
      end
    else
      s = @strip
      slen = s.bytesize
      while start + slen <= len && bytes_match_at?(value, start, s)
        start += slen
      end
      while finish - slen >= start && bytes_match_at?(value, finish - slen, s)
        finish -= slen
      end
    end
    (start == 0 && finish == len) ? value : value.byteslice(start, finish - start)
  end

  #: (Array[Array[untyped]]) -> Array[untyped]
  def convert_headers raw
    fields, quoted_flags = raw
    return fields if @header_converters.empty?
    fields.each_with_index.map do |header, i|
      next header if header.nil?
      info = FieldInfo.new(i, @lineno, nil, quoted_flags[i])
      val = header
      @header_converters.each do |conv|
        val = (conv.arity == 1) ? conv.call(val) : conv.call(val, info)
        break unless val.is_a?(String)
      end
      val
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

  #: (untyped, ?convert: bool) -> void
  def write_raw_row fields, convert: true
    sep = output_row_sep
    next_lineno = @lineno + 1
    formatted = fields.each_with_index.map do |field, i|
      if convert
        if field.nil?
          field = @write_nil_value
        elsif field.is_a?(String) && field.empty?
          field = @write_empty_value unless @write_empty_value == ""
        end
        unless @write_converters.empty?
          @write_converters.each do |conv|
            field = (conv.arity == 1) ? conv.call(field) : conv.call(field, FieldInfo.new(i, next_lineno, nil, false))
            break unless field.is_a?(String)
          end
        end
      end
      format_field field
    end
    line_str = formatted.join(@col_sep) + sep
    @io.write line_str
    @buffer = nil
    @buffer_io_offset = 0
    @pos = 0
    @io_eof = false
    @io_pos_rewound = false
    @lineno = next_lineno
  end

  #: (untyped) -> String
  def format_field field
    if field.nil?
      return (@force_quotes && @quote_char) ? "#{@quote_char}#{@quote_char}" : ""
    end

    str = field.to_s
    if str.empty?
      return ((@force_quotes || @quote_empty) && @quote_char) ? "#{@quote_char}#{@quote_char}" : ""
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
