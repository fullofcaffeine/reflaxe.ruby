# frozen_string_literal: true

# Managed compile server of the RailsHx development watcher
# (`npm run test:compile-server`).
#
# Why this is a runtime test: the contract is process lifecycle. A watcher must
# compile through its own `haxe --wait` server, write the same files as a
# direct compile, fall back when the server dies, stay direct on request, and
# leave no server behind. Snapshots cannot see any of that.
#
# The checks count rebuild lines and compare output trees. They never compare
# times: the lane must pass on a loaded machine and on CI without a terminal.
# `npm run test:warm-server-parity` owns the wider question of whether warm
# output equals fresh output across adds, deletes and renames.

require "fileutils"
require "json"
require "minitest/autorun"
require "rbconfig"
require "shellwords"
require "stringio"
require "hxruby/compile_server"
require "hxruby/generators/app"

class CompileServerTest < Minitest::Test
  REPO_ROOT = File.expand_path("..", __dir__)
  LIB_ROOT = File.join(REPO_ROOT, "lib")
  FIXTURE = File.join(REPO_ROOT, "test", "warm_server_parity", "pure")
  # Inside the repository, so that the lix shim finds the pinned `.haxerc`.
  WORK_ROOT = File.join(REPO_ROOT, "test", ".generated", "compile_server")
  WAIT_SECONDS = Float(ENV.fetch("HXRUBY_COMPILE_SERVER_TEST_TIMEOUT", "600"))
  SERVER_LINE = /rebuilt the server target in \d+ ms \(server\)/
  CLIENT_SERVER_LINE = /rebuilt the client target in \d+ ms \(server\)/
  DIRECT_LINE = /rebuilt the server target in \d+ ms \(direct: ([^)]*)\)/

  def setup
    @app = File.join(WORK_ROOT, "#{name}-#{Process.pid}")
    FileUtils.rm_rf(@app)
    FileUtils.mkdir_p(File.join(@app, "src"))
    FileUtils.cp_r(Dir[File.join(FIXTURE, "*.hx")], File.join(@app, "src"))
    write("build.hxml", hxml("out"))
    write("build-direct.hxml", hxml("out_direct"))
    write("Rakefile", "require \"hxruby/tasks\"\n")
    @edit_clock = Time.now.to_i
    @server_pids = []
    @watcher = nil
  end

  def teardown
    stop_watcher
    %w[server client].each do |target|
      HXRuby::CompileServer.new(name: target, root: @app, args: ["build.hxml"], out: StringIO.new, err: StringIO.new).stop
    end
    @server_pids.each { |pid| kill_group(pid) }
    FileUtils.rm_rf(@app)
  end

  def test_watcher_compiles_through_its_server_falls_back_and_leaves_no_server_behind
    start_watcher
    wait_for_lines(SERVER_LINE, 1, "the first rebuild through the server")
    first = ownership
    assert(first["ready"], "the ownership file must record a ready server")
    assert_match(/\A\h{64}\z/, first["digest"])
    assert_same_as_direct_compile("the first server build")
    assert_equal("hello warm\nbase\n", run_output)

    edit("src/Greeter.hx", '"hello " + name', '"hi " + name.toUpperCase()')
    wait_for_lines(SERVER_LINE, 2, "the rebuild after an edit through the server")
    assert_same_as_direct_compile("the server build after an edit")
    assert_equal("hi WARM\nbase\n", run_output)
    assert_equal(first["pid"], ownership["pid"], "an app edit must not restart the server")

    # The server dies between two rebuilds. The next rebuild must still succeed.
    kill_group(first["pid"], "KILL")
    wait_until("the killed server to be gone") { !process_running?(first["pid"]) }
    edit("src/Greeter.hx", '"hi " + name.toUpperCase()', '"hey " + name')
    wait_for_lines(DIRECT_LINE, 1, "a direct rebuild after the server was killed")
    assert_includes(watcher_log, "Compile server unavailable for the server target")
    assert_same_as_direct_compile("the direct fallback build")
    assert_equal("hey warm\nbase\n", run_output)

    # The fallback restarts the server in the background; the session recovers.
    wait_until("the background restart") { ownership && ownership["ready"] && ownership["pid"] != first["pid"] }
    second = ownership
    edit("src/Greeter.hx", '"hey " + name', '"yo " + name')
    wait_for_lines(SERVER_LINE, 3, "a server rebuild after the background restart")
    assert_same_as_direct_compile("the server build after the restart")

    # A changed build file changes the digest: this rebuild is direct, and the
    # server that answered for the old configuration is replaced.
    File.write(File.join(@app, "build.hxml"), "#{hxml('out')}-D compile_server_test_marker\n")
    wait_for_lines(DIRECT_LINE, 2, "a direct rebuild after the build file changed")
    assert_match(/build configuration/, watcher_log.scan(DIRECT_LINE).last.first)
    wait_until("the restart for the new configuration") { ownership && ownership["ready"] && ownership["pid"] != second["pid"] }
    third = ownership
    refute_equal(second["digest"], third["digest"])
    refute(process_running?(second["pid"]), "the server of the old configuration must be stopped")

    stop_watcher
    [first, second, third].each do |state|
      refute(process_running?(state["pid"]), "server #{state['pid']} is still running after the watcher exited")
      refute(serving?(state["port"]), "port #{state['port']} still has a compile server after the watcher exited")
    end
    refute(File.exist?(ownership_file), "the ownership file must be removed on exit")
  end

  # `hxruby:install` compiles test_haxe/ through `--macro include("test_haxe")`.
  # The watcher follows that package, but it is an app source that no
  # `-cp` line names: an edit there must reach the running server, not replace it.
  def test_an_edit_in_an_included_package_keeps_the_server
    write("test_haxe/Probe.hx", "package test_haxe;\n\nclass Probe {\n\tpublic static function label():String\n\t\treturn \"one\";\n}\n")
    write("build.hxml", "#{hxml('out')}--macro include(\"test_haxe\")\n")
    start_watcher
    wait_for_lines(SERVER_LINE, 1, "the first rebuild through the server")
    first = ownership

    edit("test_haxe/Probe.hx", '"one"', '"two"')
    wait_for_lines(SERVER_LINE, 2, "the rebuild of the included package through the server")
    assert_equal([first["pid"], first["digest"]], [ownership["pid"], ownership["digest"]], "an included app package must not restart the server")
    refute_match(DIRECT_LINE, watcher_log)
    assert(Dir[File.join(@app, "out", "**", "*.rb")].any? { |path| File.read(path).include?('"two"') }, "the edit must reach the output")
  end

  # Haxe finds `words` in the app root without a class path line. The watcher
  # learns about it from the dependency dump, and about `added` from the edit
  # of the build file.
  def test_inputs_that_the_watcher_finds_while_it_runs_reach_the_server
    write("words/Word.hx", "package words;\n\nclass Word {\n\tpublic static function hello():String\n\t\treturn \"hello \";\n}\n")
    write("src/Greeter.hx", File.read(File.join(@app, "src", "Greeter.hx")).sub('"hello " + name', "words.Word.hello() + name"))
    start_watcher
    wait_for_lines(SERVER_LINE, 1, "the first rebuild through the server")
    first = ownership
    edit("words/Word.hx", '"hello "', '"hey "')
    wait_for_lines(SERVER_LINE, 2, "the rebuild of the imported root package")
    assert_equal("hey warm\nbase\n", run_output)
    assert_equal(first["pid"], ownership["pid"], "an app package must not restart the server")

    write("added/Registry.hx", File.read(File.join(@app, "src", "Registry.hx")).sub('"base"', '"added"'))
    %w[build.hxml build-direct.hxml].each { |build| write(build, "#{File.read(File.join(@app, build))}-cp added\n") }
    wait_for_lines(DIRECT_LINE, 1, "a direct rebuild after the build file changed")
    assert_equal("hey warm\nadded\n", run_output)
    wait_until("the restart for the new configuration") { ownership && ownership["ready"] && ownership["pid"] != first["pid"] }
    edit("added/Registry.hx", '"added"', '"edited"')
    wait_for_lines(SERVER_LINE, 3, "the rebuild of the added class path")
    assert_equal("hey warm\nedited\n", run_output)
    assert_same_as_direct_compile("the server build with the added class path")
    assert_equal([3, 1], [SERVER_LINE, DIRECT_LINE].map { |line| watcher_log.scan(line).length }, "each edit must rebuild once:\n#{watcher_log}")
  end

  # A watcher that rebuilds for a resource must get its new text from the
  # running server.
  def test_a_changed_resource_reaches_the_server_and_keeps_it
    write("banner.txt", "one")
    write("build.hxml", "#{hxml('out')}-r banner.txt@banner\n--macro Show.banner()\n")
    write("src/Show.hx", <<~HAXE)
      class Show {
        public static function banner() {
          haxe.macro.Context.onAfterTyping(_ -> Sys.println("banner: " + haxe.macro.Context.getResources()["banner"].toString()));
        }
      }
    HAXE
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: StringIO.new)
    assert(server.start)
    pid = ownership["pid"]
    %w[one two].each do |text|
      write("banner.txt", text)
      result = server.compile
      assert_equal([:server, 0], [result.mode, result.status], result.err)
      assert_includes(result.out + result.err, "banner: #{text}")
    end
    assert_equal(pid, ownership["pid"])
  ensure
    server&.stop
  end

  def test_opt_out_keeps_every_rebuild_direct_and_starts_no_server
    start_watcher({ "HXRUBY_NO_SERVER" => "1" })
    wait_for_lines(DIRECT_LINE, 1, "the first direct rebuild")
    edit("src/Greeter.hx", '"hello " + name', '"hi " + name')
    wait_for_lines(DIRECT_LINE, 2, "the direct rebuild after an edit")
    assert_equal(["HXRUBY_NO_SERVER is set"], watcher_log.scan(DIRECT_LINE).flatten.uniq)
    refute_match(SERVER_LINE, watcher_log)
    refute(File.exist?(ownership_file), "the opt-out must not create an ownership file")
    assert_equal("hi warm\nbase\n", run_output)
    stop_watcher
  end

  # `hxruby:dev` builds once before Rails starts. That build must warm the
  # server that the child watcher then uses, without a second server.
  def test_dev_runner_hands_its_warmed_server_to_the_child_watcher
    write_client_build
    write("bin/rails", "#!/usr/bin/env ruby\nsleep 3600\n")
    FileUtils.chmod(0o755, File.join(@app, "bin", "rails"))
    start_watcher({ "RAKE" => Shellwords.join([RbConfig.ruby, Gem.bin_path("rake", "rake")]) }, task: "hxruby:dev")

    wait_until("the initial dev builds through the servers") { watcher_log.match?(/\] built the server target in \d+ ms \(server\)/) && watcher_log.match?(/\] built the client target in \d+ ms \(server\)/) }
    wait_until("the child watcher") { watcher_log.include?("[hxruby:watch] Watching server, client") }
    warmed = ownership
    warmed_client = ownership("client")
    refute_match(/rebuilt the server target/, watcher_log, "the child watcher must not repeat the initial build")

    edit("src/Greeter.hx", '"hello " + name', '"hi " + name')
    wait_for_lines(SERVER_LINE, 1, "the child watcher's rebuild through the adopted server")
    assert_equal(warmed["pid"], ownership["pid"], "the child watcher must adopt the server of the initial build")
    edit("src/client/Boot.hx", '"ready"', '"served"')
    wait_for_lines(CLIENT_SERVER_LINE, 1, "the child watcher's client rebuild through the adopted server")
    assert_equal(warmed_client["pid"], ownership("client")["pid"], "the child watcher must adopt the client server of the initial build")
    assert_same_as_direct_compile("the dev runner's server build")

    stop_watcher
    wait_until("the adopted servers to stop") { !process_running?(warmed["pid"]) && !process_running?(warmed_client["pid"]) }
    refute(File.exist?(ownership_file), "the ownership file must be removed on exit")
  end

  # Each target has its own server. Genes writes a module only when it sees
  # its types for the first time in a server process, unless the `railshx.client`
  # library resets that, so the test deletes the output between two compiles.
  def test_the_client_target_has_its_own_server_and_writes_every_module
    write_client_build
    start_watcher(task: "hxruby:watch:all")
    wait_for_lines(CLIENT_SERVER_LINE, 1, "the first client build through its server")
    wait_until("the watcher") { watcher_log.include?("[hxruby:watch] Watching server, client") }
    client = ownership("client")
    server = ownership
    refute_equal(server["pid"], client["pid"], "the targets must not share a server")
    assert_match(%r{import .* from "railshx/client/Boot"}, File.read(File.join(@app, "app", "javascript", "railshx", "app.js")), "the importmap rewrite must follow a served compile")
    assert_same_client_as_direct_compile("the first client build")

    FileUtils.rm_rf(File.join(@app, "app", "javascript", "railshx"))
    edit("src/client/Boot.hx", '"ready"', '"served"')
    wait_for_lines(CLIENT_SERVER_LINE, 2, "the client rebuild through the server")
    assert_same_client_as_direct_compile("the client build after an edit")
    assert_equal(client["pid"], ownership("client")["pid"], "an app edit must not restart the client server")
    assert_equal(1, watcher_log.scan(SERVER_LINE).length, "a client edit must not rebuild the server target")

    # The client server dies: the rebuild is direct, and the Ruby server stays.
    kill_group(client["pid"], "KILL")
    wait_until("the killed client server to be gone") { !process_running?(client["pid"]) }
    edit("src/client/Boot.hx", '"served"', '"direct"')
    wait_for_lines(/rebuilt the client target in \d+ ms \(direct: /, 1, "the direct client rebuild")
    assert_same_client_as_direct_compile("the direct client fallback")
    assert_equal(server["pid"], ownership["pid"])
    wait_until("the background restart") { ownership("client") && ownership("client")["ready"] && ownership("client")["pid"] != client["pid"] }
    restarted = ownership("client")

    stop_watcher
    [server, restarted].each { |state| refute(process_running?(state["pid"]), "server #{state['pid']} is still running after the watcher exited") }
    refute(File.exist?(ownership_file("client")), "the ownership file must be removed on exit")
  end

  # A shared module calls a route helper that does not exist, so one edit breaks
  # both targets. Each server reports the error, and each block ends with its
  # hint and the result of its target. A warning of a good compile is printed.
  def test_served_errors_of_both_targets_get_hints_and_served_warnings_are_printed
    write_client_build
    write("src/routes/Routes.hx", "package routes;\n\nclass Routes {\n\tpublic static function todosPath():String\n\t\treturn \"/todos\";\n}\n")
    write("src/shared/Links.hx", "package shared;\n\nclass Links {\n\tpublic static function todos():String\n\t\treturn routes.Routes.todosPath();\n}\n")
    edit("src/client/Boot.hx", '"ready"', "shared.Links.todos()")
    write("extra.hxml", "--macro include(\"shared\")\n")
    write("build.hxml", "#{hxml('out')}extra.hxml\n")
    start_watcher(task: "hxruby:watch:all")
    wait_until("the watcher") { watcher_log.include?("[hxruby:watch] Watching server, client") }
    pids = [ownership["pid"], ownership("client")["pid"]]

    edit("src/shared/Links.hx", "todosPath", "missingPath")
    {
      "server" => "build.hxml", "client" => "build-client.hxml",
    }.each do |target, build|
      wait_for_lines(/#{target} rebuild failed/, 1, "the failed #{target} rebuild")
      assert_match(
        /^src\/shared\/Links\.hx:5: .*Routes> has no field missingPath.*\n(?:src.*\n)*\[hxruby\] hint: src\/shared\/Links\.hx:5: `missingPath` is not a route helper\..*\n\[hxruby:watch\] #{target} rebuild failed: haxe #{Regexp.escape(build)} failed with status 1$/,
        watcher_log
      )
    end
    assert_equal(2, watcher_log.scan("[hxruby] hint:").length)
    refute_match(DIRECT_LINE, watcher_log)
    assert_equal(pids, [ownership["pid"], ownership("client")["pid"]], "an error must not restart a server")

    write("src/shared/Warn.hx", "package shared;\n\nclass Warn {\n\tpublic static macro function careful()\n\t\t{ haxe.macro.Context.warning(\"served warning\", haxe.macro.Context.currentPos()); return macro null; }\n}\n")
    edit("src/shared/Links.hx", "return routes.Routes.missingPath();", "{ Warn.careful(); return routes.Routes.todosPath(); }")
    wait_for_lines(SERVER_LINE, 2, "the server rebuild after the fix")
    wait_for_lines(CLIENT_SERVER_LINE, 2, "the client rebuild after the fix")
    assert_equal(2, watcher_log.scan(/Warning : served warning/).length, watcher_log)
    stop_watcher
  end

  # An app that an old release generated has a `railshx.client.hxml` without the
  # macro that makes Genes write every module. Its client build stays direct.
  def test_a_client_build_without_the_library_macro_is_not_served
    write_client_build
    write("haxe_libraries/railshx.client.hxml", "-cp ${HXRUBY_GEM_ROOT}/std\n# --macro rails.macros.HotwireContractMacro.enable()\n")
    start_watcher(task: "hxruby:watch:client")
    direct = /rebuilt the client target in \d+ ms \(direct: the client build does not call rails\.macros\.HotwireContractMacro\.enable\(\)\)/
    wait_for_lines(direct, 1, "the direct client build")
    edit("src/client/Boot.hx", '"ready"', '"direct"')
    wait_for_lines(direct, 2, "the direct client rebuild")
    refute(File.exist?(ownership_file("client")), "no client server may start")
    assert_same_client_as_direct_compile("the direct client rebuild")
    stop_watcher
  end

  # Haxe compares file times in whole seconds. A file that is saved during a
  # compile, or right after it, can have the same second as the text that the
  # server read, as with an editor that formats on save.
  def test_a_second_save_in_the_same_second_reaches_the_server
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: StringIO.new)
    write("words/Word.hx", "package words;\n\nclass Word {\n\tpublic static function hello():String\n\t\treturn \"hello \";\n}\n")
    write("src/Greeter.hx", File.read(File.join(@app, "src", "Greeter.hx")).sub('"hello " + name', 'words.Word.hello() + name + ""'))
    # What the watcher tells the server about a package in the app root.
    server.read_directories = [File.join(@app, "words")]
    second = Time.now.to_i - 100
    sources = %w[src/Greeter.hx words/Word.hx].map { |path| File.join(@app, path) }
    sources.each { |source| File.utime(second, second, source) }
    assert(server.start)
    assert_equal(:server, server.compile.mode)

    { sources[0] => ['name + ""', 'name + "!"', "hello warm!\nbase\n"], sources[1] => ['"hello "', '"again "', "again warm!\nbase\n"] }.each do |source, (from, to, output)|
      File.write(source, File.read(source).sub(from, to))
      File.utime(second + 0.9, second + 0.9, source)
      # As if the last compile had run in the second of the two saves.
      File.write(ownership_file, JSON.generate(ownership.merge("served_from" => second + 0.1, "served_until" => second + 0.5)))
      assert_equal(:server, server.compile.mode)
      assert_equal(output, run_output)
    end
    assert_same_as_direct_compile("the second save")
  ensure
    server&.stop
  end

  # Someone deletes the project directory and makes it again, for example from
  # a backup. The running server has lost its working directory. Plain Haxe then
  # answers a compile with status 0 and without output, so the rebuild would
  # look good and change nothing. The health probe finds this out, and the
  # rebuild goes direct.
  def test_a_deleted_and_recreated_project_directory_does_not_hide_a_rebuild
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: StringIO.new)
    assert(server.start)
    assert_equal(:server, server.compile.mode)
    first = ownership

    backup = "#{@app}-backup"
    FileUtils.cp_r(@app, backup, preserve: true)
    FileUtils.rm_rf(@app)
    FileUtils.mv(backup, @app)
    assert_equal(first["pid"], ownership["pid"], "the ownership file must come back with the directory")
    assert(process_running?(first["pid"]), "the server must still run, or this test proves nothing")
    # `plain` is the answer of Haxe itself, which the probe protects against.
    plain = File.join(@app, "plain.log")
    assert(system("haxe", "--connect", first["port"].to_s, "build.hxml", chdir: @app, out: plain, err: plain))
    assert_empty(File.read(plain).strip, "Haxe reports this fault now; the probe is no longer the only protection")

    edit("src/Greeter.hx", '"hello " + name', '"again " + name')
    result = server.compile
    assert_equal([:direct, "the compile server did not answer the health probe"], [result.mode, result.reason])
    assert_equal("again warm\nbase\n", run_output)

    wait_until("the background restart") { ownership && ownership["ready"] && ownership["pid"] != first["pid"] }
    refute(process_running?(first["pid"]), "the server without a directory must be stopped")
    edit("src/Greeter.hx", '"again " + name', '"back " + name')
    assert_equal(:server, server.compile.mode)
    assert_equal("back warm\nbase\n", run_output)
  ensure
    FileUtils.rm_rf("#{@app}-backup")
    server&.stop
  end

  # The repository todoapp watcher is a Node process. It uses the same
  # lifecycle through this command line.
  def test_command_line_serves_falls_back_and_stops
    # Stands in for compiler sources that are not on a classpath of this build.
    write("compiler_stub/Stub.hx", "class Stub {}\n")
    # The owner stands in for the Node watcher. A restart refuses when its
    # owner is gone, so ending it bounds every restart of this test.
    owner = Process.spawn(RbConfig.ruby, "-e", "sleep 3600")
    config = {
      "name" => "server", "root" => @app, "args" => ["build.hxml"], "session" => "cli-test", "owner_pid" => owner,
      "identity_paths" => ["compiler_stub"],
    }
    result_file = File.join(@app, "result.json")
    cli = lambda do |action, *extra|
      system(RbConfig.ruby, File.join(LIB_ROOT, "hxruby", "compile_server.rb"), action, "--config", JSON.generate(config), *extra, chdir: @app)
    end

    assert(cli.call("start"))
    state = ownership
    assert(state && state["ready"], "start must leave a ready server")
    assert(cli.call("compile", "--result", result_file))
    assert_equal("server", JSON.parse(File.read(result_file)).fetch("label"))
    assert_same_as_direct_compile("the command-line server build")

    # The Node watcher reads these keys; a hint goes to the error stream.
    write("src/routes/Routes.hx", "package routes;\n\nclass Routes {}\n")
    edit("src/Greeter.hx", '"hello "', "routes.Routes.missingPath()")
    errors = File.join(@app, "errors.log")
    refute(system(RbConfig.ruby, File.join(LIB_ROOT, "hxruby", "compile_server.rb"), "compile", "--config", JSON.generate(config), "--result", result_file, chdir: @app, err: errors))
    assert_equal({ "mode" => "server", "reason" => nil, "status" => 1, "label" => "server" }, JSON.parse(File.read(result_file)).except("elapsed_ms"))
    assert_match(/has no field missingPath\n(?:.*\n)*\[hxruby\] hint: src\/Greeter\.hx:\d+: `missingPath`/, File.read(errors))
    edit("src/Greeter.hx", "routes.Routes.missingPath()", '"hello "')

    # A changed compiler source changes the digest: direct now, a new server next.
    edit("compiler_stub/Stub.hx", "class Stub {}", "class Stub { static var changed = true; }")
    assert(cli.call("compile", "--result", result_file))
    changed = JSON.parse(File.read(result_file))
    assert_equal("direct", changed.fetch("mode"))
    assert_match(/compiler sources changed/, changed.fetch("reason"))
    wait_until("the restart after the compiler change") { ownership && ownership["ready"] && ownership["pid"] != state["pid"] }
    refute(process_running?(state["pid"]), "the server of the old compiler must be stopped")
    state = ownership
    assert(cli.call("compile", "--result", result_file))
    assert_equal("server", JSON.parse(File.read(result_file)).fetch("label"))

    kill_group(state["pid"], "KILL")
    wait_until("the killed server to be gone") { !process_running?(state["pid"]) }
    assert(cli.call("compile", "--result", result_file))
    fallback = JSON.parse(File.read(result_file))
    assert_equal("direct", fallback.fetch("mode"))
    assert_match(/gone|not answer|not running/, fallback.fetch("reason"))

    # `--start` waits for a ready server, so the first compile of a watcher is served.
    assert(cli.call("compile", "--start", "--result", result_file))
    assert_equal("server", JSON.parse(File.read(result_file)).fetch("label"))

    # The restart after a fallback that comes right before `stop`.
    state = ownership
    kill_group(state["pid"], "KILL")
    wait_until("the killed server to be gone") { !process_running?(state["pid"]) }
    assert(cli.call("compile", "--result", result_file))
    assert(cli.call("stop"))
    refute(File.exist?(ownership_file))
    # `stop` marked the session, so the restart of the fallback must not bring a server back.
    sleep(2)
    restarted = ownership
    @server_pids << restarted["pid"] if restarted
    assert_nil(restarted, "a background restart started a server after stop")
  ensure
    if owner
      Process.kill("KILL", owner)
      Process.wait(owner)
    end
  end

  def test_a_leftover_server_is_killed_only_when_the_ownership_file_proves_it
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: StringIO.new)
    FileUtils.mkdir_p(File.dirname(server.state_file))

    # A live process that reuses the recorded pid but is not `--wait <port>`.
    stranger = Process.spawn(RbConfig.ruby, "-e", "sleep 120", pgroup: true)
    @server_pids << stranger
    File.write(server.state_file, JSON.generate("pid" => stranger, "port" => 45_678, "ready" => true))
    server.stop
    assert(process_running?(stranger), "a process that the ownership file does not prove must survive")
    refute(File.exist?(server.state_file))

    # A process whose command line is `... --wait <recorded port>`.
    ours = Process.spawn(RbConfig.ruby, "-e", "sleep 120", "--", "--wait", "45678", pgroup: true)
    @server_pids << ours
    Process.detach(ours)
    wait_until("the stand-in server command line") { `ps -o command= -p #{ours}`.include?("--wait 45678") }
    File.write(server.state_file, JSON.generate("pid" => ours, "port" => 45_678, "ready" => true))
    server.stop
    # The signal is asynchronous: an exiting process can still be listed for a moment (state E on
    # macOS), so wait for it to go instead of checking once.
    wait_until("a proven leftover server must be killed") { !process_running?(ours) }
  ensure
    kill_group(stranger) if stranger
  end

  def test_a_haxe_that_cannot_serve_still_compiles_directly
    fake_bin = File.join(@app, "fake-bin")
    log = File.join(@app, "fake-haxe.log")
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      File.open(#{log.inspect}, "a") { |file| file.puts(ARGV.join(" ")) }
      exit(ARGV.first == "--wait" ? 3 : 0)
    RUBY
    FileUtils.chmod(0o755, File.join(fake_bin, "haxe"))
    err = StringIO.new
    environment = ENV.to_h.merge("PATH" => [fake_bin, ENV.fetch("PATH")].join(File::PATH_SEPARATOR))
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: err, environment: environment)

    refute(server.start, "start must report that no server is available")
    assert_includes(err.string, "did not start")
    result = server.compile
    assert_equal(:direct, result.mode)
    assert(result.success?)
    assert_equal("the compile server is not running", result.reason)
    assert_includes(File.readlines(log, chomp: true), "build.hxml")
    assert_equal(1, err.string.scan("Compile server unavailable").length, "a fallback prints one line")
  ensure
    server&.stop
  end

  # A Haxe whose `--wait` always fails must not cost a server start on every
  # rebuild: after MAX_CONSECUTIVE_FAILURES failed starts the session says so
  # once and stays direct.
  def test_a_session_gives_up_after_repeated_failed_starts_and_says_so_once
    fake_bin = File.join(@app, "fake-bin")
    log = File.join(@app, "fake-haxe.log")
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      File.open(#{log.inspect}, "a") { |file| file.puts(ARGV.join(" ")) }
      exit(ARGV.first == "--wait" ? 3 : 0)
    RUBY
    FileUtils.chmod(0o755, File.join(fake_bin, "haxe"))
    err = StringIO.new
    environment = ENV.to_h.merge("PATH" => [fake_bin, ENV.fetch("PATH")].join(File::PATH_SEPARATOR))
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: err, environment: environment)
    starts = -> { File.file?(log) ? File.readlines(log, chomp: true).count { |line| line.start_with?("--wait") } : 0 }
    limit = HXRuby::CompileServer::MAX_CONSECUTIVE_FAILURES

    refute(server.start)
    (limit - 1).times do |attempt|
      assert_equal(:direct, server.compile.mode)
      # Each fallback restarts the server in a background process; wait for it.
      wait_until("background start #{attempt + 2}") { server.status["consecutive_failures"] == attempt + 2 }
    end
    assert_equal(limit, starts.call)

    results = Array.new(3) { server.compile }
    assert(results.all? { |result| result.mode == :direct && result.success? })
    assert_equal(["the compile server failed #{limit} times in a row"], results.map(&:reason).uniq)
    sleep(1)
    assert_equal(limit, starts.call, "a session that gave up must not start another server")
    assert_equal(1, err.string.scan("failed #{limit} times in a row; every rebuild").length, "the give-up line is printed once")
    refute(server.start, "start refuses after the session gave up")

    # A new session (the next watcher run) tries again.
    other = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], session: "next", out: StringIO.new, err: StringIO.new, environment: environment)
    refute(other.start)
    assert_equal(limit + 1, starts.call)
    other.stop
  ensure
    server&.stop
  end

  # The deadline of a served compile ends the whole process group (the lix shim
  # starts the real compiler as a child). What the compile printed is kept.
  def test_a_compile_that_does_not_end_is_stopped_with_its_children
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      require "socket"
      if ARGV.first == "--wait"
        server = TCPServer.new("127.0.0.1", Integer(ARGV[1]))
        loop { server.accept.close }
      elsif ARGV.include?("-version")
        puts "4.3.7"
      elsif ARGV.include?("--connect")
        warn "partial output"
        File.write("compile.pids", [Process.pid, Process.spawn("sleep", "120")].join(" "))
        sleep 120
      end
    RUBY
    FileUtils.chmod(0o755, File.join(@app, "fake-bin", "haxe"))
    err = StringIO.new
    environment = ENV.to_h.merge("PATH" => [File.join(@app, "fake-bin"), ENV.fetch("PATH")].join(File::PATH_SEPARATOR), "HXRUBY_SERVER_COMPILE_TIMEOUT" => "3")
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build.hxml"], out: StringIO.new, err: err, environment: environment)

    assert(server.start)
    result = server.compile
    assert_equal([:direct, "the compile server did not finish in time", 0], [result.mode, result.reason, result.status])
    assert_match(/\Apartial output\n\[hxruby\] Compile server unavailable/, err.string)
    pids = File.read(File.join(@app, "compile.pids")).split.map(&:to_i)
    wait_until("the stopped compile to be gone") { pids.none? { |pid| process_running?(pid) } }
  ensure
    server&.stop
  end

  # With plain Haxe, haxelib resolves a `-lib` on each compile, so the library
  # classpaths are not in the arguments. The digest must still see an edit in
  # a library, as it sees one in the compiler sources.
  def test_haxelib_library_classpaths_are_in_the_digest_with_plain_haxe
    fake_bin = File.join(@app, "fake-bin")
    library = File.join(@app, "haxelib-repo", "mylib", "src")
    write("haxelib-repo/mylib/src/MyLib.hx", "class MyLib {}\n")
    write("build-lib.hxml", "-lib mylib:1.0.0\n-cp src\n-main Main\n")
    write("fake-bin/haxelib", <<~RUBY)
      #!/usr/bin/env ruby
      exit 1 unless ARGV == ["path", "mylib"]
      puts #{library.inspect}
      puts "-D mylib=1.0.0"
    RUBY
    # Serves like `haxe --wait`: listens on the port and answers the probe.
    write("fake-bin/haxe", <<~RUBY)
      #!/usr/bin/env ruby
      require "socket"
      if ARGV.first == "--wait"
        server = TCPServer.new("127.0.0.1", Integer(ARGV[1]))
        loop { server.accept.close }
      end
      puts "4.3.7" if ARGV.include?("-version")
    RUBY
    %w[haxe haxelib].each { |command| FileUtils.chmod(0o755, File.join(fake_bin, command)) }
    environment = ENV.to_h.merge("PATH" => [fake_bin, ENV.fetch("PATH")].join(File::PATH_SEPARATOR))
    server = HXRuby::CompileServer.new(name: "server", root: @app, args: ["build-lib.hxml"], out: StringIO.new, err: StringIO.new, environment: environment)

    assert(server.start)
    state = ownership
    assert_equal("haxe on PATH", state["launcher"]["kind"])
    assert_equal([library], state["launcher"]["library_classpaths"])
    assert_equal(:server, server.compile.mode)

    edit("haxelib-repo/mylib/src/MyLib.hx", "class MyLib {}", "class MyLib { static var changed = true; }")
    changed = server.compile
    assert_equal(:direct, changed.mode)
    assert_equal(HXRuby::CompileServer::CHANGED_REASON, changed.reason)
  ensure
    server&.stop
  end

  private

  def hxml(output)
    <<~HXML
      -D ruby_output=#{output}
      -D reflaxe_runtime
      -cp #{File.join(REPO_ROOT, 'src')}
      -cp src
      -cp #{File.join(REPO_ROOT, 'vendor', 'reflaxe', 'src')}
      --macro reflaxe.ruby.CompilerBootstrap.Start()
      --macro reflaxe.ruby.CompilerInit.Start()
      -main Main
    HXML
  end

  # The client files that `hxruby:install` writes, with a second module.
  def write_client_build
    generator = HXRuby::Generators::App.allocate
    write(".haxerc", generator.send(:render_haxerc))
    write("haxe_libraries/railshx.client.hxml", generator.send(:render_railshx_client_hxml))
    write("haxe_libraries/genes.hxml", generator.send(:render_genes_hxml))
    write("haxe_libraries/helder.set.hxml", generator.send(:render_helder_set_hxml))
    generator.instance_variable_set(:@source_dir, "src")
    write("build-client.hxml", generator.send(:render_client_build))
    write("src/client/Boot.hx", "package client;\n\nclass Boot {\n\tstatic function main():Void {\n\t\tjs.Browser.console.log(Label.of(\"ready\"));\n\t}\n}\n")
    write("src/client/Label.hx", "package client;\n\nclass Label {\n\tpublic static function of(value:String):String {\n\t\treturn \"client \" + value;\n\t}\n}\n")
  end

  # `hxruby:compile:client` is the direct client compile of an app.
  def assert_same_client_as_direct_compile(label)
    output = File.join(@app, "app", "javascript", "railshx")
    watched = tree(output)
    FileUtils.rm_rf(output)
    log = File.join(@app, "direct-client.log")
    assert(system({ "RUBYLIB" => LIB_ROOT }, RbConfig.ruby, Gem.bin_path("rake", "rake"), "hxruby:compile:client", chdir: @app, out: log, err: log), File.read(log))
    direct = tree(output)
    assert_includes(direct.keys, "client/Label.js.map")
    assert_equal(direct.keys, watched.keys, "#{label}: the file set differs from a direct compile")
    direct.each { |path, content| assert_equal(content, watched[path], "#{label}: #{path} differs from a direct compile") }
  end

  def write(relative_path, content)
    path = File.join(@app, relative_path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  # Each edit gets a later modification time than the one before, because the
  # compile server and the watcher both compare file times.
  def edit(relative_path, from, to)
    path = File.join(@app, relative_path)
    before = File.read(path)
    raise "#{relative_path} does not contain #{from.inspect}" unless before.include?(from)

    File.write(path, before.sub(from, to))
    @edit_clock = [@edit_clock + 2, Time.now.to_i].max
    File.utime(@edit_clock, @edit_clock, path)
  end

  def start_watcher(extra_environment = {}, task: "hxruby:watch")
    @watcher_log = File.join(@app, "watcher.log")
    environment = {
      "HXRUBY_NO_SERVER" => nil,
      "HXRUBY_COMPILE_SERVER_SESSION" => nil,
      "RUBYLIB" => [LIB_ROOT, ENV.fetch("RUBYLIB", nil)].compact.join(File::PATH_SEPARATOR),
    }.merge(extra_environment)
    @watcher = Process.spawn(
      environment, RbConfig.ruby, Gem.bin_path("rake", "rake"), task,
      chdir: @app, in: File::NULL, out: @watcher_log, err: %i[child out], pgroup: true
    )
  end

  # SIGTERM is what `hxruby:dev` sends to its child watcher.
  def stop_watcher
    return unless @watcher

    pid = @watcher
    @watcher = nil
    Process.kill("TERM", pid)
    Timeout.timeout(60) { Process.wait(pid) }
  rescue Errno::ESRCH, Errno::ECHILD
    nil
  rescue Timeout::Error
    kill_group(pid, "KILL")
    flunk("the watcher did not exit after SIGTERM:\n#{watcher_log}")
  end

  def watcher_log
    File.file?(@watcher_log.to_s) ? File.read(@watcher_log) : ""
  end

  def ownership_file(target = "server")
    File.join(@app, "tmp", "hxruby", "compile-server-#{target}.json")
  end

  def ownership(target = "server")
    state = JSON.parse(File.read(ownership_file(target)))
    @server_pids << state["pid"] unless @server_pids.include?(state["pid"])
    state
  rescue Errno::ENOENT, JSON::ParserError
    nil
  end

  def wait_for_lines(pattern, count, label)
    wait_until(label) do
      flunk("the watcher exited while waiting for #{label}:\n#{watcher_log}") if @watcher && Process.wait(@watcher, Process::WNOHANG)
      watcher_log.scan(pattern).length >= count
    end
  end

  def wait_until(label)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + WAIT_SECONDS
    until yield
      flunk("timed out waiting for #{label}:\n#{watcher_log}") if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep(0.1)
    end
  end

  def process_running?(pid)
    Process.kill(0, pid)
    !`ps -o stat= -p #{pid}`.strip.start_with?("Z")
  rescue Errno::ESRCH
    false
  rescue Errno::EPERM
    true
  end

  def serving?(port)
    !`ps -A -o command=`.lines.grep(/--wait #{port}\b/).empty?
  end

  def kill_group(pid, signal = "KILL")
    Process.kill(signal, -pid)
  rescue Errno::ESRCH, Errno::EPERM
    nil
  end

  def run_output
    IO.popen([RbConfig.ruby, File.join(@app, "out", "run.rb")], &:read)
  end

  def assert_same_as_direct_compile(label)
    FileUtils.rm_rf(File.join(@app, "out_direct"))
    output = IO.popen(["haxe", "build-direct.hxml"], chdir: @app, err: %i[child out], &:read)
    assert($?.success?, "the direct comparison compile failed:\n#{output}")
    watched = tree(File.join(@app, "out"))
    direct = tree(File.join(@app, "out_direct"))
    assert_equal(direct.keys, watched.keys, "#{label}: the file set differs from a direct compile")
    direct.each { |path, content| assert_equal(content, watched[path], "#{label}: #{path} differs from a direct compile") }
  end

  def tree(directory)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: directory).sort.each_with_object({}) do |path, files|
      full = File.join(directory, path)
      next unless File.file?(full)

      files[path] = path == "_GeneratedFiles.json" ? normalized_file_list(full) : File.binread(full)
    end
  end

  # Reflaxe counts the builds of one output directory in `id`.
  def normalized_file_list(path)
    data = JSON.parse(File.read(path))
    data["id"] = 0
    data["filesGenerated"] = data["filesGenerated"].sort
    JSON.generate(data)
  end
end
