# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "rbconfig"
require "securerandom"
require "socket"
require "tempfile"
require "timeout"

require_relative "development_watcher"
require_relative "diagnostic_hints"
require_relative "haxe_libraries"

module HXRuby
  # Owns one Haxe compile server (`haxe --wait`) for one build target of a
  # development watcher, and compiles that target through it.
  #
  # Why: a direct `haxe build.hxml` parses and types the Ruby compiler, the
  # Haxe standard library and the whole app on every rebuild. A compile server
  # keeps that work in memory, so a rebuild after an edit costs a fraction of a
  # cold compile. The compiler still generates the whole program on each compile
  # (`RubyCompileServerPolicy` for Ruby, `reflaxe.js.GenesServerPolicy` for the
  # Genes client), so the output equals the output of a direct compile;
  # `npm run test:warm-server-parity` proves that.
  #
  # Contract:
  # - Only watch/dev commands use this class. One-shot, test, CI and production
  #   compiles stay direct.
  # - A server problem never fails a rebuild. `compile` falls back to a direct
  #   compile, says why in one line, and restarts the server in the background.
  #   After `MAX_CONSECUTIVE_FAILURES` failures in a row the session stops
  #   starting servers, says so once, and compiles directly.
  # - One server serves one target. A server that compiled a Genes client build
  #   failed later Ruby builds (`Type not found 'genes.Register'`). A server
  #   also answers one compile at a time, so with two servers the two targets
  #   can compile side by side.
  # - One launcher runs both `--wait` and `--connect`. A server started with the
  #   real Haxe binary rejects a `--connect` that goes through the lix shim
  #   (`unknown option '--haxe-version'`).
  # - The ownership file `<state_dir>/compile-server-<name>.json` records pid,
  #   port and a digest of everything the server's answers depend on. A digest
  #   mismatch restarts the server. A leftover server is killed only when the
  #   recorded pid still runs `--wait <recorded port>`. With plain Haxe, the
  #   classpaths of the `-lib` libraries that haxelib resolves are in the
  #   digest too.
  # - Haxe compares file times in whole seconds. A file that is saved again in
  #   the second in which a compile read it looks unchanged, so the server
  #   would keep the older text. `compile` names such files to the server first.
  # - `HXRUBY_NO_SERVER=1` keeps every compile direct.
  # - The output of a compile is kept until the compile ends, then printed as
  #   one block, so that the output of two targets does not mix. Haxe itself
  #   prints its errors and warnings only at the end of a compile. The line
  #   that says why the server was not used is printed before the direct compile.
  #
  # State lives in files, not in this object, so that the Node-owned todoapp
  # watcher can use the same implementation through the command line at the end
  # of this file, and so that a background restart can run in its own process.
  class CompileServer
    # The outcome of one compile. `mode` is `:server` or `:direct`; `reason`
    # says why a compile was direct. `label` is the text for the rebuild line.
    # `out` and `err` hold what the compile printed. After a failure, `err` ends
    # with the hints for known errors (HXRuby::DiagnosticHints).
    Result = Struct.new(:mode, :reason, :status, :elapsed_ms, :out, :err, keyword_init: true) do
      def success?
        status.zero?
      end

      def label
        mode == :server ? "server" : ["direct", reason].compact.join(": ")
      end

      def print_output(stdout, stderr)
        [[stdout, out], [stderr, err]].each do |stream, text|
          next if text.to_s.empty?

          stream.write(text.end_with?("\n") ? text : "#{text}\n")
          stream.flush
        end
      end

      def to_h
        { "mode" => mode.to_s, "reason" => reason, "status" => status, "elapsed_ms" => elapsed_ms, "label" => label }
      end
    end

    OPT_OUT_ENV = "HXRUBY_NO_SERVER"
    SESSION_ENV = "HXRUBY_COMPILE_SERVER_SESSION"
    # Deadlines are generous because they only bound a fault: a healthy probe
    # answers in about 40 ms and a healthy server binds its port in under 1 s.
    DEFAULT_PROBE_TIMEOUT = 5.0
    DEFAULT_START_TIMEOUT = 20.0
    DEFAULT_COMPILE_TIMEOUT = 600.0
    STOP_GRACE = 3.0
    RESTART_JOIN = 30.0
    STARTING_REASON = "the compile server is still starting"
    NOT_RUNNING_REASON = "the compile server is not running"
    CHANGED_REASON = "the build configuration, the Haxe toolchain or the compiler sources changed"
    # A Haxe that can never serve (one that cannot bind a port, or that crashes
    # on every compile) would otherwise cost a server start on every rebuild.
    # A failure is a start that failed, or a server that stopped, hung or did
    # not answer. A compile that a server answers resets the count. A changed
    # configuration is not a failure: its restart is the intended behaviour.
    MAX_CONSECUTIVE_FAILURES = 3
    # More quick edits than this (a branch switch during a compile) cost less
    # with a new server than with one request for each file.
    MAX_QUICK_EDITS = 20
    IDENTITY_EXTENSIONS = %w[.hx .hhx .hxml .json].freeze
    IDENTITY_IGNORED = %w[.git node_modules].freeze

    class << self
      def direct_result(reason, status: 0, elapsed_ms: 0)
        Result.new(mode: :direct, reason: reason, status: status, elapsed_ms: elapsed_ms)
      end

      def new_session
        SecureRandom.hex(8)
      end

      def from_config(config, **options)
        new(
          name: config.fetch("name"),
          root: config.fetch("root"),
          args: config.fetch("args"),
          env: config.fetch("env", {}),
          state_dir: config["state_dir"],
          identity_paths: config.fetch("identity_paths", []),
          source_root: config["source_root"],
          session: config["session"],
          owner_pid: config["owner_pid"],
          **options
        )
      end
    end

    attr_reader :name, :session

    # `args` is the Haxe argument list of the target (for a generated app:
    # `["build.hxml"]`). `env` is merged into the environment of the server and
    # of every compile. `source_root` holds the app's own sources: classpaths
    # outside it, and every `identity_paths` entry, count as compiler source
    # whose change restarts the server. `session` identifies one watcher run;
    # `owner_pid` is the process that must be alive for a restart to happen.
    def initialize(name:, root:, args:, env: {}, state_dir: nil, identity_paths: [], source_root: nil, session: nil,
      owner_pid: nil, out: $stdout, err: $stderr, environment: ENV.to_h)
      @name = name.to_s
      raise ArgumentError, "compile server name must be a simple word" unless @name.match?(/\A[A-Za-z0-9_-]+\z/)

      @root = File.expand_path(root)
      @args = Array(args).map(&:to_s)
      @env = env.to_h.transform_keys(&:to_s).transform_values(&:to_s)
      @state_dir = File.expand_path(state_dir || File.join("tmp", "hxruby"), @root)
      @identity_paths = Array(identity_paths).map { |path| File.expand_path(path, @root) }
      @source_root = File.expand_path(source_root || @root)
      @session = (session || self.class.new_session).to_s
      @owner_pid = (owner_pid || Process.pid).to_i
      @out = out
      @err = err
      @environment = environment.to_h
      @read_directories = []
    end

    # A caller that computes the arguments from the build file sets them again
    # before each compile. New arguments change the digest, like a new HXML line.
    def args=(args)
      @args = Array(args).map(&:to_s)
    end

    # Directories that the compile reads but that no argument names: the
    # packages in the project root that the watcher found (`Target#follow`).
    # `quick_edits` looks at the `.hx` files directly in them.
    attr_writer :read_directories

    def config
      {
        "name" => @name, "root" => @root, "args" => @args, "env" => @env, "state_dir" => @state_dir,
        "identity_paths" => @identity_paths, "source_root" => @source_root, "session" => @session,
        "owner_pid" => @owner_pid,
      }
    end

    def state_file
      File.join(@state_dir, "compile-server-#{@name}.json")
    end

    # Why no server is used at all, or nil.
    def disabled_reason
      return "#{OPT_OUT_ENV} is set" if truthy?(@environment[OPT_OUT_ENV])
      return "the compile server is not managed on Windows" if RbConfig::CONFIG["host_os"].match?(/mswin|mingw|cygwin/)

      nil
    end

    # Makes a ready server for this session exist. Kills a leftover server that
    # the ownership file proves is ours. Never raises for a server problem: it
    # returns false and the next compile is direct.
    def start(quiet: false)
      return false if disabled_reason

      with_lock do
        next false if stopped_session? || !process_alive?(@owner_pid) || gave_up?

        state = read_state
        next true if state && state["session"] == @session && unusable_reason(state).nil?

        kill_owned(state)
        state = launch
        @out.puts("[hxruby] Compile server for the #{@name} target is ready on 127.0.0.1:#{state['port']} (pid #{state['pid']}, #{state['launcher']['kind']}).") unless quiet
        true
      rescue StandardError => error
        kill_owned(read_state)
        remove_state
        count_failure
        @err.puts("[hxruby] Compile server for the #{@name} target did not start (#{error.message}); compiles stay direct.") unless quiet
        false
      end
    end

    # Compiles the target once: through the server when it is healthy and its
    # digest still matches, directly otherwise. `direct_reason` asks for a
    # direct compile and says why. The compiler output is printed at the end;
    # with `print: false` the caller prints it (`Result#print_output`).
    def compile(direct_reason: nil, print: true)
      started = clock
      reason = direct_reason || disabled_reason || gave_up_reason
      return finish(:direct, reason, run_direct, started, print) if reason

      state = read_state
      reason = unusable_reason(state)
      reason = "the compile server could not reload quick edits" unless reason || reload_quick_edits(state)
      if reason.nil?
        served_from = Time.now.to_f
        outcome = run(server_command(state) + state.fetch("resolved_args"), env: server_env(state), timeout: timeout_setting("HXRUBY_SERVER_COMPILE_TIMEOUT", DEFAULT_COMPILE_TIMEOUT))
        status = outcome.first
        # A compile error and a dead server both end with a failure status. The
        # probe tells them apart: a server that still answers reported an error
        # in the user's code, and a direct compile would only repeat it.
        if status&.zero? || (status && probe(state))
          reset_failures
          record_served_compile(state, served_from)
          return finish(:server, nil, outcome, started, print)
        end

        # What the server said before it failed. The direct compile comes next.
        Result.new(out: outcome[1], err: outcome[2]).print_output(@out, @err)
        reason = status ? "the compile server stopped during the compile" : "the compile server did not finish in time"
      end

      starting = reason == STARTING_REASON
      unless starting
        with_lock do
          current = read_state
          if current && state && current["pid"] == state["pid"]
            kill_owned(current)
            remove_state
          end
          count_failure unless [NOT_RUNNING_REASON, CHANGED_REASON].include?(reason)
        end
      end
      restart = !starting && !gave_up?
      @err.puts("[hxruby] Compile server unavailable for the #{@name} target (#{reason}); compiling directly#{restart ? ' and restarting it in the background' : ''}.")
      gave_up_reason unless restart || starting
      outcome = run_direct
      restart_in_background if restart
      finish(:direct, reason, outcome, started, print)
    end

    # Kills the server's process group and marks this session stopped, so that
    # a background restart that is still on its way does not start a new one.
    def stop
      FileUtils.mkdir_p(@state_dir)
      with_lock do
        File.write(stopped_file, @session)
        kill_owned(read_state)
        remove_state
        FileUtils.rm_f(failures_file)
      end
      # A restart that this process started has seen the mark by now or sees
      # it when it gets the lock. Wait for it, so that nothing of this session
      # is still on its way when the caller goes on (or removes the directory).
      @restart&.join(RESTART_JOIN)
      nil
    end

    # The ownership record plus liveness, for diagnostics and tests.
    def status
      state = read_state
      {
        "state" => state, "alive" => !state.nil? && owned?(state), "disabled" => disabled_reason,
        "consecutive_failures" => read_failures["count"],
      }
    end

    private

    def finish(mode, reason, outcome, started, print)
      status, out, err = outcome
      result = Result.new(
        mode: mode, reason: reason, status: status, elapsed_ms: ((clock - started) * 1000).round,
        out: out, err: status.zero? ? err : with_hints(err)
      )
      result.print_output(@out, @err) if print
      result
    end

    def with_hints(err)
      hints = DiagnosticHints.messages(err.scrub, root: @root)
      hints.empty? ? err : [err.chomp, *hints.map { |hint| "[hxruby] #{hint}" }, ""].join("\n")
    rescue StandardError
      # A hint is an addition to the compiler output and must not replace it.
      err
    end

    def clock
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def truthy?(value)
      !value.nil? && !["", "0", "false", "no"].include?(value.to_s.downcase)
    end

    def timeout_setting(name, fallback)
      value = Float(@environment.fetch(name, fallback))
      value.positive? ? value : fallback
    rescue ArgumentError, TypeError
      fallback
    end

    def process_env
      @environment.merge(@env)
    end

    # ---- ownership file -------------------------------------------------

    def stopped_file
      File.join(@state_dir, "compile-server-#{@name}.stopped")
    end

    def stopped_session?
      File.file?(stopped_file) && File.read(stopped_file).strip == @session
    end

    # ---- give-up counter ---------------------------------------------------

    # The count lives in a file, like the ownership record: the background
    # restart that fails is another process.
    def failures_file
      File.join(@state_dir, "compile-server-#{@name}.failures")
    end

    def read_failures
      data = JSON.parse(File.read(failures_file))
      return data if data.is_a?(Hash) && data["session"] == @session && data["count"].is_a?(Integer)

      { "session" => @session, "count" => 0, "notified" => false }
    rescue Errno::ENOENT, JSON::ParserError
      { "session" => @session, "count" => 0, "notified" => false }
    end

    def write_failures(data)
      FileUtils.mkdir_p(@state_dir)
      temporary = "#{failures_file}.#{Process.pid}.tmp"
      File.write(temporary, JSON.generate(data), perm: 0o600)
      File.rename(temporary, failures_file)
    end

    # Callers hold the lock. A second `with_lock` here would wait for itself.
    def count_failure
      data = read_failures
      write_failures(data.merge("count" => data["count"] + 1))
    end

    def reset_failures
      FileUtils.rm_f(failures_file) if File.exist?(failures_file)
    end

    def gave_up?
      read_failures["count"] >= MAX_CONSECUTIVE_FAILURES
    end

    # The reason for a direct compile after the session gave up, or nil. The
    # first call after the limit prints why, once for the session.
    def gave_up_reason
      data = read_failures
      return nil if data["count"] < MAX_CONSECUTIVE_FAILURES

      unless data["notified"]
        write_failures(data.merge("notified" => true))
        @err.puts(
          "[hxruby] The compile server for the #{@name} target failed #{data['count']} times in a row; " \
          "every rebuild of this watcher session compiles directly. See #{File.join(@state_dir, "compile-server-#{@name}.log")} " \
          "and #{File.join(@state_dir, "compile-server-#{@name}.restart.log")}, then restart the watcher to try again."
        )
      end
      "the compile server failed #{data['count']} times in a row"
    end

    def with_lock
      FileUtils.mkdir_p(@state_dir)
      File.open(File.join(@state_dir, "compile-server-#{@name}.lock"), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        yield
      end
    end

    def read_state
      state = JSON.parse(File.read(state_file))
      state.is_a?(Hash) && state["pid"].is_a?(Integer) && state["port"].is_a?(Integer) ? state : nil
    rescue Errno::ENOENT, JSON::ParserError
      nil
    end

    def write_state(state)
      FileUtils.mkdir_p(@state_dir)
      temporary = "#{state_file}.#{Process.pid}.tmp"
      File.write(temporary, "#{JSON.pretty_generate(state)}\n", perm: 0o600)
      File.rename(temporary, state_file)
    end

    def remove_state
      FileUtils.rm_f(state_file)
    end

    # ---- process identity -----------------------------------------------

    def process_alive?(pid)
      Process.kill(0, pid)
      true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end

    # A pid alone proves nothing after a reboot or pid reuse. The recorded pid
    # is ours only while its command line is still `... --wait <recorded port>`.
    # A zombie (killed, not yet reaped by its parent) has no such command line
    # on Linux and state `Z` on macOS, so it counts as gone.
    def owned?(state)
      return false unless state

      words = process_words(state["pid"])
      index = words.index("--wait")
      !index.nil? && words[index + 1] == state["port"].to_s
    end

    # The words of `ps` for a running process: state, then the command line.
    # Empty for a missing process and for a zombie.
    def process_words(pid)
      return [] unless process_alive?(pid)

      words = IO.popen(["ps", "-o", "stat=,command=", "-p", pid.to_s], err: File::NULL, &:read).split
      words.first.to_s.start_with?("Z") ? [] : words
    rescue SystemCallError
      []
    end

    # The server runs in its own process group (the lix shim is a Node process
    # that starts the real compiler), so the whole group is signalled.
    def kill_owned(state)
      return unless owned?(state)

      pid = state["pid"]
      signal_group("TERM", pid)
      deadline = clock + STOP_GRACE
      sleep(0.05) while owned?(state) && clock < deadline
      return unless owned?(state)

      # TERM did not end it within the grace period. KILL cannot be ignored, but the process can
      # still be listed for a moment while it exits, so wait briefly until it is gone.
      signal_group("KILL", pid)
      deadline = clock + STOP_GRACE
      sleep(0.05) while owned?(state) && clock < deadline
    end

    def signal_group(signal, pid)
      Process.kill(signal, -pid)
    rescue Errno::ESRCH, Errno::EPERM
      nil
    end

    # ---- launcher ---------------------------------------------------------

    def which(command)
      return command if command.include?(File::SEPARATOR) && File.executable?(command)

      @environment.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |directory|
        candidate = File.join(directory, command)
        return candidate if File.file?(candidate) && File.executable?(candidate)
      end
      nil
    end

    def direct_haxe
      explicit = @environment["HXRUBY_HAXE"].to_s
      explicit.empty? ? "haxe" : explicit
    end

    # lix installs `haxe` as a script (or a link to `haxeshim.js`) that reads
    # `.haxerc`, expands `-lib` through `haxe_libraries/*.hxml`, and then starts
    # the real compiler. Each call costs about 0.25 s of Node startup.
    def lix_shim?(path)
      HaxeLibraries.lix_shim?(path)
    end

    # Picks the one command that runs both `--wait` and `--connect`, and the
    # argument list a compile sends.
    #
    # Behind the lix shim the real binary is used when the shim itself can
    # give both facts this needs: `--run show-version` names the installation,
    # and `--run resolve-args` returns the argument list with every `-lib`
    # already expanded. If either call fails, or a `-lib` is left over, the shim
    # stays the launcher for both sides, with the original arguments.
    def resolve_launcher
      haxe = which(direct_haxe)
      raise "#{direct_haxe} is not on PATH" unless haxe

      original = { "command" => [haxe], "env" => {}, "kind" => "haxe on PATH", "resolved_args" => @args }
      return original.merge("kind" => "HXRUBY_HAXE") unless @environment["HXRUBY_HAXE"].to_s.empty?
      return original unless lix_shim?(haxe)

      shim = original.merge("kind" => "lix shim")
      version_status, version_output = capture([haxe, "--run", "show-version"])
      std = version_output[/^-cp (.+)$/, 1]
      return shim unless version_status&.zero? && std

      binary = File.join(File.dirname(std), "haxe")
      args_status, args_output = capture([haxe, "--run", "resolve-args", *@args])
      resolved = args_output.split("\n").reject(&:empty?)
      safe = args_status&.zero? && File.file?(binary) && File.executable?(binary) && !resolved.empty? &&
        (resolved & %w[-lib -L --library]).empty? && resolved.none? { |arg| arg.match?(/\A(?:-lib|-L|--library)=/) }
      return shim unless safe

      { "command" => [binary], "env" => { "HAXE_STD_PATH" => std }, "kind" => "Haxe binary behind the lix shim", "resolved_args" => resolved }
    end

    def server_command(state)
      state.fetch("launcher").fetch("command") + ["--connect", state.fetch("port").to_s]
    end

    def server_env(state)
      process_env.merge(state.fetch("launcher").fetch("env"))
    end

    # ---- digest -----------------------------------------------------------

    def sha(value)
      Digest::SHA256.hexdigest(JSON.generate(value))
    end

    def hxml_arguments
      @args.select { |arg| arg.end_with?(".hxml") && !arg.start_with?("-") }
    end

    # Without the resource files: Haxe reads those again on each compile, so a
    # changed resource must not restart the server.
    def build_inputs
      inputs = hxml_arguments.flat_map { |hxml| DevelopmentWatcher.discover_build_inputs(hxml, root: @root, environment: process_env, resources: false) }
      (inputs + [File.join(@root, ".haxerc")]).uniq.sort
    end

    # Everything that decides which launcher and which resolved arguments a
    # start would pick: the request itself and the content of the HXML files,
    # `.haxerc` and library resolver files behind it. Cheap enough for every
    # compile, and it tells when the stored resolved arguments are stale.
    def config_digest
      files = build_inputs.reject { |path| File.directory?(path) }
      sha([
        @args, @env.sort, @root, @environment["HXRUBY_HAXE"].to_s, which(direct_haxe).to_s,
        files.map { |path| [path, File.file?(path) ? Digest::SHA256.file(path).hexdigest : "missing"] },
      ])
    end

    def classpaths(resolved_args)
      found = build_inputs.select { |path| File.directory?(path) }
      resolved_args.each_with_index do |arg, index|
        found << File.expand_path(resolved_args[index + 1], @root) if %w[-cp -p --class-path].include?(arg) && resolved_args[index + 1]
      end
      found
    end

    def inside?(path, directory)
      path == directory || path.start_with?(directory + File::SEPARATOR)
    end

    # Size and modification time of every Haxe source outside the app's own
    # source root: the Ruby compiler, its standard library, Reflaxe and other
    # libraries. The server can reload changed macro code by itself, but a
    # restart is the one behaviour that is the same for every kind of change.
    def source_identity(resolved_args, library_classpaths = [])
      roots = classpaths(resolved_args).reject { |path| inside?(path, @source_root) } + @identity_paths + library_classpaths
      entries = []
      roots.uniq.sort.each { |path| collect_identity(path, entries) }
      Digest::SHA256.hexdigest(entries.join("\0"))
    end

    def collect_identity(path, entries)
      each_source(path) do |file, stat|
        entries << (stat ? "#{file}:#{stat.size}:#{stat.mtime.to_i}:#{stat.mtime.nsec}" : "missing:#{file}")
      end
    end

    # Yields each source file under `path` with its stat, or nil if it is gone.
    def each_source(path, &block)
      begin
        stat = File.stat(path)
        entries = stat.directory? ? Dir.children(path).sort - IDENTITY_IGNORED : nil
      rescue SystemCallError
        return yield(path, nil)
      end
      if entries
        entries.each { |entry| each_source(File.join(path, entry), &block) }
      elsif IDENTITY_EXTENSIONS.include?(File.extname(path))
        yield(path, stat)
      end
    end

    # ---- quick edits --------------------------------------------------------

    # Remembers when the server last read sources. A failed compile counts too.
    def record_served_compile(state, served_from)
      with_lock do
        current = read_state
        write_state(current.merge("served_from" => served_from, "served_until" => Time.now.to_f)) if current && current["pid"] == state["pid"]
      end
    end

    # The files that were saved after the last served compile began, with a time
    # in the same second as that compile or before it: the server can hold an
    # older text with the same whole second. Clocks of file systems tick
    # coarsely, so the window starts a little early; a file too many is harmless.
    def quick_edits(state)
      from, till = state.values_at("served_from", "served_until")
      return [] unless from && till

      files = []
      modules = @read_directories.flat_map { |directory| Dir.glob("*.hx", base: directory).map { |file| File.join(directory, file) } }
      (classpaths(state.fetch("resolved_args")) + modules).uniq.each do |path|
        each_source(path) do |file, stat|
          files << file if stat && file.end_with?(".hx") && stat.mtime.to_f >= from - 0.05 && stat.mtime.to_i <= till.to_i
        end
      end
      files.uniq
    end

    def reload_quick_edits(state)
      files = quick_edits(state)
      return false if files.length > MAX_QUICK_EDITS

      files.all? do |file|
        request = { "jsonrpc" => "2.0", "id" => 1, "method" => "server/invalidate", "params" => { "file" => file } }
        status, output = capture(server_command(state) + ["--display", JSON.generate(request)], env: server_env(state), timeout: timeout_setting("HXRUBY_SERVER_PROBE_TIMEOUT", DEFAULT_PROBE_TIMEOUT))
        status&.zero? && !output.include?('"error"')
      end
    end

    def file_identity(path)
      stat = File.stat(path)
      "#{path}:#{stat.size}:#{stat.mtime.to_i}"
    rescue SystemCallError
      "missing:#{path}"
    end

    def full_digest(config, launcher, version)
      sha([
        config, launcher.fetch("command"), launcher.fetch("command").map { |part| file_identity(part) },
        launcher.fetch("env").sort, version, launcher.fetch("resolved_args"),
        source_identity(launcher.fetch("resolved_args"), launcher.fetch("library_classpaths", [])),
      ])
    end

    # The `-lib` names in the arguments and in the HXML files that they name.
    def library_names(arguments, visited = {})
      names = []
      index = 0
      while index < arguments.length
        argument = arguments[index].to_s
        if HaxeLibraries::LIBRARY_FLAGS.include?(argument)
          index += 1
          names << arguments[index].to_s
        elsif (match = argument.match(/\A(?:-lib|-L|--library)=(.+)\z/))
          names << match[1]
        elsif argument.end_with?(".hxml") && !argument.start_with?("-")
          path = File.expand_path(argument, @root)
          if File.file?(path) && !visited[path]
            visited[path] = true
            names.concat(library_names(HaxeLibraries.hxml_lines(File.read(path)).flatten, visited))
          end
        end
        index += 1
      end
      names.map { |name| name.split(":", 2).first }.reject { |name| name.empty? || name.start_with?("-") }.uniq
    end

    # With plain Haxe, a `-lib` that the arguments still name is resolved by
    # `haxelib path` on each compile, so its classpaths are not in the
    # arguments. They are library code like the compiler sources, so the
    # digest watches them. They are read once, when the server starts: a
    # `haxelib set` to another version changes the classpaths that Haxe asks
    # haxelib for on the next compile, and the server types those as new
    # files. Behind the lix shim the resolved arguments already name every
    # classpath, and `haxelib` is not asked.
    def haxelib_classpaths(launcher)
      return [] if lix_shim?(launcher.fetch("command").first)

      libraries = library_names(launcher.fetch("resolved_args"))
      return [] if libraries.empty?

      status, output = capture(["haxelib", "path", *libraries])
      return [] unless status&.zero?

      output.lines.map(&:strip).reject { |line| line.empty? || line.start_with?("-") }
        .map { |path| File.expand_path(path, @root) }.select { |path| File.directory?(path) }.uniq
    end

    # ---- health -----------------------------------------------------------

    # Why this ownership record cannot serve a compile now, or nil.
    def unusable_reason(state)
      return NOT_RUNNING_REASON unless state
      unless state["ready"]
        # A start that died half way must not block the server for the rest of the session.
        patience = timeout_setting("HXRUBY_SERVER_START_TIMEOUT", DEFAULT_START_TIMEOUT) + timeout_setting("HXRUBY_SERVER_PROBE_TIMEOUT", DEFAULT_PROBE_TIMEOUT) + 5
        return owned?(state) && Time.now.to_f - state["started_epoch"].to_f < patience ? STARTING_REASON : "the compile server did not become ready"
      end

      config = config_digest
      if state["config_digest"] != config || state["digest"] != full_digest(config, state.fetch("launcher").merge("resolved_args" => state.fetch("resolved_args")), state["haxe_version"])
        return CHANGED_REASON
      end
      return "the compile server process #{state['pid']} is gone" unless owned?(state)
      return "the compile server did not answer the health probe" unless probe(state)

      nil
    rescue KeyError
      "the ownership file is incomplete"
    end

    # `haxe --connect <port> -version` prints the version of the server. A
    # wrong answer means another program now owns the port.
    def probe(state)
      status, output = capture(server_command(state) + ["-version"], env: server_env(state), timeout: timeout_setting("HXRUBY_SERVER_PROBE_TIMEOUT", DEFAULT_PROBE_TIMEOUT))
      !status.nil? && status.zero? && (state["haxe_version"].nil? || output.strip == state["haxe_version"])
    end

    def port_open?(port)
      Socket.tcp("127.0.0.1", port, connect_timeout: 1) { true }
    rescue SystemCallError, SocketError
      false
    end

    # ---- processes --------------------------------------------------------

    # Starts a server on a free loopback port that the OS picks, records it
    # before it is ready (so `stop` can always find it), then waits for it.
    def launch
      config = config_digest
      launcher = resolve_launcher
      # `haxelib path` can take a second; it runs while the server starts.
      libraries = Thread.new do
        haxelib_classpaths(launcher)
      rescue StandardError
        []
      end
      libraries.report_on_exception = false
      port = TCPServer.open("127.0.0.1", 0) { |probe_socket| probe_socket.addr[1] }
      FileUtils.mkdir_p(@state_dir)
      log = File.join(@state_dir, "compile-server-#{@name}.log")
      pid = Process.spawn(
        process_env.merge(launcher.fetch("env")), *launcher.fetch("command"), "--wait", port.to_s,
        chdir: @root, pgroup: true, in: File::NULL, out: [log, "w"], err: %i[child out]
      )
      Process.detach(pid)
      state = {
        "pid" => pid, "port" => port, "ready" => false, "session" => @session, "owner_pid" => @owner_pid,
        "name" => @name, "root" => @root, "config_digest" => config, "digest" => nil, "haxe_version" => nil,
        "launcher" => launcher.reject { |key, _| key == "resolved_args" }, "resolved_args" => launcher.fetch("resolved_args"),
        "started_epoch" => Time.now.to_f,
      }
      write_state(state)

      deadline = clock + timeout_setting("HXRUBY_SERVER_START_TIMEOUT", DEFAULT_START_TIMEOUT)
      until port_open?(port)
        raise "haxe --wait exited at once; see #{log}" if process_words(pid).empty?
        raise "haxe --wait did not listen on port #{port} in time" if clock > deadline

        sleep(0.05)
      end
      status, output = capture(server_command(state) + ["-version"], env: server_env(state), timeout: timeout_setting("HXRUBY_SERVER_PROBE_TIMEOUT", DEFAULT_PROBE_TIMEOUT))
      raise "the new server did not answer the health probe" unless status&.zero?

      state["haxe_version"] = output.strip
      launcher["library_classpaths"] = libraries.value
      state["launcher"]["library_classpaths"] = launcher["library_classpaths"]
      state["digest"] = full_digest(config, launcher, state["haxe_version"])
      state["ready"] = true
      write_state(state)
      state
    rescue StandardError
      # This process started that group, so it may stop it without the proof
      # that a leftover server needs.
      signal_group("KILL", pid) if pid
      raise
    end

    # A restart must not delay the rebuild that just fell back, so it runs as
    # a separate detached process through the command line below. `start`
    # refuses there when this session has stopped or its owner is gone.
    def restart_in_background
      FileUtils.mkdir_p(@state_dir)
      log = File.join(@state_dir, "compile-server-#{@name}.restart.log")
      pid = Process.spawn(
        # RUBYOPT can carry `-rbundler/setup`; the restart needs only the standard library.
        @environment.merge("RUBYOPT" => nil), RbConfig.ruby, __FILE__, "start", "--config", JSON.generate(config),
        chdir: @root, pgroup: true, in: File::NULL, out: [log, "w"], err: %i[child out], unsetenv_others: true
      )
      @restart = Process.detach(pid)
    rescue SystemCallError => error
      @err.puts("[hxruby] Compile server restart did not start: #{error.message}")
    end

    def run_direct
      run([direct_haxe, *@args], env: process_env, timeout: nil)
    rescue Errno::ENOENT
      [127, "", "[hxruby] #{direct_haxe} is not on PATH.\n"]
    end

    # Runs `command` and returns its exit status, standard output and error
    # output. The status is nil when the deadline stopped it. The output goes
    # to files: a full pipe cannot block the compiler, and a process that the
    # compiler left behind cannot keep a reader waiting.
    def run(command, env:, timeout:)
      Tempfile.create("hxruby-out") do |out|
        Tempfile.create("hxruby-err") do |err|
          status = wait_for(timeout) do
            Process.spawn(env, *command, chdir: @root, pgroup: true, in: File::NULL, out: out, err: err, unsetenv_others: true)
          end
          [status, *[out, err].map { |file| File.read(file.path, encoding: Encoding::UTF_8) }]
        end
      end
    end

    # A short helper command: its status (nil after a problem) and its output.
    def capture(command, env: process_env, timeout: 30)
      status, out, err = run(command, env: env, timeout: timeout)
      [status, status.nil? ? "" : out + err]
    rescue SystemCallError, IOError
      [nil, ""]
    end

    # Waits for the process that the block starts. Its process group is killed
    # after the deadline, and also when this thread is stopped: Ctrl-C does not
    # reach that group, and a stopped watcher must leave no compile running.
    def wait_for(timeout)
      pid = yield
      _, status = Timeout.timeout(timeout) { Process.wait2(pid) }
      status.exitstatus || 1
    rescue Timeout::Error
      nil
    ensure
      if pid && status.nil?
        signal_group("KILL", pid)
        begin
          Process.wait(pid)
        rescue SystemCallError
          nil
        end
      end
    end

    # Command line for callers that are not Ruby (the repository's Node-owned
    # todoapp watcher) and for the detached background restart:
    #
    #   ruby lib/hxruby/compile_server.rb start|compile|stop|status \
    #     --config '<json of CompileServer#config>' [--result FILE] [--quiet] [--start]
    #
    # `compile --start` first makes sure that the session has a ready server.
    # `compile` exits with the compiler's status and writes the result as JSON
    # to `--result`, so the caller can print its own rebuild line.
    module CLI
      module_function

      def run(argv)
        command = argv.shift
        options = {}
        until argv.empty?
          flag = argv.shift
          case flag
          when "--config" then options[:config] = JSON.parse(argv.shift.to_s)
          when "--result" then options[:result] = argv.shift
          when "--quiet" then options[:quiet] = true
          when "--start" then options[:start] = true
          else abort("[hxruby] compile_server: unknown option #{flag}")
          end
        end
        abort("[hxruby] compile_server: --config is required") unless options[:config]

        server = CompileServer.from_config(options[:config])
        case command
        when "start"
          server.start(quiet: options[:quiet])
        when "compile"
          server.start(quiet: options[:quiet]) if options[:start]
          result = server.compile
          File.write(options[:result], JSON.generate(result.to_h)) if options[:result]
          exit(result.status)
        when "stop"
          server.stop
        when "status"
          puts JSON.generate(server.status)
        else
          abort("[hxruby] compile_server: unknown command #{command.inspect}")
        end
      end
    end
  end
end

HXRuby::CompileServer::CLI.run(ARGV.dup) if $PROGRAM_NAME == __FILE__
