# frozen_string_literal: true

require_relative "../../helper"
require "csv"
require "pathname"
require "tempfile"

class TestCSV < ZRuby::TestCase
  class StrLike
    def initialize str
      @str = str
    end

    def to_str
      @str
    end
  end

  def test_parse_basic_and_edge_cases
    assert_equal [], CSV.parse("")
    assert_equal [[]], CSV.parse("\n")
    assert_equal [["a", "b"], ["c", "d"]], CSV.parse("a,b\nc,d\n")
    assert_equal [["a", "b"], ["c", "d"]], CSV.parse("a,b\r\nc,d\r\n")
    assert_equal [["a", "b"], ["c", "d"]], CSV.parse("a,b\rc,d\r")
    assert_equal [["a", nil, "b", nil]], CSV.parse("a,,b,")
    assert_equal [["", nil, nil]], CSV.parse('"",,')
    assert_equal [['a"b', "c"]], CSV.parse('"a""b",c')
    assert_equal [["a\nb", "c"], ["d", "e"]], CSV.parse("\"a\nb\",c\nd,e")
    assert_equal [["a", "b"]], CSV.parse("a;b", col_sep: ";")
    assert_equal [["a", "b"], ["c", "d"]], CSV.parse("a::b|c::d|", col_sep: "::", row_sep: "|")
    assert_equal [["a", '"b"', "c"]], CSV.parse('a,"b",c', quote_char: nil)
    assert_equal [["a,b", "c"]], CSV.parse("'a,b',c", quote_char: "'")
    assert_equal [["a", "b"], ["c", "d\re", "f"]], CSV.parse("a,b\nc,d\re,f\n")
    assert_equal "\r\n", CSV.new("a,b\r\nc,d\r\n").row_sep
  end

  def test_parse_errors_and_liberal_parsing
    err = assert_raise(CSV::MalformedCSVError) { CSV.parse '"unclosed' }
    assert_equal 1, err.line_number
    assert_equal 1, err.lineno
    assert_equal "bad in line .", CSV::MalformedCSVError.new(:bad, nil).message

    err = assert_raise(CSV::MalformedCSVError) { CSV.parse "ok,1\na\"b,2" }
    assert_equal 2, err.line_number

    assert_raise(CSV::MalformedCSVError) { CSV.parse '"quoted" field' }
    assert_raise(CSV::MalformedCSVError) { CSV.parse "a,b\r\nc,d\ne,f\r\n" }
    assert_raise(CSV::MalformedCSVError) { CSV.parse "abc", field_size_limit: 3 }
    assert_equal [["ab"]], CSV.parse("ab", field_size_limit: 3)
    assert_equal [["abc"]], CSV.parse("  abc  ", strip: true, max_field_size: 3)
    assert_raise(CSV::MalformedCSVError) { CSV.parse "abcd", max_field_size: 3 }
    assert_raise(ArgumentError) { CSV.parse nil }
    assert_raise(ArgumentError) { CSV.new "", col_sep: "" }
    assert_raise(ArgumentError) { CSV.new "", quote_char: '""' }
    assert_raise(ArgumentError) { CSV.new "", bogus_opt: 1 }
    assert_raise(ArgumentError) { CSV.new "", strip: "ab" }
    assert_raise(ArgumentError) { CSV.new "", strip: true, col_sep: " " }

    assert_equal [["Johnson, Dwayne", 'Dwayne "The Rock" Johnson']],
      CSV.parse('"Johnson, Dwayne",Dwayne "The Rock" Johnson', liberal_parsing: true)
    assert_equal [['"quoted" field', "ok"]],
      CSV.parse('"quoted" field,ok', liberal_parsing: true)
    assert_equal [["a", '"b"c"', "d"]],
      CSV.parse('a,"b"c",d', liberal_parsing: true)
    assert_equal [['"a,b"c', "d"]],
      CSV.parse('"a,b"c,d', liberal_parsing: true)
    assert_equal [['"a"b"c', "d"]],
      CSV.parse('"a""b"c,d', liberal_parsing: true)
    assert_raise(CSV::MalformedCSVError) { CSV.parse 'a,"b,c', liberal_parsing: true }
  end

  def test_parse_options_and_lineno
    assert_equal [["a", "b"], ["  "], ["c", "d"]],
      CSV.parse("a,b\n\n  \nc,d\n", skip_blanks: true)
    assert_equal [["a", "b"]],
      CSV.parse("# comment\na,b\n# another\n", skip_lines: /\A#/)
    assert_equal [["a", " b ", "c"]],
      CSV.parse(' a , " b " , c ', strip: true)
    assert_equal [["a", "_b_", "c"]],
      CSV.parse('_a_,_"_b_"_,_c_', strip: "_")
    assert_equal [[]], CSV.parse("   \n", strip: true)
    assert_equal [], CSV.parse("   ", strip: true)
    assert_equal [["a", "b"], ["c", "d"]],
      CSV.parse("a,b\n   \nc,d\n", skip_blanks: true, strip: true)
    assert_equal [["a", "NULL", "EMPTY", "NULL"]],
      CSV.parse('a,,"",', nil_value: "NULL", empty_value: "EMPTY")

    csv = CSV.new("#skip\na,b\n\nc,d\n", skip_lines: /\A#/, skip_blanks: true)
    assert_equal ["a", "b"], csv.shift
    assert_equal 1, csv.lineno
    assert_equal ["c", "d"], csv.shift
    assert_equal 2, csv.lineno
  end

  def test_parse_line_and_core_ext
    assert_nil CSV.parse_line("")
    assert_equal [], CSV.parse_line("\n")
    assert_equal ["a", "b,c", "d"], 'a,"b,c",d'.parse_csv
    assert_equal "1,\"a,b\",3\n", [1, "a,b", 3].to_csv
  end

  def test_generate_and_formatting
    assert_equal "\n", CSV.generate_line([])
    assert_equal "\"\"\n", CSV.generate_line([""])
    assert_equal "\n", CSV.generate_line([nil])
    assert_equal ",\n", CSV.generate_line([nil, nil])
    assert_equal ",\n", CSV.generate_line(["", nil], quote_empty: false)
    assert_equal "\"a\",\"\",\"\",\"1\"\n", CSV.generate_line(["a", "", nil, 1], force_quotes: true)
    assert_equal "a,\"b\"\"c\",\"d\ne\"\n", CSV.generate_line(["a", 'b"c', "d\ne"])
    assert_equal "1,2", CSV.generate_line([1, 2], row_sep: nil)
    assert_equal "a|b,c|", CSV.generate_line(["a|b", "c"], row_sep: "|")
    assert_equal "1,,\n", CSV.generate_line([1, nil, ""], write_empty_value: nil)
    assert_equal "1,2\n3,4\n", CSV.generate_lines([[1, 2], [3, 4]])
    assert_equal "a,b\n", CSV.generate(headers: %w[a b], write_headers: true) {}
    assert_raise(IOError) { CSV.generate("frozen") { |c| c << [1] } }

    buf = +""
    out = CSV.generate(StrLike.new(buf), headers: ["x", "y"], write_headers: true) do |csv|
      csv << [1, 2]
      csv << {"x" => 3, "y" => 4}
    end
    assert_same buf, out
    assert_equal "x,y\n1,2\n3,4\n", buf

    s = +"a,b\n"
    CSV.new(s) << [1, 2]
    assert_equal "1,2\n", s
  end

  def test_headers_converters_and_unconverted_fields
    table = CSV.parse(" First Name ,Age,Score\nAlice,0x10,08\nBob,25,8\n",
      headers: true,
      converters: :numeric,
      header_converters: :symbol,
      unconverted_fields: true)
    assert_instance_of CSV::Table, table
    assert_equal %i[first_name age score], table.headers
    assert_equal 2, table.size
    assert_equal "Alice", table[0][:first_name]
    assert_equal 16, table[0][:age]
    assert_equal 8.0, table[0][:score]
    assert_equal ["Alice", "0x10", "08"], table[0].unconverted_fields
    assert_equal ["Alice", "Bob"], table[:first_name]
    assert_equal [16, 25], table.by_col[1]
    assert_equal({first_name: "Bob", age: 25, score: 8}, table.by_row[1].to_h)

    # First converter sees nil fields
    seen = []
    CSV.parse("a,,b", converters: ->(v) {
      seen << v
      v.nil? ? :empty : v
    })
    assert_equal ["a", nil, "b"], seen

    # return_headers keeps unconverted fields and attaches unconverted_fields
    csv = CSV.new("A,B\n1,2\n", headers: true, return_headers: true, header_converters: :downcase, unconverted_fields: true)
    hdr = csv.shift
    assert_equal true, hdr.header_row?
    assert_equal ["a", "b"], hdr.headers
    assert_equal ["A", "B"], hdr.fields
    assert_equal ["A", "B"], hdr.unconverted_fields

    # DateTimeMatcher handles ISO dates under :all
    all_parsed = CSV.parse("1,2.5,2026-01-15", converters: :all)
    assert_equal 1, all_parsed[0][0]
    assert_equal 2.5, all_parsed[0][1]
    assert_equal 2026, all_parsed[0][2].year

    empty_table = CSV.parse("", headers: true)
    assert_instance_of CSV::Table, empty_table
    assert_equal [], empty_table.headers
    assert_equal true, empty_table.empty?
    assert_equal true, CSV::Table.new([], headers: true).headers
  end

  def test_row_and_table_operations
    row = CSV::Row.new(["a", "b", "a"], [1, 2, 3])
    assert_equal false, row.header_row?
    assert_equal true, row.field_row?
    assert_equal 1, row["a"]
    assert_equal 3, row.field("a", 1.0)
    assert_equal 2.0, row.index("a", 1.0)
    assert_equal 2, row.index("a", -1)
    assert_equal [2, 3], row[1..2]
    assert_equal [1, 2, 3], row.fields("x".."y")
    assert_equal 2, row.fetch("b")
    assert_equal :default, row.fetch("z", :default)
    assert_equal "missing:z", row.fetch("z") { |k| "missing:#{k}" }
    assert_raise(KeyError) { row.fetch "z" }
    assert_equal true, row.header?("b")
    assert_equal true, row.field?(2)
    assert_equal [1, 2], row.values_at("a", "b")
    assert_equal [1, 2, 3], row.deconstruct
    assert_equal({"a" => 1, "z" => nil}, row.deconstruct_keys(["a", "z"]))
    assert_equal({a: 10, b: 20}, row.to_h { |k, v| [k.to_sym, v * 10] })
    assert_equal [["a", 1], ["b", 2], ["a", 3]], row.to_ary

    assert_equal [], row.delete("missing")
    assert_nil row.delete(99)
    assert_equal ["a", 3], row.delete("a", 1.0)

    row.push(["d", 4], {"e" => 5})
    assert_equal({"a" => 1, "b" => 2, "d" => 4, "e" => 5}, row.to_h)

    dup_tbl = CSV::Table.new([CSV::Row.new(["a", "b", "a"], [1, 2, 3]), CSV::Row.new(["a", "b", "a"], [4, 5, 6])])
    assert_equal [["a", [1, 4]], ["b", [2, 5]], ["a", [3, 6]]], dup_tbl.by_col.map { |pair| pair }
    assert_equal true, dup_tbl == dup_tbl.to_a[1..].map { |r| CSV::Row.new(["a", "b", "a"], r) }

    tbl = CSV::Table.new([CSV::Row.new(["a", "b"], [1, 2]), CSV::Row.new(["a", "b"], [3, 4])])
    tbl << [5, 6]
    assert_equal 3, tbl.size
    assert_equal [1, 3, 5], tbl["a"]
    assert_equal "a,b\n1,2\n3,4\n5,6\n", tbl.to_csv
    assert_equal "1,2\n3,4\n5,6\n", tbl.to_csv(write_headers: nil)
    assert_equal "#<CSV::Table mode:col_or_row row_count:4>\na,b\n1,2\n3,4\n5,6\n", tbl.inspect

    tbl.delete 0, 0, 0
    assert_equal ["a", "b"], tbl.headers

    empty_col = CSV::Table.new([], headers: %w[a b c]).by_col!
    assert_equal [], empty_col.delete("a")
    assert_equal %w[b c], empty_col.headers
    empty_col.delete_if { |h, _| h == "b" }
    assert_equal %w[c], empty_col.headers
  end

  def test_file_io_pos_and_strict_mode_types
    assert_equal false, CSV.new("").eof?
    single = CSV.new("a,b\n")
    assert_equal ["a", "b"], single.shift
    assert_equal true, single.eof?
    assert_raise(TypeError) { CSV.generate(123) { |c| c << [1] } }

    # Non-seekable pipe IO
    r, w = IO.pipe
    w.write "a,b\nc,d\n"
    w.close
    assert_equal [["a", "b"], ["c", "d"]], CSV.new(r).read
    r.close

    utf8_csv = CSV.new("あ,b\nc,d\n")
    assert_equal ["あ", "b"], utf8_csv.shift
    assert_equal 6, utf8_csv.pos
    assert utf8_csv.inspect.include?("encoding:UTF-8")

    sio = StringIO.new(+"a,b\n")
    CSV.open(sio) { |csv| assert_equal [["a", "b"]], csv.read }
    assert_equal false, sio.closed?
    assert_raise(ArgumentError) { CSV.open(StringIO.new("a,b\n"), bogus_opt: 1) {} }

    sio.rewind
    rw = CSV.new(sio)
    assert_equal ["a", "b"], rw.shift
    rw << ["c", "d"]
    rw.rewind
    assert_equal [["a", "b"], ["c", "d"]], rw.read

    Tempfile.create(["zruby_csv", ".csv"]) do |f|
      path = f.path
      f.close

      CSV.open path, "w" do |csv|
        csv.sync = nil
        assert_equal "\n", csv.row_sep
        assert csv.inspect.include?("io_type:File")
        csv << ["name", "val"]
        csv << ["x", "10"]
        csv << ["y", "20"]
      end

      assert_raise(ArgumentError) { CSV.open(path, "r", bogus_opt: 1) {} }
      assert_equal [["name", "val"], ["x", "10"], ["y", "20"]], CSV.read(path)
      assert_equal [["name", "val"], ["x", 10], ["y", 20]], CSV.table(path, headers: false)
      CSV.open(path, File::RDONLY) { |csv| assert_equal ["name", "val"], csv.shift }
      collected = []
      CSV.foreach(path, File::RDONLY, headers: true, converters: :integer) { |r| collected << r.to_h }
      assert_equal [{"name" => "x", "val" => 10}, {"name" => "y", "val" => 20}], collected

      tbl = CSV.table(path)
      assert_equal [10, 20], tbl[:val]

      # CRLF file with first line > 1024 bytes when row_sep is inspected before shift
      long_field = "x" * 1500
      File.write path, "#{long_field},b\r\nc,d\r\n"
      CSV.open path, "r" do |csv|
        assert_equal "\r\n", csv.row_sep
        assert_equal [[long_field, "b"], ["c", "d"]], csv.read
      end
    end
  end

  def test_filter_and_kernel_csv
    out = +""
    CSV.filter "a,1\nb,2\n", out, converters: :integer do |row|
      row[1] = row[1] * 10
    end
    assert_equal "a,10\nb,20\n", out

    hdr_out = +""
    CSV.filter("a,b\n1,2\n", hdr_out, headers: true, write_headers: true, return_headers: true) {}
    assert_equal "a,b\na,b\n1,2\n", hdr_out

    buf = +""
    CSV(buf) { |csv| csv << ["k", "v"] }
    assert_equal "k,v\n", buf
  end

  def test_pathname_and_path_like_open
    Tempfile.create(["zruby_csv_pn", ".csv"]) do |f|
      f.write "name,val\nx,10\ny,20\n"
      f.close

      pn = Pathname.new(f.path)
      assert_equal [["name", "val"], ["x", "10"], ["y", "20"]], CSV.read(pn)
      assert_equal [10, 20], CSV.table(pn)[:val]
      rows = []
      CSV.foreach(pn, headers: true, converters: :integer) { |r| rows << r.to_h }
      assert_equal [{"name" => "x", "val" => 10}, {"name" => "y", "val" => 20}], rows
      CSV.open(pn, "r") { |csv| assert_equal ["name", "val"], csv.shift }

      path_like = Object.new
      target_path = f.path
      path_like.define_singleton_method(:to_path) { target_path }
      path_like.define_singleton_method(:read) { raise "should open via to_path, not read" }
      assert_equal [["name", "val"], ["x", "10"], ["y", "20"]], CSV.read(path_like)
    end
  end

  def test_encoding_options_and_csv_encoding
    c_bin = CSV.new("a,b\n", encoding: "ASCII-8BIT")
    assert_equal Encoding::BINARY, c_bin.encoding
    assert_equal [Encoding::BINARY, Encoding::BINARY], c_bin.shift.map(&:encoding)

    c_enc_obj = CSV.new("a,b\n", encoding: Encoding::BINARY)
    assert_equal Encoding::BINARY, c_enc_obj.encoding

    c_pair = CSV.new("a,b\n", encoding: "ASCII-8BIT:UTF-8")
    assert_equal Encoding::UTF_8, c_pair.encoding

    c_ext_int = CSV.new("a,b\n", external_encoding: "ASCII-8BIT", internal_encoding: "UTF-8")
    assert_equal Encoding::UTF_8, c_ext_int.encoding
    assert_equal Encoding::BINARY, CSV.new(Object.new, internal_encoding: "ASCII-8BIT").encoding

    gen_bin = CSV.generate(encoding: "ASCII-8BIT") { |c| c << ["a", "b"] }
    assert_equal "a,b\n", gen_bin
    assert_equal Encoding::BINARY, gen_bin.encoding

    gen_buf = +""
    CSV.generate(gen_buf, encoding: "ASCII-8BIT") { |c| c << ["a", "b"] }
    assert_equal Encoding::BINARY, gen_buf.encoding

    line_bin = CSV.generate_line(["a", "b"], encoding: "ASCII-8BIT")
    assert_equal Encoding::BINARY, line_bin.encoding

    bin_field = +"a"
    bin_field.force_encoding "ASCII-8BIT"
    assert_equal Encoding::BINARY, CSV.generate_line([bin_field, "b"]).encoding

    # CSV#encoding prefers @io.internal_encoding over @io.external_encoding
    io_both = Object.new
    io_both.define_singleton_method(:internal_encoding) { Encoding::UTF_8 }
    io_both.define_singleton_method(:external_encoding) { Encoding::BINARY }
    assert_equal Encoding::UTF_8, CSV.new(io_both).encoding

    io_ext = Object.new
    io_ext.define_singleton_method(:internal_encoding) { nil }
    io_ext.define_singleton_method(:external_encoding) { Encoding::BINARY }
    assert_equal Encoding::BINARY, CSV.new(io_ext).encoding
  end

  def test_strip_validation_and_multibyte_delimiters
    err = assert_raise(ArgumentError) { CSV.new "", strip: "" }
    assert_equal ":strip must not be an empty String", err.message

    assert_raise(ArgumentError) { CSV.new "", strip: "ab" }
    [" ", "  ", ", ", "\t", "\v", "\f", " \t"].each do |sep|
      assert_raise(ArgumentError) { CSV.new "", strip: true, col_sep: sep }
    end
    assert_raise(ArgumentError) { CSV.new "", strip: "_", col_sep: ",_" }

    assert_equal [["a", "b"]], CSV.parse("\va\v,\fb\f\n", strip: true)
    assert_equal [["a\0", "b"]], CSV.parse(" a\0 , b \n", strip: true)
    assert_equal [["あ", "い、う"]], CSV.parse("　あ　、　§い、う§　\n", col_sep: "、", quote_char: "§", strip: "　")
    assert_equal [['"a"b', "c"]], CSV.parse(' "a" b , c ', strip: true, liberal_parsing: true)
  end

  def test_skip_lines_match_only_and_field_size_before_substitution
    matcher = Object.new
    matcher.define_singleton_method(:match) { |line| line.start_with? "#" }
    assert_equal [["a", "b"]], CSV.parse("#comment\na,b\n", skip_lines: matcher)

    # String skip_lines uses literal substring match, not Regexp
    assert_equal "^#", CSV.new("", skip_lines: "^#").skip_lines
    assert_equal [["#comment"], ["a", "b"]], CSV.parse("#comment\na,b\n", skip_lines: "^#")
    assert_equal [["a", "b"]], CSV.parse("[header]\na,b\n", skip_lines: "[")
    assert_equal [], CSV.parse("a,b\n", skip_lines: "")

    assert_equal [["12345"]], CSV.parse('""', empty_value: "12345", max_field_size: 2)
    assert_equal [["12345", "12345"]], CSV.parse(",", nil_value: "12345", max_field_size: 2)
    assert_raise(CSV::MalformedCSVError) { CSV.parse '"123"', max_field_size: 2 }
    assert_raise(CSV::MalformedCSVError) { CSV.parse "  abc  ", strip: true, field_size_limit: 3 }
  end

  def test_converters_header_converters_and_write_converters
    # convert / header_convert return internal array
    csv = CSV.new("")
    c1 = csv.convert(:integer)
    c2 = csv.convert(:float)
    assert_same c1, c2
    assert_equal 2, c1.length

    hc1 = csv.header_convert(:downcase)
    hc2 = csv.header_convert(:symbol)
    assert_same hc1, hc2
    assert_equal 2, hc1.length

    # convert_headers stops when value becomes non-String
    seen_hdr = []
    tbl = CSV.parse("A,B\n1,2\n", headers: true, header_converters: [:symbol, ->(h) {
      seen_hdr << h
      h.to_s.upcase
    }])
    assert_equal %i[a b], tbl.headers
    assert_equal [], seen_hdr

    # write_converters run AFTER write_nil_value / write_empty_value and pass FieldInfo for arity != 1
    log = []
    out = CSV.generate_line([nil, "", "X"],
      write_nil_value: "NIL",
      write_empty_value: "EMP",
      write_converters: ->(f, info) {
        log << [f, info.index, info.line, info.header, info.quoted?]
        f.downcase
      })
    assert_equal "nil,emp,x\n", out
    assert_equal [["NIL", 0, 1, nil, false], ["EMP", 1, 1, nil, false], ["X", 2, 1, nil, false]], log

    # auto-written headers skip write_converters; data row starts at line 2
    hdr_log = []
    hdr_out = CSV.generate(headers: %w[H1 H2], write_headers: true, write_converters: ->(f, info) {
      hdr_log << [f, info.line]
      f.downcase
    }) { |c| c << %w[A B] }
    assert_equal "H1,H2\na,b\n", hdr_out
    assert_equal [["A", 2], ["B", 2]], hdr_log

    # write_converters stop chain when converter returns non-String
    assert_equal "123\n", CSV.generate_line(["a"], write_converters: [->(_) { 123 }, ->(v) { "#{v}!" }])

    # write_nil_value: "" does NOT fall through into write_empty_value
    assert_equal "\"\",EMP\n", CSV.generate_line([nil, ""], write_nil_value: "", write_empty_value: "EMP")
    assert_equal ",EMP\n", CSV.generate_line([nil, ""], write_nil_value: "", write_empty_value: "EMP", quote_empty: false)
    assert_equal "\"\",\"EMP\"\n", CSV.generate_line([nil, ""], write_nil_value: "", write_empty_value: "EMP", force_quotes: true)
  end

  def test_row_table_parity_and_strict_mode_duck_types
    # Row#fetch KeyError message matches CRuby (unquoted header)
    row = CSV::Row.new(["a", "b", "a"], [1, 2, 3])
    err = assert_raise(KeyError) { row.fetch "z" }
    assert_equal "key not found: z", err.message
    err_sym = assert_raise(KeyError) { row.fetch :z }
    assert_equal "key not found: z", err_sym.message

    # Row#to_h with block yields every entry including duplicate headers
    yielded = []
    mapped = row.to_h do |k, v|
      yielded << [k, v]
      ["#{k}_#{yielded.size}", v]
    end
    assert_equal [["a", 1], ["b", 2], ["a", 1]], yielded
    assert_equal({"a_1" => 1, "b_2" => 2, "a_3" => 1}, mapped)
    assert_raise(TypeError) { row.to_h { 123 } }
    assert_raise(ArgumentError) { row.to_h { [:only_one] } }

    # Table#length always returns @table.length; headers: false -> []
    t2 = CSV::Table.new([CSV::Row.new(["a", "b", "c"], [1, 2, 3]), CSV::Row.new(["a", "b", "c"], [4, 5, 6])])
    assert_equal 2, t2.length
    assert_equal 2, t2.by_col.length
    assert_equal 2, t2.by_col.size
    assert_equal 2, t2.by_row.length
    assert_equal 0, CSV::Table.new([], headers: true).by_col.length
    assert_equal [], CSV::Table.new([], headers: false).headers

    # Table#to_csv(limit:) and Table#inspect(limit: 5)
    t_many = CSV::Table.new((1..7).map { |i| CSV::Row.new(["a"], [i]) })
    assert_equal "a\n1\n2\n", t_many.to_csv(limit: 2)
    assert_equal "1\n2\n", t_many.to_csv(write_headers: false, limit: 2)
    assert_equal "a\n", t_many.to_csv(limit: 0)
    assert_equal "a\n1\n2\n3\n4\n5\n6\n", t_many.to_csv(limit: -2)
    assert_equal "a\n", t_many.to_csv(limit: -100)
    assert_equal "#<CSV::Table mode:col_or_row row_count:8>\na\n1\n2\n3\n4\n5\n", t_many.inspect

    # Strict-mode duck-typed inputs without checkdecl failure
    custom_row = Object.new
    custom_row.define_singleton_method(:to_a) { [1, 2] }
    buf = +""
    CSV.new(buf) << custom_row
    assert_equal "1,2\n", buf

    duck_rows = Object.new
    duck_rows.define_singleton_method(:first) { nil }
    duck_rows.define_singleton_method(:values_at) { |*_| :custom_vals }
    duck_rows.define_singleton_method(:==) { |_| :custom_eq }
    duck_rows.define_singleton_method(:empty?) { :custom_empty }
    duck_rows.define_singleton_method(:length) { :custom_len }
    duck_tbl = CSV::Table.new(duck_rows).by_row!
    assert_equal :custom_vals, duck_tbl.values_at(0)
    assert_equal :custom_eq, duck_tbl == []
    assert_equal :custom_empty, duck_tbl.empty?
    assert_equal :custom_len, duck_tbl.length
  end

  def test_streaming_pipe_and_incremental_pos
    # Open IO.pipe: shift returns complete records immediately without waiting for writer EOF,
    # and passes an explicit "\n" separator to gets (never relying on global $/)
    r, w = IO.pipe
    w.sync = true
    gets_args = []
    spy_io = Object.new
    spy_io.define_singleton_method :gets do |*args|
      gets_args << args
      r.gets(*args)
    end
    begin
      csv = CSV.new(spy_io)
      w.write "a,b\n"
      assert_equal ["a", "b"], csv.shift
      assert_equal [["\n"]], gets_args
      assert_equal false, csv.eof?

      w.write "\"c\nd\",e\n"
      assert_equal ["c\nd", "e"], csv.shift
      assert_equal false, csv.eof?

      w.close
      assert_nil csv.shift
      assert_equal true, csv.eof?
    ensure
      r.close
    end

    # detect_row_sep respects pos= on String-backed CSV
    c_sep = CSV.new("a,b\nc,d\r\n")
    c_sep.pos = 4
    assert_equal "\r\n", c_sep.row_sep

    # CR-only File with multiple records and multiline quoted fields (read-ahead + sync_io_pos)
    Tempfile.create(["zruby_csv_cr", ".csv"]) do |f|
      path = f.path
      f.close

      File.write path, "a,b\rc,d\r"
      assert_equal [["a", "b"], ["c", "d"]], CSV.read(path)

      File.write path, "a,b\r\"c\nd\",e\r"
      assert_equal [["a", "b"], ["c\nd", "e"]], CSV.read(path)
    end

    # Tempfile.new eof? after reading final row
    tf = Tempfile.new(["zruby_csv_tf", ".csv"])
    begin
      tf.write "a,b\n"
      tf.rewind
      tf_csv = CSV.new(tf)
      assert_equal ["a", "b"], tf_csv.shift
      assert_equal true, tf_csv.eof?
    ensure
      tf.close!
    end

    # Incremental byte_pos accuracy across skip_lines, skip_blanks, UTF-8, and quoted fields
    data = "#skip\nあ,b\n\n\"c\nd\",e\n"
    c = CSV.new(data, skip_lines: /\A#/, skip_blanks: true)
    assert_equal ["あ", "b"], c.shift
    assert_equal "#skip\nあ,b\n".bytesize, c.pos
    assert_equal ["c\nd", "e"], c.shift
    assert_equal data.bytesize, c.pos
    assert_equal true, c.eof?
  end
end
