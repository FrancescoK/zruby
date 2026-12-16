# frozen_string_literal: true

module Abbrev
  VERSION = "0.1.2"

  #: (untyped, ?untyped) -> Hash[String, String]
  def abbrev words, pattern = nil
    table = {}
    seen = Hash.new(0)

    if pattern.is_a?(String)
      pattern = /\A#{Regexp.quote(pattern)}/
    end

    words.each do |word|
      next if word.empty?
      len = word.size
      while len > 0
        abbrev = word[0, len]
        len -= 1

        next if pattern && pattern !~ abbrev

        case seen[abbrev] += 1
        when 1
          table[abbrev] = word
        when 2
          table.delete abbrev
        else
          break
        end
      end
    end

    words.each do |word|
      next if pattern && pattern !~ word

      table[word] = word
    end

    table
  end

  module_function :abbrev
end

class Array
  #: (?untyped) -> Hash[String, String]
  def abbrev pattern = nil
    Abbrev.abbrev self, pattern
  end
end
