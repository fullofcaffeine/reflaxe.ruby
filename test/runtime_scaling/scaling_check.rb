# frozen_string_literal: true

# Scaling contract for the generated-code runtime. Usage:
#
#   ruby test/runtime_scaling/scaling_check.rb <compiled output directory>
#
# The check never compares against an absolute time. It runs each workload of
# src_haxe/Main.hx at a size and at ten times that size, and compares the
# growth:
#
#   objects ratio = Ruby objects allocated at the large size / at the small size
#   time ratio    = best CPU time at the large size / best at the small size
#
# Linear code gives ratios near 10. The defects this guards against gave ratios
# near 100 (each step walked or copied the whole string). The limits sit
# between, far from both.
#
# The object count is deterministic: it is the same on every run and every
# machine. It catches a walk that allocates per character (`each_char`). It
# cannot catch `b = b + x`, which allocates one object per step but copies more
# bytes each time, so the time ratio is checked too. The time is the CPU time of
# this process, not wall-clock time, so a busy machine does not change it much;
# the best of several runs removes most of what remains.

require "timeout"

OBJECT_RATIO_LIMIT = 20.0
TIME_RATIO_LIMIT = 40.0
TIME_RUNS = 5
# A safety stop only: a quadratic regression would run the large size for many
# minutes. Normal runs take well under a second per case.
CASE_TIMEOUT_SECONDS = 60

# The `for (i in 0...text.length)` loops compile to `text.each_char`
# (RubyStringLoopLowering), which is linear for every text. The `indexed` cases
# read by position in another loop shape, so each read calls the runtime
# helper. `time: false` marks the helper on text outside ASCII: Ruby finds
# character i of such a string by counting from its start in C, so the time
# grows with the square of the size. For that case the object count is the
# contract: it proves that the helper does not walk the string in Ruby code. It
# uses a smaller size because the large size would take several seconds.
CASES = [
  { name: "charAt ascii", small: 10_000, time: true },
  { name: "charCodeAt ascii", small: 10_000, time: true },
  { name: "substr ascii", small: 10_000, time: true },
  { name: "charAt wide", small: 10_000, time: true },
  { name: "charCodeAt wide", small: 10_000, time: true },
  { name: "substr wide", small: 10_000, time: true },
  { name: "charCodeAt ascii indexed", small: 10_000, time: true },
  { name: "charCodeAt wide indexed", small: 2_000, time: false },
  { name: "codes wide indexed", small: 10_000, time: true },
  { name: "StringBuf.add", small: 10_000, time: true },
  { name: "StringBuf.addChar", small: 10_000, time: true },
  { name: "StringBuf.addSub", small: 10_000, time: true },
  { name: "EReg.split", small: 10_000, time: true },
  { name: "EReg.map", small: 10_000, time: true }
].freeze

output_dir = ARGV.fetch(0) { abort "usage: scaling_check.rb <compiled output directory>" }
ARGV.clear
# run.rb loads every generated file and calls Main.main once (a smoke line).
load File.join(output_dir, "run.rb")

def measure(name, size)
  GC.start
  objects_before = GC.stat(:total_allocated_objects)
  started = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
  checksum = Main.run_case(name, size)
  elapsed = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - started
  objects = GC.stat(:total_allocated_objects) - objects_before
  raise "#{name}: checksum #{checksum} != #{size}; the workload did not run" unless checksum == size

  { objects: objects, elapsed: elapsed }
end

failures = []
CASES.each do |entry|
  name = entry[:name]
  runs = entry[:time] ? TIME_RUNS : 1
  begin
    small, large = Timeout.timeout(CASE_TIMEOUT_SECONDS) do
      [entry[:small], entry[:small] * 10].map do |size|
        samples = Array.new(runs) { measure(name, size) }
        { objects: samples.first[:objects], elapsed: samples.map { |sample| sample[:elapsed] }.min }
      end
    end
  rescue Timeout::Error
    failures << "#{name}: did not finish in #{CASE_TIMEOUT_SECONDS}s; growth is far from linear"
    next
  end

  object_ratio = large[:objects].to_f / [small[:objects], 1].max
  time_ratio = large[:elapsed] / [small[:elapsed], 1.0e-6].max
  time_note = entry[:time] ? format("x%.1f (limit %.0f)", time_ratio, TIME_RATIO_LIMIT) : format("x%.1f (not limited)", time_ratio)
  puts format("%-24s n=%d->%d  objects x%.1f (limit %.0f)  cpu time %s  [%.1f ms -> %.1f ms]",
    name, entry[:small], entry[:small] * 10, object_ratio, OBJECT_RATIO_LIMIT, time_note,
    small[:elapsed] * 1000, large[:elapsed] * 1000)

  if object_ratio > OBJECT_RATIO_LIMIT
    failures << "#{name}: allocated objects grew x#{object_ratio.round(1)} for x10 input (limit #{OBJECT_RATIO_LIMIT})"
  end
  if entry[:time] && time_ratio > TIME_RATIO_LIMIT
    failures << "#{name}: CPU time grew x#{time_ratio.round(1)} for x10 input (limit #{TIME_RATIO_LIMIT})"
  end
end

unless failures.empty?
  warn "[runtime-scaling] FAILED"
  failures.each { |failure| warn "  - #{failure}" }
  exit 1
end
puts "[runtime-scaling] all cases grow linearly"
