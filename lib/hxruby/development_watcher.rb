# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require "set"
require "shellwords"

module HXRuby
  # Coordinates change-aware Haxe rebuilds for RailsHx development tasks.
  #
  # One-shot, CI, and production compiles remain direct `haxe build.hxml`
  # invocations. This watcher owns only the long-running developer loop: it
  # discovers checked HXML/classpath inputs, snapshots relevant files, debounces
  # edit bursts, and rebuilds each affected target at most once per burst.
  # How a target compiles is the caller's business: the Rake tasks compile each
  # target through its own `HXRuby::CompileServer`. A compile
  # callback may return an object with `label` (for example `server` or
  # `direct: <reason>`), which the rebuild line then shows.
  #
  # The targets of one build or edit compile side by side, each in a thread.
  # The main thread reports them one at a time, in the order in which they
  # end. So that their output does not mix, a callback can return its output:
  # an object with `print_output(out, err)`, `success?` and `status`, such as
  # `HXRuby::CompileServer::Result`. A callback can also raise to report a
  # failure.
  #
  # Which targets an edit affects. A generated app's server and client builds
  # share the `src` classpath, so classpaths alone would rebuild both for every
  # edit. A target with a `dependency_dump` directory compiles with
  # `dependency_dump_args`, so Haxe writes the files that the compile read
  # (`-D dump-dependencies`), and the watcher rebuilds it only when:
  # - an added file is under its paths (a new module can be found by
  #   `--macro include(...)`, or can hide another one);
  # - a changed or removed file is not a `.hx` module (a macro can read an
  #   `.hxml`, `.json` or template file without Haxe recording it);
  # - a changed or removed `.hx` file is in its dependency set;
  # - it has no dependency set yet, or its last compile failed;
  # - it has a `trusted_root` (a target compiled through a compile server) and
  #   a changed `.hx` file is outside that root. A warm server compile lists
  #   only the macro modules that it ran, so its dump can miss a macro module
  #   of the compiler or of a library; the server restarts for those anyway.
  # The dependency set is the union of the dumps of the target's compiles in
  # one session, so a warm dump never makes it smaller. The Node todoapp
  # watcher (`scripts/rails/lib/watch-targets.js`) uses the same rule.
  class DevelopmentWatcher
    class Error < StandardError; end

    Target = Struct.new(:name, :hxml, :paths, :compile, :dependency_dump, :trusted_root, keyword_init: true)

    WATCHED_EXTENSIONS = %w[.hx .hhx .hxml .json].freeze
    IGNORED_DIRECTORIES = %w[.git .generated build log node_modules tmp].freeze
    # One poll is a `stat` walk of the watched roots (about 10 ms for the
    # repository todoapp's roots on the reference machine). A rebuild starts on
    # the first poll that sees no new change after the debounce, so an edit burst
    # must be quiet for one whole interval, and a single save starts its rebuild
    # 50-150 ms after the write. The earlier 0.2 s / 0.1 s pair waited 200-400 ms.
    # A burst that outlasts the window costs one extra rebuild, never a stale one.
    DEFAULT_INTERVAL = 0.1
    DEFAULT_DEBOUNCE = 0.05

    class << self
      # Builds one validated watch target from its real Haxe build contract.
      # `dependency_dump` is the directory that the target's compile callback
      # passes to `dependency_dump_args`; without it every change under the
      # target's paths rebuilds it. `trusted_root` marks a served target.
      def target(name:, hxml:, compile:, root: Dir.pwd, extra_paths: [], environment: ENV.to_h, dependency_dump: nil, trusted_root: nil)
        project_root = File.expand_path(root)
        build_file = File.expand_path(hxml, project_root)
        raise Error, "Haxe build file does not exist: #{relative_label(build_file, project_root)}" unless File.file?(build_file)
        raise Error, "watch target #{name.inspect} needs a compile callback" unless compile.respond_to?(:call)

        paths = discover_build_inputs(build_file, root: project_root, environment: environment)
        paths.concat(Array(extra_paths).map { |path| File.expand_path(path, project_root) })
        Target.new(
          name: name.to_sym, hxml: build_file, paths: paths.uniq.sort.freeze, compile: compile,
          dependency_dump: dependency_dump && File.expand_path(dependency_dump, project_root),
          trusted_root: trusted_root && File.expand_path(trusted_root, project_root)
        ).freeze
      end

      # The Haxe arguments that make a compile write the files it read into
      # `<dir>/<context>/dependencies.dump`, one file for the target platform
      # and one for the macro context. The define changes no output.
      def dependency_dump_args(dir)
        ["-D", "dump-dependencies", "-D", "dump_path=#{dir}"]
      end

      # Empties `dir` before a compile, so that a failed compile leaves no
      # dump. Haxe creates only the last directory of `dump_path`, and fails
      # the compile when it cannot, so the directory must exist.
      def reset_dependency_dump(dir)
        FileUtils.rm_rf(dir)
        FileUtils.mkdir_p(dir)
      end

      # The files named in the dumps under `dir`: each module line is
      # `<file>:` and each dependency line is a tab and `<file>`. Returns a Set
      # of absolute paths, or nil when `dir` holds no dump.
      def read_dependency_dump(dir, root: Dir.pwd)
        dumps = Dir.glob(File.join(dir, "*", "dependencies.dump"))
        return nil if dumps.empty?

        dumps.each_with_object(Set.new) do |dump, files|
          File.foreach(dump, chomp: true) do |line|
            file = line.start_with?("\t") ? line[1..] : line.delete_suffix(":")
            files << File.expand_path(file, root) unless file.strip.empty?
          end
        end
      rescue SystemCallError
        nil
      end

      # Returns HXML files, classpaths, packages that `--macro include("...")`
      # compiles, and local Haxe resolver configuration.
      def discover_build_inputs(hxml, root:, environment: ENV.to_h)
        project_root = File.expand_path(root)
        queue = [File.expand_path(hxml, project_root)]
        resolver_root = File.join(project_root, "haxe_libraries")
        paths = [File.join(project_root, ".haxerc")]
        visited = {}

        until queue.empty?
          build_file = queue.shift
          next if visited[build_file]

          visited[build_file] = true
          paths << build_file
          next unless File.file?(build_file)

          tokens = hxml_tokens(File.read(build_file))
          index = 0
          while index < tokens.length
            token = tokens[index]
            if %w[-cp --class-path].include?(token)
              index += 1
              add_input_path(paths, tokens[index], project_root, environment)
            elsif (match = token.match(/\A(?:-cp|--class-path)=(.+)\z/))
              add_input_path(paths, match[1], project_root, environment)
            elsif token == "--macro"
              index += 1
              paths.concat(included_package_directories(tokens[index], project_root))
            elsif %w[-lib -L].include?(token)
              index += 1
              add_library_resolver(queue, tokens[index], resolver_root)
            elsif (match = token.match(/\A(?:-lib|-L)=(.+)\z/))
              add_library_resolver(queue, match[1], resolver_root)
            elsif token.end_with?(".hxml") && !token.start_with?("-")
              included = expanded_input_path(token, project_root, environment)
              queue << included if included
            end
            index += 1
          end
        end

        paths.uniq.sort
      end

      private

      def hxml_tokens(content)
        content.each_line.flat_map do |line|
          stripped = line.strip
          next [] if stripped.empty? || stripped.start_with?("#")
          # The whole rest of a `--macro` line is one Haxe expression. Shell
          # splitting would drop its string quotes.
          next ["--macro", Regexp.last_match(1)] if stripped =~ /\A--macro[\s=]\s*(.+)\z/

          tokens = Shellwords.split(line)
          comment = tokens.index { |token| token.start_with?("#") }
          comment ? tokens.take(comment) : tokens
        rescue ArgumentError => error
          raise Error, "invalid HXML shell quoting: #{error.message}"
        end
      end

      # Haxe looks for an included package under every class path. The project
      # root is always a class path, although no `-cp` line names it, and
      # `hxruby:install` relies on that for `include("test_haxe")`. The packages
      # under the `-cp` roots are watched already, so only the root is added:
      # the package directory, not the whole Rails app. A package that does not
      # exist yet stays an explicit entry, so creating it triggers the target.
      def included_package_directories(expression, root)
        expression.scan(/\binclude\(\s*(["'])([A-Za-z_][\w.]*)\1/).map do |_quote, package|
          File.join(root, *package.split("."))
        end
      end

      def add_input_path(paths, raw_path, root, environment)
        path = expanded_input_path(raw_path, root, environment)
        paths << path if path
      end

      # Lix's scoped resolver maps `-lib foo[:version]` to
      # `haxe_libraries/foo.hxml`. Following only referenced resolvers keeps a
      # client-only library from making an unrelated server target rebuild.
      # Missing resolver files remain explicit snapshot entries, so creating a
      # checked local resolver later still triggers the target.
      def add_library_resolver(queue, raw_library, resolver_root)
        name = raw_library.to_s.split(":", 2).first
        return if name.empty? || name.include?("\0") || name.include?("/") || name.include?("\\") || name == "." || name == ".."

        queue << File.join(resolver_root, "#{name}.hxml")
      end

      def expanded_input_path(raw_path, root, environment)
        return nil if raw_path.nil? || raw_path.empty? || raw_path.start_with?("haxelib:")

        unresolved = false
        expanded = raw_path.gsub(/\$\{([A-Za-z_][A-Za-z0-9_]*)\}/) do
          value = environment[Regexp.last_match(1)]
          unresolved = true if value.nil? || value.empty?
          value.to_s
        end
        return nil if unresolved || expanded.include?("\0")

        File.expand_path(expanded, root)
      end

      def relative_label(path, root)
        Pathname.new(path).relative_path_from(Pathname.new(root)).to_s
      rescue ArgumentError
        path
      end
    end

    def initialize(targets:, interval: DEFAULT_INTERVAL, debounce: DEFAULT_DEBOUNCE, out: $stdout, err: $stderr,
      clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, sleeper: ->(seconds) { sleep(seconds) })
      @targets = Array(targets)
      raise Error, "at least one Haxe watch target is required" if @targets.empty?

      names = @targets.map(&:name)
      raise Error, "Haxe watch target names must be unique" if names.uniq.length != names.length

      @interval = positive_number(interval, "HXRUBY_WATCH_INTERVAL")
      @debounce = non_negative_number(debounce, "HXRUBY_WATCH_DEBOUNCE")
      @out = out
      @err = err
      @clock = clock
      @sleeper = sleeper
      @snapshots = {}
      @pending = {}
      @dependencies = {}
      @unknown = {}
      @deadline = nil
      @primed = false
    end

    # Starts the blocking developer loop. See prime! for `baseline`.
    def run(baseline: nil)
      prime!(baseline: baseline)
      @out.puts("[hxruby:watch] Watching #{target_names.join(', ')} inputs every #{format_seconds(@interval)}; debounce #{format_seconds(@debounce)}.")
      loop do
        @sleeper.call(next_wait)
        poll_once
      end
    rescue Interrupt
      @out.puts("\n[hxruby:watch] Stopped.")
    end

    # Establishes the baseline, then runs the initial build. The snapshot is
    # taken before the build, the same order poll_once uses for every later
    # rebuild: an edit saved while the first build runs must differ from the
    # baseline, or the watcher would never rebuild it.
    #
    # `baseline` is a file that an owning runner wrote with save_baseline before
    # it built the same targets, as `hxruby:dev` does before Rails starts. The
    # initial build is then skipped, and the first poll compares with the
    # runner's snapshot, so it finds every file that was edited, added or
    # removed since then. Without a usable file the watcher cannot know what
    # changed, so it builds every target.
    def prime!(baseline: nil)
      handed_over = baseline && read_baseline(baseline)
      if handed_over
        @snapshots = handed_over
        # The owning runner built the targets in this session; read its dumps.
        @targets.each { |target| record_dependencies(target, true) }
      else
        @out.puts("[hxruby:watch] No usable source snapshot from the runner; building every target.") if baseline
        @targets.each { |target| @snapshots[target.name] = snapshot(target.paths) }
        build
      end
      @primed = true
      self
    end

    # Builds every target once and reports each one. Raises the first failure,
    # but only after the other targets ended. `verb` is for the build line.
    def build(verb: "rebuilt")
      failure = compile_targets(@targets, verb: verb)
      raise failure if failure
    end

    # Writes the current snapshot of every target to `path` for the watcher
    # that a runner starts after it built the targets. Call it before the
    # builds. A failed write is not an error: the watcher then builds again.
    def save_baseline(path)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, JSON.generate(@targets.to_h { |target| [target.name, snapshot(target.paths)] }))
    rescue SystemCallError, JSON::JSONError, EncodingError => error
      @err.puts("[hxruby:watch] Could not save the source snapshot: #{error.message}")
    end

    # Performs one deterministic detection/debounce step. Returning attempted
    # target names makes the scheduler executable-testable without sleeps.
    def poll_once(now: @clock.call)
      raise Error, "watcher must be primed before polling" unless @primed

      changed = []
      @targets.each do |target|
        current = snapshot(target.paths)
        previous = @snapshots[target.name]
        next if current == previous

        @snapshots[target.name] = current
        merge_changes(target.name, previous, current)
        changed << target.name
      end
      unless changed.empty?
        @deadline = now + @debounce
        @out.puts("[hxruby:watch] Change detected for #{changed.join(', ')}; waiting for the edit burst to settle.")
      end

      return [] if @pending.empty? || now < @deadline

      candidates = @targets.select { |target| @pending.key?(target.name) }
      targets = candidates.select { |target| rebuild_reason(target, @pending[target.name]) }
      @pending.clear
      @deadline = nil
      skipped = candidates - targets
      unless skipped.empty?
        @out.puts("[hxruby:watch] #{skipped.map(&:name).join(', ')} #{skipped.length == 1 ? 'does' : 'do'} not read the changed files; not rebuilt.")
      end
      compile_targets(targets)
      targets.map(&:name)
    end

    # Why `target` must rebuild for `changes` (`{ added:, changed:, removed: }`,
    # each a Set of paths under the target's paths), or nil. See the class
    # comment for the rule.
    def rebuild_reason(target, changes)
      return "#{changes[:added].first} was added" unless changes[:added].empty?

      dependencies = @unknown.fetch(target.name, true) ? nil : @dependencies[target.name]
      (changes[:changed] | changes[:removed]).each do |path|
        return "#{path} is not a Haxe module" unless path.end_with?(".hx")
        return "the #{target.name} target has no dependency list" if dependencies.nil?
        return "the #{target.name} target read #{path}" if dependencies.include?(path)
        return "#{path} is outside the app sources" if target.trusted_root && !inside?(path, target.trusted_root)
      end
      nil
    end

    private

    # The snapshots that save_baseline wrote, by target name, or nil when the
    # file is missing, damaged, or lacks a target of this watcher.
    def read_baseline(path)
      saved = JSON.parse(File.read(path, encoding: Encoding::UTF_8))
      return nil unless saved.is_a?(Hash) && @targets.all? { |target| saved[target.name.to_s].is_a?(Hash) }

      @targets.to_h { |target| [target.name, saved[target.name.to_s]] }
    rescue SystemCallError, JSON::JSONError, EncodingError
      nil
    end

    # While a rebuild is pending, wake up when its debounce ends instead of
    # waiting for a whole interval.
    def next_wait
      return @interval unless @deadline

      [[@deadline - @clock.call, 0.005].max, @interval].min
    end

    # Prints one line per rebuild with the elapsed time and how it compiled:
    # `[hxruby] rebuilt the server target in 812 ms (server)` or
    # `(direct: <reason>)`. Returns the first failure in target order, or nil.
    def compile_targets(targets, verb: "rebuilt")
      finished = Queue.new
      targets.each do |target|
        @out.puts("[hxruby:watch] Building #{target.name} (#{display_path(target.hxml)})...")
        self.class.reset_dependency_dump(target.dependency_dump) if target.dependency_dump
      end
      threads = targets.map { |target| Thread.new { finished << [target, *compile_target(target)] } }
      failures = targets.to_h { |target| [target, nil] }
      targets.length.times do
        target, result, error, elapsed = finished.pop
        failures[target] = report(target, result, error, elapsed, verb)
      end
      failures.values.compact.first
    ensure
      # Ctrl-C and SIGTERM arrive in this thread. A stopped compile thread
      # stops its own Haxe process.
      threads&.each(&:kill)&.each(&:join)
    end

    # Runs in a thread, so it must not print. It returns every error, because
    # an error that ends the thread would leave `compile_targets` waiting.
    def compile_target(target)
      started = @clock.call
      result = target.compile.call
      [result, nil, @clock.call - started]
    rescue Exception => error
      [nil, error, nil]
    end

    def report(target, result, error, elapsed, verb)
      result.print_output(@out, @err) if result.respond_to?(:print_output)
      if error.nil? && result.respond_to?(:success?) && !result.success?
        error = Error.new("haxe #{display_path(target.hxml)} failed with status #{result.status}")
      end
      raise error unless error.nil? || error.is_a?(StandardError)

      record_dependencies(target, error.nil?)
      if error
        @err.puts("[hxruby:watch] #{target.name} rebuild failed: #{error.message}")
      else
        label = result.respond_to?(:label) ? result.label : "direct"
        @out.puts("[hxruby] #{verb} the #{target.name} target in #{(elapsed * 1000).round} ms (#{label})")
      end
      error
    end

    # A successful compile adds the files of its dump to the target's set. A
    # failure, or a compile without a dump, marks the set unknown, so every
    # change rebuilds the target until a later compile succeeds. The set itself
    # stays: the next dump can be a warm one that lists fewer macro modules.
    def record_dependencies(target, succeeded)
      dump = succeeded && target.dependency_dump ? self.class.read_dependency_dump(target.dependency_dump) : nil
      @unknown[target.name] = dump.nil?
      @dependencies[target.name] = (@dependencies[target.name] || Set.new) | dump if dump
    end

    def merge_changes(name, previous, current)
      changes = (@pending[name] ||= { added: Set.new, changed: Set.new, removed: Set.new })
      current.each do |path, signature|
        if !previous.key?(path)
          changes[:added] << path
        elsif previous[path] != signature
          changes[:changed] << path
        end
      end
      previous.each_key { |path| changes[:removed] << path unless current.key?(path) }
    end

    def inside?(path, directory)
      path == directory || path.start_with?(directory.end_with?(File::SEPARATOR) ? directory : directory + File::SEPARATOR)
    end

    # Every watched file with its size, modification time and inode.
    def snapshot(paths)
      entries = {}
      seen_directories = {}
      paths.each { |path| collect_snapshot(path, entries, seen_directories, explicit: true) }
      entries
    end

    def collect_snapshot(path, entries, seen_directories, explicit:)
      stat = File.stat(path)
      if stat.directory?
        real = File.realpath(path)
        return if seen_directories[real]

        seen_directories[real] = true
        Dir.children(path).sort.each do |entry|
          next if IGNORED_DIRECTORIES.include?(entry)

          collect_snapshot(File.join(path, entry), entries, seen_directories, explicit: false)
        end
      elsif explicit || WATCHED_EXTENSIONS.include?(File.extname(path))
        entries[path] = [stat.size, stat.mtime.to_i, stat.mtime.nsec, stat.ino].join(":")
      end
    rescue Errno::ENOENT, Errno::ENOTDIR
      entries[path] = "missing" if explicit
    rescue Errno::EACCES => error
      entries[path] = "unreadable:#{error.class}"
    end

    def target_names
      @targets.map(&:name)
    end

    def display_path(path)
      Pathname.new(path).relative_path_from(Pathname.new(Dir.pwd)).to_s
    rescue ArgumentError
      path
    end

    def positive_number(value, label)
      number = Float(value)
      raise Error, "#{label} must be greater than zero" unless number.positive? && number.finite?

      number
    rescue ArgumentError, TypeError
      raise Error, "#{label} must be a finite number greater than zero"
    end

    def non_negative_number(value, label)
      number = Float(value)
      raise Error, "#{label} must be zero or greater" if number.negative? || !number.finite?

      number
    rescue ArgumentError, TypeError
      raise Error, "#{label} must be a finite number zero or greater"
    end

    def format_seconds(value)
      "#{format('%.3f', value).sub(/0+\z/, '').sub(/\.\z/, '')}s"
    end
  end
end
