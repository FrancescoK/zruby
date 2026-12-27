# frozen_string_literal: true

require_relative "../../helper"
require "fcntl"
require "tmpdir"

class TestProcessSpawnOptions < ZRuby::TestCase
  def in_tmpdir(&) = Dir.mktmpdir { |dir| Dir.chdir(dir, &) }

  # What the child wrote to its stdout.
  def output(*args, **options)
    r, w = IO.pipe
    Process.wait Process.spawn(*args, out: w, **options)
    w.close
    r.read
  ensure
    r.close
  end

  def assert_error(klass, message, &)
    assert_equal message, assert_raise(klass, &).message
  end

  def test_pgroup
    pgid = "ps -o pgid= -p $$"
    ours = Process.getpgrp
    assert_equal ours, output(pgid).to_i
    [false, nil, ours].each { |pgroup| assert_equal ours, output(pgid, pgroup:).to_i }
    [true, 0].each { |pgroup| refute_equal ours, output(pgid, pgroup:).to_i }
    assert_error(ArgumentError, "negative process group ID : -1") { spawn("true", pgroup: -1) }
    assert_raise(TypeError) { spawn("true", pgroup: :true) }
    assert_raise(RangeError) { spawn("true", pgroup: 2**40) }
    assert_error(Errno::EPERM, "Operation not permitted - setpgid") { spawn("true", pgroup: 99_999_999) }
  end

  def test_umask
    before = File.umask
    assert_equal "0077\n", output("umask;", umask: 0o77)
    assert_equal before, File.umask
    assert_raise(TypeError) { spawn("true", umask: nil) }
  end

  def test_limits
    assert_equal "99\n99\n", output("ulimit -Sn; ulimit -Hn", rlimit_nofile: 99)
    assert_equal "98\n99\n", output("ulimit -Sn; ulimit -Hn", rlimit_nofile: [98, 99])
    # Lower than the descriptors that get redirected.
    assert_equal "hi\n", output("echo hi", rlimit_nofile: 8)
    assert_error(ArgumentError, "wrong exec rlimit option") { spawn("true", rlimit_core: [1, 2, 3]) }
    assert_error(ArgumentError, "wrong exec option symbol: rlimit_nope") { spawn("true", rlimit_nope: 1) }
  end

  def test_chdir
    in_tmpdir do |dir|
      assert_equal "/\n", output("pwd", chdir: "/")
      assert_error(Errno::ENOENT, "No such file or directory - nope") { spawn("true", chdir: "nope") }
      # Found from the new directory, as it is by the child.
      Dir.mkdir("sub")
      File.write("sub/script", "#!/bin/sh\necho ran\n", perm: 0o755)
      assert_equal "ran\n", output("./script", chdir: "sub")
    end
  end

  def test_higher_descriptors
    in_tmpdir do
      File.write("a", "A")
      File.write("b", "B")
      assert_equal "A", output("cat <&9", 9 => "a")
      assert_equal "A", output("cat <&8; cat <&9", [8, 9] => "a")
      assert_equal "A", output("cat <&8", 9 => "a", 8 => [:child, 9])
      File.open("a") do |a|
        File.open("b") do |b|
          # `&10` and up isn't portable, but the first descriptors of a small program are lower.
          assert_equal "BA", output(["/bin/sh", "sh"], "-c", "cat /dev/fd/#{a.fileno}; cat /dev/fd/#{b.fileno}", a => b, b => a)
          assert_equal "open\n", output("[ -e /dev/fd/#{a.fileno} ] && echo open", a => a)
        end
      end
      output("echo out >&9", 9 => ["c", "w"])
      assert_equal "out\n", File.read("c")
    end
  end

  def test_close
    assert_equal "b\n", output("echo a >&2; echo b", err: :close)
    assert_error(Errno::EBADF, "Bad file descriptor - close") { spawn("true", 200 => :close) }
  end

  def test_close_others
    File.open(__FILE__) do |f|
      f.close_on_exec = false
      check = "[ -e /dev/fd/#{f.fileno} ] && echo open || echo closed"
      assert_equal "open\n", output(check)
      assert_equal "open\n", output(check, close_others: false)
      assert_equal "closed\n", output(check, close_others: true)
      assert_equal "open\n", output(check, f => f, close_others: true)
      refute f.close_on_exec?
    end
  end

  def test_nonblocking
    r, w = IO.pipe
    nonblocking = -> { w.fcntl(Fcntl::F_GETFL) & File::NONBLOCK != 0 }
    before = nonblocking.call
    Process.wait spawn("true", 9 => w)
    assert_equal before, nonblocking.call
    Process.wait spawn("true", out: w)
    refute nonblocking.call
  ensure
    r.close
    w.close
  end

  def test_out_of_descriptors
    pid = fork do
      Process.setrlimit(:NOFILE, 40)
      files = []
      begin
        loop { files << File.open(__FILE__) }
      rescue Errno::EMFILE
      end
      # Room for the pipe that the child reports to, and those are the numbers it needs.
      files.pop(2).each(&:close)
      free = (3..39).select { |fd| (IO.for_fd(fd, autoclose: false); false) rescue true }
      begin
        spawn("true", free[0] => 1, free[1] => 1)
      rescue Errno::EMFILE
        exit! 3
      end
      exit! 4
    end
    Process.wait pid
    assert_equal 3, $?.exitstatus
  end

  def test_redirect_errors
    assert_error(ArgumentError, "fd 1 specified twice") { spawn("true", out: :err, 1 => 2) }
    assert_error(ArgumentError, "cyclic child fd redirection from 9") { spawn("true", 8 => [:child, 9], 9 => [:child, 8]) }
    assert_error(ArgumentError, "child fd 1 is not redirected") { spawn("true", err: [:child, :out]) }
    assert_error(ArgumentError, "wrong exec redirect symbol: nope") { spawn("true", out: :nope) }
    assert_error(ArgumentError, "wrong exec redirect action") { spawn("true", out: nil) }
    assert_error(ArgumentError, "negative file descriptor") { spawn("true", -1 => 1) }
    # Whichever numbers the descriptors used to start the child get.
    unused = (3..60).reject { |fd| File.exist?("/dev/fd/#{fd}") }
    unused.each do |fd|
      assert_error(Errno::EBADF, "Bad file descriptor - dup2") { spawn("true", 200 => fd) }
      assert_error(Errno::EBADF, "Bad file descriptor - dup2") { spawn("true", 200 => 1, 201 => fd) }
      assert_error(Errno::EBADF, "Bad file descriptor - close") { spawn("true", 200 => 1, fd => :close) }
    end
    assert_error(Errno::ENOENT, "No such file or directory - nope/a") { spawn("true", out: "nope/a") }
  end

  def test_other_errors
    assert_error(ArgumentError, "expected true or false as close_others: 1") { spawn("true", close_others: 1) }
    assert_error(ArgumentError, "expected true or false as unsetenv_others: 1") { spawn("true", unsetenv_others: 1) }
    assert_error(ArgumentError, "wrong exec option symbol: nope") { spawn("true", nope: 1) }
    assert_error(ArgumentError, "wrong exec option: String") { spawn("true", "chdir" => "/") }
    assert_error(ArgumentError, "exception option is not allowed") { spawn("true", exception: true) }
    ["a\0b", ["true", "a\0b"]].each do |args|
      assert_error(ArgumentError, "string contains null byte") { spawn(*args) }
    end
    [[], [{}], [{}, {}]].each { |args| assert_raise(ArgumentError) { spawn(*args) } }
  end

  def test_programs_that_do_not_start
    in_tmpdir do |dir|
      File.write("script", "echo ran $1\n", perm: 0o644)
      assert_error(Errno::ENOENT, "No such file or directory - nonesuch") { spawn("nonesuch with arguments") }
      assert_equal 127, $?.exitstatus
      assert $?.pid > 0
      assert_error(Errno::EACCES, "Permission denied - ./script") { spawn("./script") }
      assert_error(Errno::EACCES, "Permission denied - #{dir}") { spawn(dir) }
      assert_error(Errno::ENOENT, "No such file or directory - script") { spawn({ "PATH" => dir }, "script") }
      assert_nil system("nonesuch")
      assert_equal 127, $?.exitstatus
      assert_raise(Errno::ENOENT) { `nonesuch` }
      assert_raise(Errno::ENOENT) { IO.popen("nonesuch") }
    end
  end

  def test_path_in_env
    in_tmpdir do |dir|
      # Without a `#!`, so the shell runs it.
      File.write("zruby-script", "echo ran $0 $1\n", perm: 0o755)
      env = { "PATH" => "#{dir}:/bin" }
      assert_equal "ran #{dir}/zruby-script a\n", output(env, "zruby-script a")
      assert_equal "ran #{dir}/zruby-script a\n", output(env, "zruby-script", "a")
      assert_raise(Errno::ENOENT) { spawn({ "PATH" => "/bin" }, "zruby-script") }
      # `popen` only looks in the `PATH` of an env that is part of the command.
      assert_equal "ran #{dir}/zruby-script\n", IO.popen([env, "zruby-script"], &:read)
      assert_raise(Errno::ENOENT) { IO.popen(env, "zruby-script") } unless ENV.fetch("PATH", ".").split(":", -1).intersect?(["", "."])
    end
  end

  def test_signals
    old = trap("USR1", "IGNORE")
    assert_equal "alive\n", output("kill -USR1 $$; echo alive")
    trap("USR1") { flunk }
    assert_equal "", output("kill -USR1 $$; echo alive")
    assert_equal Signal.list["USR1"], $?.termsig
  ensure
    trap("USR1", old || "DEFAULT")
  end

  def test_popen
    assert_equal "0077\n", IO.popen("umask;", umask: 0o77, &:read)
    refute_equal Process.getpgrp, IO.popen("ps -o pgid= -p $$", pgroup: true, &:read).to_i
    assert_equal "a\n", IO.popen("echo a >&2", err: [:child, :out], &:read)
    assert_equal "b\n", IO.popen("echo a >&2; echo b", err: :close, &:read)
    assert_error(ArgumentError, "fd 1 specified twice") { IO.popen("true", out: File::NULL) }
  end

  def in_child
    r, w = IO.pipe
    pid = fork do
      $stdout.reopen(w)
      begin
        yield
      rescue SystemCallError => e
        puts e.message
      end
      $stdout.flush
      exit! 0
    end
    w.close
    r.read
  ensure
    r.close
    Process.wait pid
  end

  def test_exec
    in_tmpdir do
      File.write("a", "A")
      assert_equal "A", in_child { exec("cat <&9", 9 => "a") }
      assert_equal "0077\n", in_child { exec("umask;", umask: 0o77) }
      assert_equal "leader\n", in_child { exec("test `ps -o pgid= -p $$` = $$ && echo leader", pgroup: true) }
      assert_equal "No such file or directory - nonesuch\n", in_child { exec("nonesuch") }
      assert_equal "No such file or directory - nope\n", in_child { exec("nonesuch", chdir: "nope") }
      # What the options did stays done.
      assert_equal "", in_child { exec("nonesuch", out: "b") }
      assert_equal "No such file or directory - nonesuch\n", File.read("b")
    end
  end
end
