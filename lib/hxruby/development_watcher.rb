# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require "set"
require_relative "haxe_libraries"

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
  #
  # Which files a target watches. `BuildInputs` finds them from the HXML files,
  # and the watcher asks again after each HXML change (`current_snapshot`).
  # Haxe also searches the project root, which no HXML line names. To walk the
  # whole Rails app would be slow, so the watcher takes the packages there from
  # the dependency dumps (`follow_read_directories`).
  class DevelopmentWatcher
    class Error < StandardError; end

    # `paths` are the inputs at the start; `discover` finds them again.
    # `follow` gets the directories that the watcher adds from the dumps.
    Target = Struct.new(:name, :hxml, :paths, :compile, :dependency_dump, :trusted_root, :root, :discover, :follow, keyword_init: true)

    WATCHED_EXTENSIONS = %w[.hx .hhx .hxml .json].freeze
    IGNORED_DIRECTORIES = %w[.git .generated build log node_modules tmp].freeze
    # A package directory in the project root that the watcher may add from a
    # dump: every part is a Haxe package name, so `.haxelib` is not one, and it
    # is not a directory for dependencies or output.
    PACKAGE_NAME = /\A[A-Za-z_]\w*\z/
    NEVER_FOLLOWED = [*IGNORED_DIRECTORIES, "vendor"].freeze
    CHANGED_DURING_COMPILE = "changed during the compile"
    # Linux takes file times from a clock that is a few milliseconds behind
    # `Time.now`, so a file saved just after the start of a compile can look
    # older than it. A file too many costs one more rebuild.
    FILE_CLOCK_LAG = 0.05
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
      # `follow` is called with the package directories of the project root
      # that the target reads, each time that list changes.
      def target(name:, hxml:, compile:, root: Dir.pwd, extra_paths: [], environment: ENV.to_h, dependency_dump: nil, trusted_root: nil, follow: nil)
        project_root = File.expand_path(root)
        build_file = File.expand_path(hxml, project_root)
        raise Error, "Haxe build file does not exist: #{relative_label(build_file, project_root)}" unless File.file?(build_file)
        raise Error, "watch target #{name.inspect} needs a compile callback" unless compile.respond_to?(:call)

        extra = Array(extra_paths).map { |path| File.expand_path(path, project_root) }
        discover = -> { (discover_build_inputs(build_file, root: project_root, environment: environment) + extra).uniq.sort.freeze }
        Target.new(
          name: name.to_sym, hxml: build_file, paths: discover.call, compile: compile,
          dependency_dump: dependency_dump && File.expand_path(dependency_dump, project_root),
          trusted_root: trusted_root && File.expand_path(trusted_root, project_root),
          root: project_root, discover: discover, follow: follow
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

      # Returns HXML files, classpaths, resource files, packages that
      # `--macro include("...")` compiles, and local Haxe resolver
      # configuration. See BuildInputs.
      def discover_build_inputs(hxml, root:, environment: ENV.to_h, resources: true)
        BuildInputs.new(root: root, environment: environment, resources: resources).paths(hxml)
      end

      private

      def relative_label(path, root)
        Pathname.new(path).relative_path_from(Pathname.new(root)).to_s
      rescue ArgumentError
        path
      end
    end

    # Finds the files and directories that one HXML build names, with the rules
    # of Haxe 4.3.7 (the spellings were checked against the compiler and the lix
    # shim; test_hxml_spellings_match_haxe runs them):
    #
    # - Each line holds one option and its value. The rest of the line is the
    #   value, so a path can hold spaces, and `#` starts a comment only at the
    #   start of a line (`HaxeLibraries.hxml_lines`).
    # - `-lib=name` is accepted but does nothing, so it is not followed. All
    #   other options can have `=`.
    # - A `.hxml` name is replaced by the content of that file, except as the
    #   value of `--cmd`.
    # - `--cwd` holds for all class paths and resources of its compilation, also
    #   for those above it, and for the compilations after it. For a nested HXML
    #   file it counts only when it comes first and has no `=`.
    # - Arguments before `--each` belong to every compilation.
    class BuildInputs
      CLASSPATH_FLAGS = HaxeLibraries::CLASSPATH_FLAGS
      # Only the lix shim accepts `--lib`.
      LIBRARY_FLAGS = [*HaxeLibraries::LIBRARY_FLAGS, "--lib"].freeze
      RESOURCE_FLAGS = %w[-r -resource --resource].freeze
      DIRECTORY_FLAGS = %w[-C --cwd].freeze
      COMMAND_FLAGS = %w[-cmd --cmd].freeze
      VALUE_FLAGS = [*CLASSPATH_FLAGS, *RESOURCE_FLAGS, *DIRECTORY_FLAGS, "--macro"].freeze

      def initialize(root:, environment:, resources: true)
        @root = File.expand_path(root)
        @environment = environment
        @resources = resources
      end

      # All inputs of `hxml`, sorted. A file or directory that does not exist
      # yet is in the list too, so creating it triggers the target.
      def paths(hxml)
        @paths = [File.join(@root, ".haxerc")]
        @directory = @root
        add_compilations(read(File.expand_path(hxml, @root), []))
        @paths.uniq.sort
      end

      private

      # The arguments in `file`, with the arguments of nested HXML files and of
      # library resolver files in their place.
      def read(file, parents)
        @paths << file
        return [] if parents.include?(file) || !File.file?(file)

        parents += [file]
        values = HaxeLibraries.hxml_lines(File.read(file, encoding: Encoding::UTF_8).scrub).flatten
        arguments = []
        until values.empty?
          value = values.shift
          if LIBRARY_FLAGS.include?(value)
            resolver = library_resolver(values.shift)
            arguments.concat(read(resolver, parents)) if resolver
          elsif COMMAND_FLAGS.include?(value)
            values.shift
          elsif value.end_with?(".hxml") && !value.start_with?("-")
            nested = expand(value, @directory)
            arguments.concat(read(nested, parents)) if nested
          else
            arguments << value
            @directory = expand(values.first, @directory) || @directory if DIRECTORY_FLAGS.include?(value)
          end
        end
        arguments
      end

      # Lix's scoped resolver maps `-lib foo[:version]` to
      # `haxe_libraries/foo.hxml`. Following only referenced resolvers keeps a
      # client-only library from making an unrelated server target rebuild.
      def library_resolver(library)
        name = library.to_s.split(":", 2).first.to_s
        return if name.empty? || name.match?(%r{[\0/\\]}) || name == "." || name == ".."

        File.join(@root, HaxeLibraries::RESOLVER_DIRECTORY, "#{name}.hxml")
      end

      def add_compilations(arguments)
        directory = @root
        shared = []
        options = []
        until arguments.empty?
          flag, value = next_option(arguments)
          if flag == "--next"
            add_compilation(shared + options, directory)
            options = []
          elsif flag == "--each"
            shared += options
            options = []
          elsif DIRECTORY_FLAGS.include?(flag)
            directory = expand(value, directory) || directory
          else
            options << [flag, value]
          end
        end
        add_compilation(shared + options, directory)
      end

      def next_option(arguments)
        argument = arguments.shift
        return [argument, arguments.shift] if VALUE_FLAGS.include?(argument)

        flag, value = argument.split("=", 2)
        VALUE_FLAGS.include?(flag) ? [flag, value] : [argument, nil]
      end

      def add_compilation(options, directory)
        values = ->(flags) { options.filter_map { |flag, value| value if flags.include?(flag) } }
        classpaths = values.call(CLASSPATH_FLAGS).filter_map { |path| expand(path, directory) }
        @paths.concat(classpaths)
        values.call(["--macro"]).each { |expression| @paths.concat(included_packages(expression, directory)) }
        values.call(RESOURCE_FLAGS).each { |resource| @paths.concat(resource_files(resource, directory, classpaths)) } if @resources
      end

      # Haxe looks for an included package under every class path. The working
      # directory is always a class path, although no `-cp` line names it, and
      # `hxruby:install` relies on that for `include("test_haxe")`. The packages
      # under the `-cp` roots are watched already, so only the package directory
      # is added here, not the whole Rails app.
      def included_packages(expression, directory)
        expression.scan(/\binclude\(\s*(["'])([A-Za-z_][\w.]*)\1/).map do |_quote, package|
          File.join(directory, *package.split("."))
        end
      end

      # `file@name` or `file`. Haxe also looks for the file in the class paths.
      def resource_files(resource, directory, classpaths)
        file = resource.split("@", 2).first
        candidates = [directory, *classpaths].filter_map { |base| expand(file, base) }.uniq
        found = candidates.select { |path| File.file?(path) }
        found.empty? ? candidates.first(1) : found
      end

      # `raw_path` as an absolute path, with `${NAME}` replaced as lix does, or
      # nil when a variable is not set.
      def expand(raw_path, directory)
        return nil if raw_path.nil? || raw_path.empty? || raw_path.start_with?("haxelib:")

        unresolved = false
        expanded = raw_path.gsub(HaxeLibraries::VARIABLE) do
          value = @environment[Regexp.last_match(1)]
          unresolved = true if value.nil? || value.empty?
          value.to_s
        end
        return nil if unresolved || expanded.include?("\0")

        File.expand_path(expanded, directory)
      end
    end

    def initialize(targets:, interval: DEFAULT_INTERVAL, debounce: DEFAULT_DEBOUNCE, out: $stdout, err: $stderr,
      clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, sleeper: ->(seconds) { sleep(seconds) }, refresh: nil)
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
      # Called before each snapshot. It can write Haxe sources that come from
      # other files, such as the typed texts of the locale files.
      @refresh = refresh
      @paths = @targets.to_h { |target| [target.name, target.paths] }
      @read_directories = {}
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
      @refresh&.call
      handed_over = baseline && read_baseline(baseline)
      if handed_over
        @snapshots = handed_over
        # The owning runner built the targets in this session, after it wrote
        # the baseline; read its dumps.
        written = File.mtime(baseline)
        @targets.each { |target| record_dependencies(target, true, written) }
      else
        @out.puts("[hxruby:watch] No usable source snapshot from the runner; building every target.") if baseline
        @targets.each { |target| @snapshots[target.name] = current_snapshot(target, {}) }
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
      File.write(path, JSON.generate(@targets.to_h { |target| [target.name, current_snapshot(target, {})] }))
    rescue SystemCallError, JSON::JSONError, EncodingError => error
      @err.puts("[hxruby:watch] Could not save the source snapshot: #{error.message}")
    end

    # Performs one deterministic detection/debounce step. Returning attempted
    # target names makes the scheduler executable-testable without sleeps.
    def poll_once(now: @clock.call)
      raise Error, "watcher must be primed before polling" unless @primed

      @refresh&.call
      changed = []
      @targets.each do |target|
        current = snapshot(target)
        previous = @snapshots[target.name]
        next if current == previous

        current = current_snapshot(target, previous, current)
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
      started = Time.now
      threads = targets.map { |target| Thread.new { finished << [target, *compile_target(target)] } }
      failures = targets.to_h { |target| [target, nil] }
      targets.length.times do
        target, result, error, elapsed = finished.pop
        failures[target] = report(target, result, error, elapsed, verb, started)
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

    def report(target, result, error, elapsed, verb, started)
      result.print_output(@out, @err) if result.respond_to?(:print_output)
      if error.nil? && result.respond_to?(:success?) && !result.success?
        error = Error.new("haxe #{display_path(target.hxml)} failed with status #{result.status}")
      end
      raise error unless error.nil? || error.is_a?(StandardError)

      record_dependencies(target, error.nil?, started)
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
    # `started` is a time before the compile read its first file.
    def record_dependencies(target, succeeded, started)
      dump = succeeded && target.dependency_dump ? self.class.read_dependency_dump(target.dependency_dump) : nil
      @unknown[target.name] = dump.nil?
      return unless dump

      @dependencies[target.name] = (@dependencies[target.name] || Set.new) | dump
      follow_read_directories(target, started)
    end

    # Watches the packages in the project root that the compile read and that no
    # watched path covers. Haxe finds them without a `-cp` line. Only the `.hx`
    # files directly in these directories are watched, so the cost of a poll
    # grows with the packages that the build reads and not with the Rails app.
    #
    # The watcher sees such a file for the first time after the compile. A file
    # that was saved while the compile ran gets an entry that differs from every
    # snapshot, so the next poll rebuilds it.
    def follow_read_directories(target, started)
      before = @read_directories.fetch(target.name, [])
      files = files_outside_watched_paths(target)
      directories = files.map { |path| File.dirname(path) }.uniq.sort
      return if directories == before

      @read_directories[target.name] = directories
      target.follow&.call(directories)
      known = (@snapshots[target.name] ||= {})
      dropped = before - directories
      known.delete_if { |path, _signature| dropped.include?(File.dirname(path)) && !watched?(target, path) }
      added = directories - before
      found = {}
      added.each { |directory| collect_modules(directory, found) }
      found.each { |path, signature| known[path] = changed_since?(path, started) ? CHANGED_DURING_COMPILE : signature }
      files.each { |path| known[path] = CHANGED_DURING_COMPILE if added.include?(File.dirname(path)) && !found.key?(path) }
    end

    # The dump also names each `import.hx` that Haxe looked for and did not find.
    def files_outside_watched_paths(target)
      root = target.root + File::SEPARATOR
      follow = Hash.new do |known, directory|
        packages = directory.delete_prefix(target.root).split(File::SEPARATOR).reject(&:empty?)
        known[directory] = packages.all? { |name| name.match?(PACKAGE_NAME) && !NEVER_FOLLOWED.include?(name) } && !watched?(target, directory)
      end
      @dependencies[target.name].select do |path|
        path.start_with?(root) && path.end_with?(".hx") && follow[File.dirname(path)] && (File.basename(path) != "import.hx" || File.file?(path))
      end
    end

    def watched?(target, path)
      @paths[target.name].any? { |watched| inside?(path, watched) }
    end

    def changed_since?(path, time)
      stat = File.stat(path)
      [stat.mtime, stat.ctime].max >= time - FILE_CLOCK_LAG
    rescue SystemCallError
      true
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

    # The snapshot of `target` for the inputs that its HXML files name now. When
    # an HXML file differs from `previous`, the inputs are found again, and the
    # new snapshot belongs to the same edit, so new files do not cause a second
    # rebuild. The loop ends when no HXML file changed while they were read;
    # otherwise the next poll would compare with a state that nobody read.
    def current_snapshot(target, previous, current = snapshot(target))
      until hxml_entries(previous) == hxml_entries(current)
        find_inputs(target)
        previous = current
        current = snapshot(target)
      end
      current
    end

    def hxml_entries(entries)
      entries.select { |path, _signature| path.end_with?(".hxml") }
    end

    # New inputs also reset the dependency set, so that it does not keep files
    # of a class path that is gone. That is safe: the changed HXML restarts the
    # compile server, and a compile without a warm server writes a full dump.
    def find_inputs(target)
      before = @paths[target.name]
      after = target.discover.call
      return if after == before

      @paths[target.name] = after
      @dependencies.delete(target.name)
      changes = { "now watching" => after - before, "no longer watching" => before - after }.reject { |_label, paths| paths.empty? }
      text = changes.map { |label, paths| "#{label} #{paths.map { |path| display_path(path) }.join(', ')}" }.join("; ")
      @out.puts("[hxruby:watch] The HXML inputs of #{target.name} changed: #{text}.")
    rescue SystemCallError
      # An HXML file went away or cannot be read now. Haxe reports that in the
      # rebuild, and the next HXML change looks again.
      nil
    end

    # Every watched file with its size, modification time and inode.
    def snapshot(target)
      entries = {}
      seen_directories = {}
      @paths[target.name].each { |path| collect_snapshot(path, entries, seen_directories, explicit: true) }
      @read_directories[target.name]&.each { |directory| collect_modules(directory, entries) }
      entries
    end

    # The Haxe modules directly in `directory`.
    def collect_modules(directory, entries)
      Dir.each_child(directory) do |entry|
        next unless entry.end_with?(".hx")

        path = File.join(directory, entry)
        stat = File.stat(path)
        entries[path] = signature(stat) if stat.file?
      rescue SystemCallError
        next
      end
    rescue SystemCallError
      nil
    end

    def signature(stat)
      [stat.size, stat.mtime.to_i, stat.mtime.nsec, stat.ino].join(":")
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
        entries[path] = signature(stat)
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
