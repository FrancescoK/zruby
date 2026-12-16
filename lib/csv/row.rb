# frozen_string_literal: true

class CSV
  class Row
    include Enumerable

    #: (untyped, untyped, ?untyped) -> void
    def initialize headers, fields, header_row = false
      @header_row = !!header_row
      headers.each { |h| h.freeze if h.is_a?(String) }
      @row = if headers.size >= fields.size
        headers.zip fields
      else
        fields.each_with_index.map { |f, i| [headers[i], f] }
      end
    end

    attr_reader :row
    protected :row

    #: () -> bool
    def header_row?
      @header_row
    end

    #: () -> bool
    def field_row?
      !@header_row
    end

    #: () -> Array[untyped]
    def headers
      @row.map(&:first)
    end

    #: (untyped, ?untyped) -> untyped
    def field header_or_index, minimum_index = 0
      finder = (header_or_index.is_a?(Integer) || header_or_index.is_a?(Range)) ? :[] : :assoc
      pair = @row[minimum_index..]&.public_send(finder, header_or_index)
      return nil if pair.nil?
      header_or_index.is_a?(Range) ? pair.map(&:last) : pair.last
    end

    alias [] field

    #: (untyped, *untyped) ?{ (untyped) -> untyped } -> untyped
    def fetch header, *varargs
      raise ArgumentError, "Too many arguments" if varargs.size > 1
      pair = @row.assoc(header)
      if pair
        pair.last
      elsif block_given?
        yield header
      elsif varargs.empty?
        raise KeyError, "key not found: #{header}"
      else
        varargs.first
      end
    end

    #: (untyped) -> bool
    def has_key? header
      !@row.assoc(header).nil?
    end

    alias include? has_key?
    alias key? has_key?
    alias member? has_key?
    alias header? has_key?

    #: (*untyped) -> untyped
    def []= *args
      value = args.pop
      if args.first.is_a?(Integer)
        if @row[args.first].nil?
          @row[args.first] = [nil, value]
          @row.map! { |pair| pair.nil? ? [nil, nil] : pair }
        else
          @row[args.first][1] = value
        end
      else
        idx = index(*args)
        if idx.nil?
          @row << [args.first, value]
        else
          @row[idx][1] = value
        end
      end
      value
    end

    #: (untyped) -> self
    def << arg
      if arg.is_a?(Array) && arg.size == 2
        @row << arg
      elsif arg.is_a?(Hash)
        arg.each { |pair| @row << pair }
      else
        @row << [nil, arg]
      end
      self
    end

    #: (*untyped) -> self
    def push *args
      args.each { |arg| self << arg }
      self
    end

    #: (untyped, ?untyped) -> untyped
    def delete header_or_index, minimum_index = 0
      if header_or_index.is_a?(Integer)
        @row.delete_at header_or_index
      elsif (i = index(header_or_index, minimum_index))
        @row.delete_at i
      else
        []
      end
    end

    #: () ?{ (untyped, untyped) -> untyped } -> untyped
    def delete_if &block
      return to_enum(__method__) { size } unless block_given?
      @row.delete_if(&block)
      self
    end

    #: (*untyped) -> Array[untyped]
    def fields *headers_and_indices
      if headers_and_indices.empty?
        @row.map(&:last)
      else
        headers_and_indices.each_with_object([]) do |h_or_i, all|
          if h_or_i.is_a?(Range)
            index_begin = h_or_i.begin
            index_end = h_or_i.end
            index_begin = index(index_begin) unless index_begin.nil? || index_begin.is_a?(Integer)
            index_end = index(index_end) unless index_end.nil? || index_end.is_a?(Integer)
            slice = Range.new(index_begin, index_end, h_or_i.exclude_end?)
            vals = @row[slice]
            all.concat vals.map(&:last) if vals
          else
            all << field(h_or_i)
          end
        end
      end
    end

    alias values_at fields

    #: (untyped, ?untyped) -> untyped
    def index header, minimum_index = 0
      min = (minimum_index < 0) ? minimum_index + @row.length : minimum_index
      return nil if min < 0
      idx = headers[min..]&.index(header)
      idx ? idx + min : nil
    end

    #: (untyped) -> bool
    def field? data
      fields.include? data
    end

    #: () ?{ (untyped, untyped) -> untyped } -> untyped
    def each &block
      return to_enum(__method__) { size } unless block_given?
      @row.each(&block)
      self
    end

    alias each_pair each

    #: (untyped) -> bool
    def == other
      return @row == other.row if other.is_a?(CSV::Row)
      @row == other
    end

    #: () ?{ (untyped, untyped) -> untyped } -> Hash[untyped, untyped]
    def to_h
      hash = {}
      if block_given?
        each do |key, _value|
          result = yield(key, self[key])
          result_array = Array.try_convert(result)
          raise TypeError, "wrong element type #{result.class} (expected array)" if result_array.nil?
          raise ArgumentError, "wrong array length (expected 2, was #{result_array.size})" unless result_array.size == 2

          k, v = result_array
          next if hash.key?(k)

          k.freeze if k.is_a?(String) && !k.frozen?
          hash[k] = v
        end
      else
        each { |key, value| hash[key] = value unless hash.key?(key) }
      end
      hash
    end

    alias to_hash to_h

    #: () -> Array[Array[untyped]]
    def to_ary
      to_a
    end

    #: (**untyped) -> String
    def to_csv **options
      fields.to_csv(**options)
    end

    alias to_s to_csv

    #: (untyped, *untyped) -> untyped
    def dig index_or_header, *indexes
      value = field(index_or_header)
      if value.nil? || indexes.empty?
        value
      else
        unless value.respond_to?(:dig)
          raise TypeError, "#{value.class} does not have #dig method"
        end
        value.dig(*indexes)
      end
    end

    #: () -> Array[untyped]
    def deconstruct
      fields
    end

    #: (untyped) -> Hash[untyped, untyped]
    def deconstruct_keys keys
      return to_h if keys.nil?
      out = {}
      keys.each { |k| out[k] = field(k) }
      out
    end

    #: () -> bool
    def empty?
      @row.empty?
    end

    #: () -> Integer
    def length
      @row.length
    end

    alias size length

    #: () -> String
    def inspect
      str = +"#<#{self.class}"
      each do |header, field|
        str << " #{header.is_a?(Symbol) ? header.to_s : header.inspect}:#{field.inspect}"
      end
      str << ">"
      str
    end

    private

    #: (untyped) -> void
    def initialize_copy other
      super
      @row = other.row.map(&:dup)
    end
  end
end
