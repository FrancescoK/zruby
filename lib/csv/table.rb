# frozen_string_literal: true

require_relative "row"

class CSV
  class Table
    include Enumerable

    #: (untyped, ?headers: untyped) -> void
    def initialize array_of_rows, headers: nil
      @table = array_of_rows
      @mode = :col_or_row
      @headers = headers || (@table.first ? @table.first.headers : [])
    end

    attr_reader :mode
    attr_reader :table
    protected :table

    #: () -> CSV::Table
    def by_col
      self.class.new(@table.dup, headers: @headers).by_col!
    end

    #: () -> self
    def by_col!
      @mode = :col
      self
    end

    #: () -> CSV::Table
    def by_col_or_row
      self.class.new(@table.dup, headers: @headers).by_col_or_row!
    end

    #: () -> self
    def by_col_or_row!
      @mode = :col_or_row
      self
    end

    #: () -> CSV::Table
    def by_row
      self.class.new(@table.dup, headers: @headers).by_row!
    end

    #: () -> self
    def by_row!
      @mode = :row
      self
    end

    #: () -> untyped
    def headers
      if @table.empty?
        @headers.is_a?(Array) ? @headers.dup : @headers
      else
        @headers = @table.first.headers
      end
    end

    #: (untyped) -> untyped
    def [] index_or_header
      if @mode == :row || (@mode == :col_or_row && (index_or_header.is_a?(Integer) || index_or_header.is_a?(Range)))
        @table[index_or_header]
      else
        @table.map { |row| row[index_or_header] }
      end
    end

    #: (untyped, untyped) -> untyped
    def []= index_or_header, value
      if @mode == :row || (@mode == :col_or_row && index_or_header.is_a?(Integer))
        if value.is_a?(Array)
          @table[index_or_header] = Row.new(headers, value)
        else
          @table[index_or_header] = value
        end
      elsif value.is_a?(Array)
        @table.each_with_index { |row, i| row[index_or_header] = value[i] }
      else
        @table.each { |row| row[index_or_header] = value }
      end
      value
    end

    #: (untyped) -> self
    def << row_or_array
      if row_or_array.is_a?(Array)
        @table << Row.new(headers, row_or_array)
      else
        @table << row_or_array
      end
      self
    end

    #: (*untyped) -> self
    def push *rows
      rows.each { |row| self << row }
      self
    end

    #: (*untyped) -> untyped
    def delete *indexes_or_headers
      if indexes_or_headers.empty?
        raise ArgumentError, "wrong number of arguments (given 0, expected 1+)"
      end
      @headers = @table.first.headers unless @table.empty?
      results = indexes_or_headers.map do |index_or_header|
        if @mode == :row || (@mode == :col_or_row && index_or_header.is_a?(Integer))
          @table.delete_at index_or_header
        elsif @table.empty?
          if @headers.is_a?(Array)
            if index_or_header.is_a?(Integer)
              @headers.delete_at index_or_header
            elsif (idx = @headers.index(index_or_header))
              @headers.delete_at idx
            end
          end
          []
        else
          @table.map { |row| row.delete(index_or_header)&.last }
        end
      end
      @headers = @table.first.headers unless @table.empty?
      (indexes_or_headers.size == 1) ? results.first : results
    end

    #: () ?{ (untyped) -> untyped } -> untyped
    def delete_if &block
      return to_enum(__method__) { size } unless block_given?
      @headers = @table.first.headers unless @table.empty?
      if @mode == :row || @mode == :col_or_row
        @table.delete_if(&block)
      else
        to_delete = []
        headers.each_with_index do |header, i|
          to_delete << i if yield([header, @table.map { |row| row[i] }])
        end
        to_delete.reverse_each do |i|
          if @table.empty?
            @headers.delete_at i if @headers.is_a?(Array)
          else
            @table.each { |row| row.delete i }
          end
        end
      end
      @headers = @table.first.headers unless @table.empty?
      self
    end

    #: (*untyped) -> untyped
    def values_at *indices_or_headers
      if @mode == :row || (@mode == :col_or_row && indices_or_headers.all? { |i| i.is_a?(Integer) || i.is_a?(Range) })
        @table.values_at(*indices_or_headers)
      else
        @table.map { |row| row.values_at(*indices_or_headers) }
      end
    end

    #: () ?{ (untyped) -> untyped } -> untyped
    def each &block
      return to_enum(__method__) { size } unless block_given?
      if @mode == :col
        headers.each_with_index { |header, i| yield [header, @table.map { |row| row[i] }] }
      else
        @table.each(&block)
      end
      self
    end

    #: (untyped) -> untyped
    def == other
      return @table == other.table if other.is_a?(CSV::Table)
      @table == other
    end

    #: () -> Array[Array[untyped]]
    def to_a
      array = [headers]
      @table.each do |row|
        array << row.fields unless row.header_row?
      end
      array
    end

    #: (?write_headers: untyped, ?limit: untyped, **untyped) -> String
    def to_csv write_headers: true, limit: nil, **options
      CSV.generate(**options) do |csv|
        csv << headers if write_headers
        rows = if limit.nil?
          @table
        else
          n = (limit < 0) ? @table.size + 1 + limit : limit
          (n > 0) ? @table.first(n) : []
        end
        rows.each do |row|
          csv << row.fields unless row.header_row?
        end
      end
    end

    alias to_s to_csv

    #: (untyped, *untyped) -> untyped
    def dig index_or_header, *index_or_headers
      value = self[index_or_header]
      if value.nil? || index_or_headers.empty?
        value
      else
        unless value.respond_to?(:dig)
          raise TypeError, "#{value.class} does not have #dig method"
        end
        value.dig(*index_or_headers)
      end
    end

    #: () -> untyped
    def empty?
      @table.empty?
    end

    #: () -> untyped
    def length
      @table.length
    end

    alias size length

    #: () -> String
    def inspect
      row_count = 1 + @table.count { |row| !row.header_row? }
      inspected = +"#<#{self.class} mode:#{@mode} row_count:#{row_count}>"
      summary = to_csv(limit: 5)
      inspected << "\n" << summary if summary.encoding.ascii_compatible?
      inspected
    end
  end
end
