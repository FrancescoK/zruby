# Find `fails` tags in spec/tags whose examples pass now.
#
# `zig build spec-ci` skips every tagged example, so nothing there notices when one
# starts passing. This runs the spec files that have `fails` tags, tagged examples
# included, and exits 1 if any of those pass. The rest of the file runs too because an
# earlier example can be what makes a later one fail.
#
# A tag with a comment, `fails(reason):`, is left alone. Use one for an example that
# passes but can't run in CI, because it's flaky, say, or fails on one platform only.
#
#   ruby tool/stale_tags/main.rb [options] [spec files or directories]
#
#   --zruby=PATH   The zruby to test (default zig-out/bin/zruby).
#   --delete       Delete the stale tags instead of failing.
#   --timeout=N    Seconds each spec file gets (default 30).
#   -jN            Spec files to run at once (default: number of CPUs).
#
# Tagged examples are the ones that hang and crash, so each spec file gets a process
# of its own. One that doesn't finish has no stale tags as far as this can tell.

require "etc"
require "optparse"
require "tempfile"

ROOT = File.expand_path("../..", __dir__)
Dir.chdir(ROOT)

zruby = "zig-out/bin/zruby"
delete = false
timeout = 30
jobs = Etc.nprocessors
OptionParser.new do |o|
  o.on("--zruby=PATH") { |v| zruby = v }
  o.on("--delete") { delete = true }
  o.on("--timeout=N", Integer) { |v| timeout = v }
  o.on("-jN", Integer) { |v| jobs = v }
end.parse!

# The other tags that mspec-ci skips, plus :ci_xtags from spec/zruby.mspec.
SKIPPED_TAGS = %w[critical unstable incomplete unsupported incompatible]

FAILS = /\Afails:(.*)\z/

def tags_file spec
  spec.sub("spec/ruby/", "spec/tags/").sub(/_spec\.rb\z/, "_tags.txt")
end

def run_spec zruby, spec, timeout
  Tempfile.create("stale_tags") do |out|
    env = { "ZRUBY_RELAXED" => "1", "RUBY_FLAGS" => "run" }
    # A process group of its own, so a timeout also takes the spec's children with it
    # and a spec that signals its group can't reach this process.
    pid = Process.spawn(env, zruby, "run", "-Ispec/mspec/lib", "spec/mspec/bin/mspec-run",
      "-B", "spec/stale_tags.mspec", *SKIPPED_TAGS.flat_map { |tag| ["-G", tag] }, spec,
      in: File::NULL, out: out.path, err: File::NULL, pgroup: true)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until Process.wait(pid, Process::WNOHANG)
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        Process.kill(:KILL, -pid)
        Process.wait(pid)
        break
      end
      sleep 0.02
    end
    lines = File.binread(out.path).force_encoding("UTF-8").scrub.lines(chomp: true)
    next unless lines.include?("FINISHED")
    lines.filter_map { |line| line.delete_prefix("STALE ") if line.start_with?("STALE ") }
  end
end

excluded = File.readlines("spec/excluded_specs.txt", chomp: true).map { |line| line.split("\t", 2).last }
paths = ARGV.empty? ? ["spec/ruby"] : ARGV.map { |path| path.delete_prefix("#{ROOT}/") }
specs = paths.flat_map { |path| File.directory?(path) ? Dir["#{path}/**/*_spec.rb"].sort : [path] }
specs = (specs - excluded).select do |spec|
  File.exist?(tags_file(spec)) && File.foreach(tags_file(spec), chomp: true).any?(FAILS)
end
abort "No specs with `fails` tags in #{paths.join(" ")}" if specs.empty?

queue = Queue.new
specs.each { |spec| queue << spec }
queue.close
results = {}
Array.new(jobs) do
  Thread.new do
    while (spec = queue.pop)
      results[spec] = run_spec(zruby, spec, timeout)
    end
  end
end.each(&:join)

unfinished, finished = specs.partition { |spec| results[spec].nil? }
abort "No spec file ran to the end, so something is wrong with #{zruby} or mspec" if finished.empty?
unless unfinished.empty?
  puts "#{unfinished.size} of #{specs.size} spec files crashed or timed out:"
  unfinished.each { |spec| puts "  #{spec}" }
end

stale = finished.to_h { |spec| [tags_file(spec), results[spec]] }.reject { |_, tags| tags.empty? }
count = stale.sum { |_, tags| tags.size }
if stale.empty?
  puts "No stale tags in #{specs.size} spec files"
  exit
end

if delete
  stale.each do |file, tags|
    kept = File.readlines(file).reject { |line| tags.include?(line.chomp[FAILS, 1]) }
    kept.empty? ? File.delete(file) : File.write(file, kept.join)
  end
  puts "Deleted #{count} stale tags from #{stale.size} files"
else
  puts "#{count} examples tagged `fails` pass now:"
  stale.each do |file, tags|
    puts "  #{file}"
    tags.each { |tag| puts "    #{tag}" }
  end
  puts "Delete their tags with `zig build spec-stale -- --delete`"
  exit 1
end
