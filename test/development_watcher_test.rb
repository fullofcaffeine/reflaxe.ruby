# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "shellwords"
require "stringio"
require "tmpdir"
require "timeout"
require "hxruby/compile_server"
require "hxruby/development_watcher"

class DevelopmentWatcherTest < Minitest::Test
  LIB_ROOT = File.expand_path("../lib", __dir__)

  def setup
    @root = Dir.mktmpdir("hxruby-development-watcher.")
    write("server_src/ServerMain.hx", "class ServerMain {}\n")
    write("client_src/ClientMain.hx", "class ClientMain {}\n")
    write("shared/Shared.hx", "class Shared {}\n")
    write("vendor/local/src/Local.hx", "class Local {}\n")
    write("shared.hxml", "-cp shared\n")
    write("build.hxml", "-cp server_src # app server\nshared.hxml\n-lib local:dev\n-main ServerMain\n")
    write("build-client.hxml", "-cp=client_src\nshared.hxml\n-main ClientMain\n")
    write(".haxerc", "{\"version\":\"4.3.7\"}\n")
    write("haxe_libraries/local.hxml", "-cp ${LOCAL_SOURCE}\n-lib reflaxe\n")
    write("haxe_libraries/reflaxe.hxml", "-cp vendor/reflaxe/src\n")
    write("haxe_libraries/client-only.hxml", "-cp client_only_src\n")
    @environment = ENV.to_h.merge("LOCAL_SOURCE" => File.join(@root, "vendor", "local", "src"))
    @events = []
    @out = StringIO.new
    @err = StringIO.new
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  def test_discovers_hxml_includes_classpaths_resolver_inputs_and_explicit_paths
    missing_extra = File.join(@root, "future_shared")
    target = build_target(:server, "build.hxml", extra_paths: [missing_extra])

    expected = [
      ".haxerc",
      "build.hxml",
      "haxe_libraries/local.hxml",
      "haxe_libraries/reflaxe.hxml",
      "server_src",
      "shared",
      "shared.hxml",
      "vendor/local/src",
      "vendor/reflaxe/src",
      "future_shared",
    ].map { |path| File.join(@root, path) }
    expected.each { |path| assert_includes(target.paths, path) }
    refute_includes(target.paths, File.join(@root, "haxe_libraries", "client-only.hxml"))
  end

  def test_initial_build_is_once_and_only_changed_targets_rebuild_after_debounce
    watcher = build_watcher
    watcher.prime!
    assert_equal(%i[server client], @events)

    assert_empty(watcher.poll_once(now: 0.0))
    assert_equal(%i[server client], @events)

    write("server_src/ServerMain.hx", "class ServerMain { static var revision = 1; }\n")
    assert_empty(watcher.poll_once(now: 1.0))
    assert_empty(watcher.poll_once(now: 1.05))
    assert_equal([:server], watcher.poll_once(now: 1.11))
    assert_equal(%i[server client server], @events)

    write("client_src/ClientMain.hx", "class ClientMain { static var revision = 1; }\n")
    assert_empty(watcher.poll_once(now: 1.5))
    assert_equal([:client], watcher.poll_once(now: 1.61))
    assert_equal(%i[server client server client], @events)
  end

  # An edit saved while the first build runs is newer than that build's
  # output. It must trigger a rebuild, not become part of the baseline.
  def test_edit_saved_during_the_initial_build_triggers_a_rebuild
    edited = false
    server = build_target(:server, "build.hxml") do
      @events << :server
      unless edited
        edited = true
        write("server_src/ServerMain.hx", "class ServerMain { static var revision = 1; }\n")
      end
    end
    watcher = watcher_for([server])
    watcher.prime!
    assert_equal([:server], @events)

    assert_empty(watcher.poll_once(now: 1.0))
    assert_equal([:server], watcher.poll_once(now: 1.11))
    assert_equal(%i[server server], @events)

    assert_empty(watcher.poll_once(now: 2.0))
    assert_empty(watcher.poll_once(now: 2.11))
    assert_equal(%i[server server], @events, "a rebuild that edits nothing must not start another")
  end

  def test_shared_edit_burst_coalesces_both_targets_once
    watcher = build_watcher
    watcher.prime!
    @events.clear

    write("shared/Shared.hx", "class Shared { static var revision = 1; }\n")
    assert_empty(watcher.poll_once(now: 2.0))
    write("shared/Shared.hx", "class Shared { static var revision = 22; }\n")
    assert_empty(watcher.poll_once(now: 2.05))
    assert_empty(watcher.poll_once(now: 2.11))
    assert_equal(%i[server client], watcher.poll_once(now: 2.16))
    assert_equal(%i[server client], @events)
  end

  def test_rebuild_failure_is_reported_and_a_later_edit_recovers
    client_attempts = 0
    server = build_target(:server, "build.hxml") { @events << :server }
    client = build_target(:client, "build-client.hxml") do
      client_attempts += 1
      @events << :client
      raise "typed client compile failed" if client_attempts == 2
    end
    watcher = watcher_for([server, client])
    watcher.prime!

    write("client_src/ClientMain.hx", "class ClientMain { static var broken = true; }\n")
    watcher.poll_once(now: 3.0)
    assert_equal([:client], watcher.poll_once(now: 3.11))
    assert_includes(@err.string, "client rebuild failed: typed client compile failed")

    write("client_src/ClientMain.hx", "class ClientMain { static var fixed = true; }\n")
    watcher.poll_once(now: 4.0)
    assert_equal([:client], watcher.poll_once(now: 4.11))
    assert_equal(3, client_attempts)
  end

  def test_coordinated_runner_can_skip_duplicate_initial_build
    watcher = build_watcher
    watcher.save_baseline(baseline_path)
    watcher.prime!(baseline: baseline_path)
    assert_empty(@events)
    assert_empty(watcher.poll_once(now: 4.0))
    assert_empty(watcher.poll_once(now: 4.11), "an unchanged tree must not rebuild")

    write("server_src/ServerMain.hx", "class ServerMain { static var afterStart = true; }\n")
    watcher.poll_once(now: 5.0)
    assert_equal([:server], watcher.poll_once(now: 5.11))
    assert_equal([:server], @events)
  end

  def test_each_rebuild_reports_its_time_and_how_it_compiled
    result = Struct.new(:label).new("direct: the server said no")
    server = build_target(:server, "build.hxml") { result }
    client = build_target(:client, "build-client.hxml") { nil }
    watcher_for([server, client]).prime!

    assert_match(/^\[hxruby\] rebuilt the server target in \d+ ms \(direct: the server said no\)$/, @out.string)
    assert_match(/^\[hxruby\] rebuilt the client target in \d+ ms \(direct\)$/, @out.string)
  end

  # Each callback waits until the other one runs, so a watcher that compiles
  # one target after the other cannot finish this edit.
  def test_two_targets_of_one_edit_compile_at_the_same_time
    started = { server: Queue.new, client: Queue.new }
    targets = { server: "build.hxml", client: "build-client.hxml" }.map do |name, hxml|
      other = name == :server ? :client : :server
      build_target(name, hxml) do
        started[name] << true
        Timeout.timeout(5) { started[other].pop }
      end
    end
    watcher = watcher_for(targets)
    watcher.prime!
    assert_equal(%i[server client], edit_and_poll(watcher, "shared/Shared.hx", 1.0))
    assert_equal(4, @out.string.scan(/rebuilt the (?:server|client) target/).length, @err.string)
  end

  # The client ends first and is reported first. The output of a target and its
  # result line are one block.
  def test_an_error_in_one_or_both_targets_reports_both_results_without_mixing
    client_reported = nil
    client = build_target(:client, "build-client.hxml") { compile_result(1, "client error 1\nclient error 2\n") }
    server_status = 0
    server = build_target(:server, "build.hxml") do
      wait_until("the client report") { client_reported.call }
      compile_result(server_status, "server text 1\nserver text 2")
    end
    @err = @out
    watcher = watcher_for([server, client])
    label = ->(hxml) { Pathname.new(File.join(@root, hxml)).relative_path_from(Pathname.new(Dir.pwd)).to_s }
    client_failure = "client error 1\nclient error 2\n[hxruby:watch] client rebuild failed: haxe #{label.call('build-client.hxml')} failed with status 1\n"
    client_reported = -> { @out.string.include?("client rebuild failed") }

    # The first build raises, but only after the slower target ended.
    error = assert_raises(HXRuby::DevelopmentWatcher::Error) { watcher.prime! }
    assert_equal("haxe #{label.call('build-client.hxml')} failed with status 1", error.message)
    assert_match(/#{Regexp.escape(client_failure)}server text 1\nserver text 2\n\[hxruby\] rebuilt the server target in \d+ ms \(direct: test\)\n\z/, @out.string)

    server_status = 2
    watcher.save_baseline(baseline_path)
    watcher.prime!(baseline: baseline_path)
    @out.truncate(0)
    assert_equal(%i[server client], edit_and_poll(watcher, "shared/Shared.hx", 1.0))
    assert(@out.string.end_with?("#{client_failure}server text 1\nserver text 2\n[hxruby:watch] server rebuild failed: haxe #{label.call('build.hxml')} failed with status 2\n"), @out.string)
  end

  def test_non_haxe_files_under_classpaths_do_not_trigger_rebuilds
    watcher = build_watcher
    watcher.prime!
    @events.clear

    write("server_src/notes.md", "not a compiler input\n")
    assert_empty(watcher.poll_once(now: 6.0))
    assert_empty(@events)
  end

  # Both builds read the `app` classpath, as a generated app's server and
  # client builds share `src`. The Haxe dependency dump decides which target an
  # edit affects. The compile callbacks stand in for Haxe and write the dump.
  def test_dependency_dumps_rebuild_only_the_targets_that_read_the_edited_file
    write_shared_app
    deps = { server: %w[app/server/Server.hx app/shared/Hooks.hx], client: %w[app/client/Client.hx app/shared/Hooks.hx] }
    watcher = watcher_for([dumping_target(:server, "build-app.hxml", deps), dumping_target(:client, "build-app-client.hxml", deps)])
    watcher.prime!
    assert_equal(%i[server client], @events)

    assert_equal([:server], edit_and_poll(watcher, "app/server/Server.hx", 10.0))
    assert_includes(@out.string, "client does not read the changed files; not rebuilt.")
    assert_equal([:client], edit_and_poll(watcher, "app/client/Client.hx", 11.0))
    assert_equal(%i[server client], edit_and_poll(watcher, "app/shared/Hooks.hx", 12.0))
    # A module that neither build reads (a tool, a browser spec) rebuilds nothing.
    assert_empty(edit_and_poll(watcher, "app/tools/Tool.hx", 13.0))
    # A new module can be found by `--macro include`, and a data file can be
    # read by a macro without Haxe recording it: both rebuild every target.
    assert_equal(%i[server client], edit_and_poll(watcher, "app/added/Added.hx", 14.0))
    assert_equal(%i[server client], edit_and_poll(watcher, "app/schema.json", 15.0))
    FileUtils.rm_f(File.join(@root, "app", "client", "Client.hx"))
    watcher.poll_once(now: 16.0)
    assert_equal([:client], watcher.poll_once(now: 16.11), "a removed module rebuilds the targets that read it")
  end

  def test_a_failed_compile_rebuilds_its_target_for_every_change_until_it_succeeds
    write_shared_app
    deps = { server: %w[app/server/Server.hx], client: %w[app/client/Client.hx] }
    fail_server = false
    server = dumping_target(:server, "build-app.hxml", deps) { raise "typed server compile failed" if fail_server }
    watcher = watcher_for([server, dumping_target(:client, "build-app-client.hxml", deps)])
    watcher.prime!

    fail_server = true
    assert_equal([:server], edit_and_poll(watcher, "app/server/Server.hx", 20.0))
    assert_includes(@err.string, "server rebuild failed")
    # The fix can be in a file that the failed compile never got to read.
    fail_server = false
    assert_equal([:server], edit_and_poll(watcher, "app/tools/Tool.hx", 21.0))
    assert_empty(edit_and_poll(watcher, "app/tools/Tool.hx", 22.0), "a successful compile restores its dependency set")
  end

  # A warm server compile lists only the macro modules that it ran. The set is
  # the union of the session's dumps, and a served target rebuilds for every
  # module outside the app, where the compiler and the libraries live.
  def test_a_served_target_keeps_its_set_and_trusts_its_dump_only_inside_the_app
    write_shared_app
    write("lib_src/LibMacro.hx", "class LibMacro {}\n")
    write("lib_src/Other.hx", "class Other {}\n")
    write("build-app.hxml", "-cp app\n-cp lib_src\n-main server.Server\n")
    deps = { server: %w[app/server/Server.hx app/shared/Hooks.hx lib_src/LibMacro.hx] }
    served = watcher_for([dumping_target(:server, "build-app.hxml", deps, trusted_root: File.join(@root, "app"))])
    served.prime!
    deps[:server] = %w[app/server/Server.hx]

    assert_equal([:server], edit_and_poll(served, "app/shared/Hooks.hx", 30.0), "a smaller warm dump must not shrink the set")
    assert_equal([:server], edit_and_poll(served, "lib_src/Other.hx", 31.0), "a module outside the trusted root rebuilds a served target")
    assert_empty(edit_and_poll(served, "app/tools/Tool.hx", 32.0), "inside the trusted root the dump decides")

    direct = watcher_for([dumping_target(:server, "build-app.hxml", deps)])
    direct.prime!
    assert_empty(edit_and_poll(direct, "lib_src/Other.hx", 33.0), "a direct compile's dump decides everywhere")
  end

  def test_a_child_watcher_reads_the_dumps_of_the_runner_that_built_its_targets
    write_shared_app
    deps = { server: %w[app/server/Server.hx], client: %w[app/client/Client.hx] }
    server = dumping_target(:server, "build-app.hxml", deps)
    client = dumping_target(:client, "build-app-client.hxml", deps)
    runner = watcher_for([server, client])
    runner.save_baseline(baseline_path)
    runner.prime!
    @events.clear

    child = watcher_for([server, client])
    child.prime!(baseline: baseline_path)
    assert_empty(@events)
    assert_equal([:client], edit_and_poll(child, "app/client/Client.hx", 40.0))
  end

  # The runner saves its snapshot before its builds, so the child's first poll
  # finds every change since then, and the dumps still pick the targets.
  def test_a_child_watcher_finds_the_changes_since_the_runners_baseline
    write_shared_app
    deps = { server: %w[app/server/Server.hx], client: %w[app/client/Client.hx] }
    changes = {
      "an edited module" => [[:server], -> { write("app/server/Server.hx", "class Server { static var edited = 1; }\n") }],
      "a removed module" => [[:client], -> { FileUtils.rm_f(File.join(@root, "app", "client", "Client.hx")) }],
      "an added module" => [%i[server client], -> { write("app/added/Added.hx", "class Added {}\n") }],
      "a module that no target reads" => [[], -> { write("app/tools/Tool.hx", "class Tool { static var edited = 1; }\n") }],
    }
    changes.each do |label, (expected, change)|
      targets = [dumping_target(:server, "build-app.hxml", deps), dumping_target(:client, "build-app-client.hxml", deps)]
      runner = watcher_for(targets)
      runner.save_baseline(baseline_path)
      runner.prime!
      change.call

      child = watcher_for(targets)
      child.prime!(baseline: baseline_path)
      assert_empty(child.poll_once(now: 1.0), label)
      assert_equal(expected, child.poll_once(now: 1.11), label)
    end
  end

  def test_a_child_watcher_builds_every_target_without_a_usable_baseline
    build_watcher.save_baseline(baseline_path)
    saved = File.read(baseline_path)
    {
      "missing" => nil,
      "empty" => "",
      "truncated" => saved[0, saved.length / 2],
      "not an object" => "[]",
      "without the client target" => JSON.generate(JSON.parse(saved).slice("server")),
    }.each do |label, content|
      FileUtils.rm_f(baseline_path)
      File.write(baseline_path, content) if content
      @events.clear
      watcher = build_watcher
      watcher.prime!(baseline: baseline_path)
      assert_equal(%i[server client], @events, label)
      assert_empty(watcher.poll_once(now: 1.0), label)
    end
    assert_includes(@out.string, "No usable source snapshot from the runner; building every target.")
  end

  def test_a_baseline_that_cannot_be_written_is_reported_and_not_fatal
    write("blocked", "a file where the directory should be\n")
    build_watcher.save_baseline(File.join(@root, "blocked", "baseline.json"))
    assert_includes(@err.string, "Could not save the source snapshot")
  end

  def test_dependency_dump_reader_reads_module_and_dependency_lines_of_every_context
    dir = File.join(@root, "dump")
    assert_nil(HXRuby::DevelopmentWatcher.read_dependency_dump(dir))
    write("dump/cross/dependencies.dump", "/abs/Main.hx:\n\t/abs/Dep.hx\nrel/Other.hx:\n")
    write("dump/macro/dependencies.dump", "/abs/Macro.hx:\n")
    files = HXRuby::DevelopmentWatcher.read_dependency_dump(dir, root: @root)
    assert_equal(["/abs/Dep.hx", "/abs/Macro.hx", "/abs/Main.hx", File.join(@root, "rel", "Other.hx")], files.to_a.sort)
    assert_equal(["-D", "dump-dependencies", "-D", "dump_path=#{dir}"], HXRuby::DevelopmentWatcher.dependency_dump_args(dir))
  end

  # A generated app compiles its Haxe-authored tests with `--macro
  # include("test_haxe")`. Haxe looks for the package under every class path,
  # and the project root is always one, so no `-cp` line names the directory.
  def test_included_packages_under_the_project_root_are_watched
    write("test_haxe/models/TodoTest.hx", "package test_haxe.models; class TodoTest {}\n")
    write("app/Main.hx", "class Main {}\n")
    write("tests.hxml", "--macro include(\"test_haxe\")\n--macro haxe.macro.Compiler.include('specs.models', true)\n# --macro include(\"disabled\")\n")
    write("build-app.hxml", "-cp app\ntests.hxml\n--macro demo.Setup.run(\"test_other\")\n-main Main\n")
    write("build-app-client.hxml", "-cp app\n-main Main\n")
    deps = { server: %w[app/Main.hx test_haxe/models/TodoTest.hx], client: %w[app/Main.hx] }
    server = dumping_target(:server, "build-app.hxml", deps, trusted_root: @root)
    client = dumping_target(:client, "build-app-client.hxml", deps)
    assert_equal(%w[.haxerc app build-app.hxml specs/models test_haxe tests.hxml], relative_paths(server))
    assert_equal(%w[.haxerc app build-app-client.hxml], relative_paths(client))

    watcher = watcher_for([server, client])
    watcher.prime!
    assert_equal([:server], edit_and_poll(watcher, "test_haxe/models/TodoTest.hx", 50.0), "an edited test")
    assert_equal([:server], edit_and_poll(watcher, "test_haxe/models/UserTest.hx", 51.0), "an added test")
    assert_equal([:server], edit_and_poll(watcher, "specs/models/FirstSpec.hx", 52.0), "a package directory created later")
    FileUtils.rm_f(File.join(@root, "test_haxe", "models", "TodoTest.hx"))
    watcher.poll_once(now: 53.0)
    assert_equal([:server], watcher.poll_once(now: 53.11), "a removed test")
  end

  def test_missing_build_and_invalid_timing_fail_closed
    error = assert_raises(HXRuby::DevelopmentWatcher::Error) do
      build_target(:missing, "missing.hxml")
    end
    assert_includes(error.message, "Haxe build file does not exist")

    assert_raises(HXRuby::DevelopmentWatcher::Error) do
      HXRuby::DevelopmentWatcher.new(targets: [build_target(:server, "build.hxml")], interval: 0)
    end
    assert_raises(HXRuby::DevelopmentWatcher::Error) do
      HXRuby::DevelopmentWatcher.new(targets: [build_target(:server, "build.hxml")], debounce: -1)
    end
  end

  def test_packaged_rake_task_builds_once_then_stays_idle_until_each_target_changes
    fake_bin = File.join(@root, "fake-bin")
    task_log = File.join(@root, "haxe.log")
    process_log = File.join(@root, "watcher.log")
    FileUtils.mkdir_p(fake_bin)
    write("Rakefile", "require \"hxruby/tasks\"\n")
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      File.open(ENV.fetch("HXRUBY_TEST_WATCH_LOG"), "a") { |file| file.puts(ARGV.join(" ")) }
      if ARGV.first == "build-client.hxml" && File.exist?("fail-client")
        warn "synthetic client failure"
        exit 2
      end
    RUBY
    FileUtils.chmod(0o755, File.join(fake_bin, "haxe"))
    rake = Gem.bin_path("rake", "rake")
    environment = {
      "HXRUBY_TEST_WATCH_LOG" => task_log,
      # These tests own scheduling. The fake `haxe` cannot be a compile server;
      # test/compile_server_test.rb owns the managed-server lifecycle.
      "HXRUBY_NO_SERVER" => "1",
      "HXRUBY_WATCH_INTERVAL" => "0.05",
      "HXRUBY_WATCH_DEBOUNCE" => "0.02",
      "PATH" => [fake_bin, ENV.fetch("PATH", nil)].compact.join(File::PATH_SEPARATOR),
      "RUBYLIB" => [LIB_ROOT, ENV.fetch("RUBYLIB", nil)].compact.join(File::PATH_SEPARATOR),
    }
    pid = Process.spawn(environment, RbConfig.ruby, rake, "hxruby:watch:all", chdir: @root, out: process_log, err: process_log)

    wait_until("initial server/client watcher builds") { log_lines(task_log).length >= 2 }
    assert_equal(["build-client.hxml", "build.hxml"], build_files(task_log).sort)
    # Each watcher compile asks Haxe for its dependency dump, in a directory of
    # its own session and target.
    assert_match(%r{\Abuild\.hxml -D dump-dependencies -D dump_path=\S+/tmp/hxruby/deps/\w+/server\z}, log_lines(task_log).max)
    assert_match(%r{\Abuild-client\.hxml -D dump-dependencies -D dump_path=\S+/deps/\w+/client\z}, log_lines(task_log).min)
    sleep 0.2
    assert_equal(2, log_lines(task_log).length, "unchanged polling unexpectedly recompiled")

    write("server_src/ServerMain.hx", "class ServerMain { static var taskRevision = 1; }\n")
    wait_until("server-only watcher rebuild") { log_lines(task_log).length >= 3 }
    assert_equal("build.hxml", build_files(task_log)[2])

    write("fail-client", "1\n")
    write("client_src/ClientMain.hx", "class ClientMain { static var taskRevision = 1; }\n")
    wait_until("client-only watcher rebuild") { log_lines(task_log).length >= 4 }
    assert_equal("build-client.hxml", build_files(task_log)[3])
    wait_until("recoverable task failure output") do
      File.file?(process_log) && File.read(process_log).include?("client rebuild failed")
    end
    Process.kill(0, pid)

    FileUtils.rm_f(File.join(@root, "fail-client"))
    write("client_src/ClientMain.hx", "class ClientMain { static var taskRevision = 22; }\n")
    wait_until("client watcher recovery") { log_lines(task_log).length >= 5 }
    assert_equal("build-client.hxml", build_files(task_log)[4])
  ensure
    if pid
      begin
        Process.kill("INT", pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
        nil
      end
    end
  end

  def test_hxruby_dev_builds_both_targets_once_before_starting_rails_and_child_watcher
    fake_bin = File.join(@root, "fake-bin")
    rails_bin = File.join(@root, "bin")
    task_log = File.join(@root, "dev-haxe.log")
    FileUtils.mkdir_p(fake_bin)
    FileUtils.mkdir_p(rails_bin)
    write("Rakefile", "require \"hxruby/tasks\"\n")
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      File.open(ENV.fetch("HXRUBY_TEST_WATCH_LOG"), "a") { |file| file.puts(ARGV.join(" ")) }
    RUBY
    write("bin/rails", <<~RUBY)
      #!/usr/bin/env ruby
      exit 0
    RUBY
    FileUtils.chmod(0o755, File.join(fake_bin, "haxe"))
    FileUtils.chmod(0o755, File.join(rails_bin, "rails"))
    rake = Gem.bin_path("rake", "rake")
    environment = {
      "HXRUBY_TEST_WATCH_LOG" => task_log,
      # These tests own scheduling. The fake `haxe` cannot be a compile server;
      # test/compile_server_test.rb owns the managed-server lifecycle.
      "HXRUBY_NO_SERVER" => "1",
      "PATH" => [fake_bin, ENV.fetch("PATH", nil)].compact.join(File::PATH_SEPARATOR),
      "RAKE" => Shellwords.join([RbConfig.ruby, rake]),
      "RUBYLIB" => [LIB_ROOT, ENV.fetch("RUBYLIB", nil)].compact.join(File::PATH_SEPARATOR),
    }

    stdout, stderr, status = Open3.capture3(environment, RbConfig.ruby, rake, "hxruby:dev", chdir: @root)
    assert(status.success?, "hxruby:dev failed:\n#{stdout}\n#{stderr}")
    assert_equal(["build-client.hxml", "build.hxml"], build_files(task_log).sort)
    assert(log_lines(task_log).all? { |line| line.include?("-D dump-dependencies") }, "the initial builds must write the dumps that the child watcher reads")
    assert_includes(stdout, "HXRUBY_WATCH_SKIP_INITIAL=1")
    assert_includes(stdout, "hxruby:watch:all")
  end

  # The runner builds both targets, then starts the child watcher. The fake
  # compiler saves an edit during the client build: the child has not started,
  # so only the runner's snapshot can show the edit. The fake Rails server waits for the rebuild.
  def test_hxruby_dev_rebuilds_an_edit_saved_before_the_child_watcher_starts
    log, stdout, stderr, status = run_dev_with_client_build_hook(<<~RUBY)
      File.write("server_src/ServerMain.hx", "class ServerMain { static var savedInTheWindow = true; }")
    RUBY
    assert(status.success?, "hxruby:dev failed:\n#{stdout}\n#{stderr}")
    assert_equal(%w[build-client.hxml build.hxml], log.first(2).sort, "#{stdout}\n#{stderr}")
    assert_equal(%w[build.hxml], log.drop(2), "#{stdout}\n#{stderr}")
  end

  def test_hxruby_dev_builds_again_when_its_baseline_is_lost
    log, stdout, stderr, status = run_dev_with_client_build_hook(<<~RUBY, builds: 4)
      File.delete(*Dir.glob("tmp/hxruby/deps/*/baseline.json"))
    RUBY
    assert(status.success?, "hxruby:dev failed:\n#{stdout}\n#{stderr}")
    assert_equal(%w[build-client.hxml build.hxml] * 2, log.each_slice(2).flat_map(&:sort), "#{stdout}\n#{stderr}")
  end

  # Without a compile server both targets are direct. Their output still comes
  # as one block for each target, with the hint after the compiler errors. The
  # output is larger than a pipe holds.
  def test_direct_rebuilds_print_whole_blocks_with_hints
    log = run_fake_watcher(<<~RUBY) { |text| text.include?("server rebuild failed") && text.include?("client rebuild failed") }
      name = ARGV.first == "build.hxml" ? "server" : "client"
      if File.exist?("broken")
        2000.times { |index| warn "\#{name} line \#{index} \#{'x' * 60}" }
        warn "src/\#{name}.hx:4: characters 3-9 : Class<routes.Routes> has no field missingPath"
        exit 1
      end
      warn "\#{name}.hx:1: Warning : careful"
    RUBY
    %w[server client].each do |name|
      lines = log.lines(chomp: true)
      assert_includes(lines, "#{name}.hx:1: Warning : careful", "a warning of a successful build must be printed")
      first = lines.index("#{name} line 0 #{'x' * 60}")
      block = lines[first, 2003]
      assert(block.first(2000).all? { |line| line.start_with?("#{name} line ") }, "the output of the targets is mixed")
      assert_match(/\Asrc\/#{name}\.hx:4: .*missingPath\z/, block[2000])
      assert_match(/\A\[hxruby\] hint: src\/#{name}\.hx:4: `missingPath` is not a route helper\./, block[2001])
      assert_match(/\A\[hxruby:watch\] #{name} rebuild failed: haxe build(-client)?\.hxml failed with status 1\z/, block[2002])
    end
  end

  # The fake compiler starts a child, as the lix shim does. A signal that only
  # the watcher gets must end both compiles and their children.
  def test_a_stop_during_a_compile_leaves_no_compile_running
    %w[INT TERM].each do |signal|
      FileUtils.rm_f([File.join(@root, "pids"), File.join(@root, "broken")])
      log = run_fake_watcher(<<~RUBY, signal: signal) { log_lines(File.join(@root, "pids")).length == 4 }
        if File.exist?("broken")
          child = Process.spawn("sleep", "60")
          File.open("pids", "a") { |file| file.puts(Process.pid, child) }
          sleep 60
        end
      RUBY
      pids = log_lines(File.join(@root, "pids")).map(&:to_i)
      wait_until("the compiles to end after #{signal}") { pids.none? { |pid| process_running?(pid) } }
      refute_match(/rebuild failed/, log)
    end
  end

  private

  def compile_result(status, err)
    HXRuby::CompileServer::Result.new(mode: :direct, reason: "test", status: status, elapsed_ms: 1, out: "", err: err)
  end

  # Runs `hxruby:watch:all` with a fake compiler, creates the file `broken` and
  # edits the shared module, then stops the watcher when the block is true for
  # its log. Returns the log.
  def run_fake_watcher(script, signal: "TERM")
    log = File.join(@root, "watcher.log")
    write("Rakefile", "require \"hxruby/tasks\"\n")
    write("fake-bin/haxe", "#!/usr/bin/env ruby\n#{script}")
    write("build.hxml", "-cp server_src\nshared.hxml\n-main ServerMain\n")
    FileUtils.chmod(0o755, File.join(@root, "fake-bin", "haxe"))
    environment = {
      "HXRUBY_NO_SERVER" => "1",
      "PATH" => [File.join(@root, "fake-bin"), ENV.fetch("PATH", nil)].compact.join(File::PATH_SEPARATOR),
      "RUBYLIB" => [LIB_ROOT, ENV.fetch("RUBYLIB", nil)].compact.join(File::PATH_SEPARATOR),
    }
    pid = Process.spawn(environment, RbConfig.ruby, Gem.bin_path("rake", "rake"), "hxruby:watch:all", chdir: @root, out: log, err: %i[child out])
    wait_until("the first builds", timeout: 60) { File.read(log).include?("Watching server, client") }
    write("broken", "")
    write("shared/Shared.hx", "class Shared { static var signal = \"#{signal}\"; }\n")
    wait_until("the fake compiles", timeout: 60) { yield(File.read(log)) }
    Process.kill(signal, pid)
    Timeout.timeout(30) { Process.wait(pid) }
    pid = nil
    File.read(log)
  ensure
    if pid
      Process.kill("KILL", pid)
      Process.wait(pid)
    end
  end

  def process_running?(pid)
    Process.kill(0, pid)
    !`ps -o stat= -p #{pid}`.strip.start_with?("Z")
  rescue Errno::ESRCH
    false
  end

  # Runs `hxruby:dev` with a fake compiler that runs `hook` once, during the
  # first client build, and a fake Rails server that exits after one more
  # build. Returns the build files in compile order and the task result.
  def run_dev_with_client_build_hook(hook, builds: 3)
    task_log = File.join(@root, "dev-haxe.log")
    write("Rakefile", "require \"hxruby/tasks\"\n")
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      first_client_build = ARGV.first == "build-client.hxml" && !File.read("dev-haxe.log").include?("build-client.hxml")
      File.open("dev-haxe.log", "a") { |file| file.puts(ARGV.join(" ")) }
      if first_client_build
        #{hook}
      end
    RUBY
    write("bin/rails", <<~RUBY)
      #!/usr/bin/env ruby
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
      sleep 0.02 until File.readlines("dev-haxe.log").length >= #{builds} || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    RUBY
    write("dev-haxe.log", "")
    FileUtils.chmod(0o755, [File.join(@root, "fake-bin", "haxe"), File.join(@root, "bin", "rails")])
    rake = Gem.bin_path("rake", "rake")
    environment = {
      "HXRUBY_NO_SERVER" => "1",
      "PATH" => [File.join(@root, "fake-bin"), ENV.fetch("PATH", nil)].compact.join(File::PATH_SEPARATOR),
      "RAKE" => Shellwords.join([RbConfig.ruby, rake]),
      "RUBYLIB" => [LIB_ROOT, ENV.fetch("RUBYLIB", nil)].compact.join(File::PATH_SEPARATOR),
    }
    stdout, stderr, status = Open3.capture3(environment, RbConfig.ruby, rake, "hxruby:dev", chdir: @root)
    [build_files(task_log), stdout, stderr, status]
  end

  def baseline_path
    File.join(@root, "tmp", "deps", "baseline.json")
  end

  def relative_paths(target)
    target.paths.map { |path| path.delete_prefix("#{@root}/") }
  end

  def build_watcher
    watcher_for([
      build_target(:server, "build.hxml"),
      build_target(:client, "build-client.hxml"),
    ])
  end

  def watcher_for(targets)
    HXRuby::DevelopmentWatcher.new(targets: targets, interval: 0.01, debounce: 0.1, out: @out, err: @err)
  end

  def build_target(name, hxml, extra_paths: [], &compile)
    callback = compile || -> { @events << name }
    HXRuby::DevelopmentWatcher.target(
      name: name,
      hxml: hxml,
      root: @root,
      extra_paths: extra_paths,
      environment: @environment,
      compile: callback
    )
  end

  # A tree with one classpath that two builds share, plus a module that
  # neither reads.
  def write_shared_app
    write("app/server/Server.hx", "class Server {}\n")
    write("app/client/Client.hx", "class Client {}\n")
    write("app/shared/Hooks.hx", "class Hooks {}\n")
    write("app/tools/Tool.hx", "class Tool {}\n")
    write("build-app.hxml", "-cp app\n-main server.Server\n")
    write("build-app-client.hxml", "-cp app\n-main client.Client\n")
  end

  # A target whose compile writes a dependency dump of `deps[name]`, as Haxe
  # does for `-D dump-dependencies`. `deps` is read at each compile.
  def dumping_target(name, hxml, deps, trusted_root: nil, &before_compile)
    dump = File.join(@root, "tmp", "deps", name.to_s)
    compile = lambda do
      @events << name
      before_compile&.call
      lines = deps.fetch(name).map { |path| "#{File.join(@root, path)}:" }
      write("tmp/deps/#{name}/cross/dependencies.dump", "#{lines.join("\n")}\n")
    end
    HXRuby::DevelopmentWatcher.target(
      name: name, hxml: hxml, root: @root, environment: @environment, compile: compile,
      dependency_dump: dump, trusted_root: trusted_root
    )
  end

  # Gives the file a new modification time (and creates it when missing),
  # then runs the poll that sees it and the poll after the debounce.
  def edit_and_poll(watcher, relative_path, now)
    path = File.join(@root, relative_path)
    write(relative_path, "#{File.file?(path) ? File.read(path) : ''}// #{now}\n")
    File.utime(now.to_i + 1000, now.to_i + 1000, path)
    assert_empty(watcher.poll_once(now: now))
    watcher.poll_once(now: now + 0.11)
  end

  def build_files(path)
    log_lines(path).map { |line| line.split.first }
  end

  def write(relative_path, content)
    path = File.join(@root, relative_path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  def log_lines(path)
    File.file?(path) ? File.readlines(path, chomp: true) : []
  end

  def wait_until(label, timeout: 5)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until yield
      flunk("timed out waiting for #{label}") if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 0.02
    end
  end
end
