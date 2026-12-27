# frozen_string_literal: true

require "rake"
require "fileutils"
require "json"
require "open3"
require "shellwords"
require "tempfile"
require "digest"
require "hxruby/compile_server"
require "hxruby/development_watcher"
require "hxruby/diagnostic_hints"
require "hxruby/diagnostics"
require "hxruby/haxe_libraries"
require "hxruby/generators/adopt"
require "hxruby/generators/app"
require "hxruby/generators/common"
require "hxruby/generators/controller"
require "hxruby/generators/mailer"
require "hxruby/generators/routes"
require "hxruby/generators/routes_parity"
require "hxruby/generators/translations"
require "hxruby/generators/scaffold"
require "hxruby/generators/template"
require "hxruby/generators/test"
require "hxruby/generators/test_adapter"
require "hxruby/importmap_imports"
require "hxruby/model_contracts"
require "hxruby/support_matrix"
require "hxruby/version"

module HXRuby
  module Tasks
    extend Rake::DSL

    module_function

    def install
      return if @installed

      namespace :hxruby do
        desc "Compile Haxe sources with HXRUBY_HXML or build.hxml"
        task :compile do
          with_output_format("hxruby:compile") { compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml")) }
        end

        namespace :compile do
          desc "Compile Haxe-authored JavaScript with HXRUBY_CLIENT_HXML or build-client.hxml"
          task :client do
            with_output_format("hxruby:compile:client") { compile_client_haxe(ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml")) }
          end
        end

        desc "Compile once, then rebuild server Haxe only when checked inputs change"
        task :watch do
          watch_projects([:server])
        end

        namespace :watch do
          desc "Compile once, then rebuild client Haxe only when checked inputs change"
          task :client do
            watch_projects([:client])
          end

          desc "Compile once, then coordinate change-aware server and client rebuilds"
          task :all do
            watch_projects(%i[server client])
          end
        end

        desc "Build RailsHx server/client once, then run Rails with one coordinated watcher"
        task :dev do
          start_with_watch
        end

        desc "Compile RailsHx server artifacts, then run a Rails task. Use TASK=db:migrate ARGS='...'"
        task :rails do
          task_name = ENV["TASK"] || abort("TASK is required, for example: bundle exec rake hxruby:rails TASK=db:migrate")
          compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
          compile_client_haxe(ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml")) if truthy?(ENV["CLIENT"])
          rails([task_name, *Shellwords.split(ENV.fetch("ARGS", ""))])
        end

        namespace :db do
          desc "Compile RailsHx migration artifacts, then run Rails db:migrate"
          task :migrate do
            compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
            rails(["db:migrate"])
          end

          desc "Compile RailsHx migration artifacts, then run Rails db:prepare"
          task :prepare do
            compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
            rails(["db:prepare"])
          end

          desc "Compile RailsHx migration artifacts, then run Rails db:rollback"
          task :rollback do
            compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
            rails(["db:rollback", *Shellwords.split(ENV.fetch("ARGS", ""))])
          end
        end

        desc "Compile RailsHx server/client artifacts, then run Rails tests"
        task :test do
          compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
          compile_client_haxe(ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml"))
          test_adapter = HXRuby::Generators::TestAdapter.resolve(ENV.fetch("HXRUBY_TEST_ADAPTER", "minitest"), root: Dir.pwd)
          if HXRuby::Generators::TestAdapter.rspec?(test_adapter)
            rspec(Shellwords.split(ENV.fetch("ARGS", "")))
          else
            rails(["test", *Shellwords.split(ENV.fetch("ARGS", ""))])
          end
        end

        desc "Compile RailsHx server/client artifacts and start Rails. Use WATCH=1 for the development watcher"
        task :start, [:mode] do |_task, args|
          if truthy?(ENV["WATCH"]) || args[:mode] == "watch"
            start_with_watch
          else
            compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
            compile_client_haxe(ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml"))
            rails(["server"])
          end
        end

        namespace :start do
          desc "Compile RailsHx once, then run Rails and one coordinated Haxe watcher"
          task :watch do
            start_with_watch
          end
        end

        desc "Generate Haxe route externs from Rails routes. MODE=rails-owned|haxe-owned|auto"
        task :routes do
          sync_routes
        end

        desc "Compare the locale files with each other: missing keys, plural forms and values. STRICT=1 fails when it finds something"
        task :translations do
          check_translations
        end

        desc "Compare the extern models of the Haxe code with the models of the app. STRICT=1 fails when it finds something"
        task :models do
          check_models
        end

        desc "Check RailsHx local environment, build files, manifests, and configured output roots"
        task :doctor do
          with_output_format("hxruby:doctor") { doctor }
        end

        desc "Add Haxe positions to a Ruby backtrace from standard input. FORMAT=json for one JSON document"
        task :trace do
          trace
        end

        desc "Compile RailsHx artifacts and syntax-check generated Ruby. CLIENT=1 ROUTES=1 ZEITWERK=1 for optional gates; FORMAT=json for one JSON document"
        task :check do
          with_output_format("hxruby:check") { check }
        end

        desc "Remove only RailsHx compiler output listed in the manifest; keep scaffolded sources and config. ROOT=. by default; DRY_RUN=1 lists without deleting"
        task :clean do
          clean
        end

        desc "Compile RailsHx server/client artifacts and run production Rails checks"
        task :production do
          compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
          compile_client_haxe(ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml"))
          rails(["zeitwerk:check"], env: production_env)
          rails(["assets:precompile"], env: production_env)
        end

        namespace :gen do
          desc "Generate RailsHx app/adoption files in a Rails app"
          task :app do
            args = []
            args += ["--name", ENV["NAME"]] if ENV["NAME"]
            args += ["--source", ENV["SOURCE"]] if ENV["SOURCE"]
            args += ["--main", ENV["MAIN"]] if ENV["MAIN"]
            args += ["--rails-output-root", ENV["RAILS_OUTPUT_ROOT"]] if ENV["RAILS_OUTPUT_ROOT"]
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::App.run(args) }
          end

          desc "Generate Haxe route externs from Rails routes"
          task :routes do
            output = ENV.fetch("OUTPUT", "src_haxe/routes/Routes.hx")
            package_name = ENV.fetch("PACKAGE", "routes")
            class_name = ENV.fetch("CLASS", "Routes")
            routes = capture_rails_routes
            generate { HXRuby::Generators::Routes.run(route_generator_args(output, package_name, class_name), input: routes) }
          end

          desc "Generate typed Haxe texts from config/locales. LOCALE=de GEMS=devise,rails-i18n for more"
          task :translations do
            args = ["--output", ENV.fetch("OUTPUT", HXRuby::Generators::Translations::DEFAULT_OUTPUT), "--root", Dir.pwd]
            { "PACKAGE" => "--package", "CLASS" => "--class", "PATHS" => "--paths", "GEMS" => "--gems", "LOCALE" => "--locale" }.each do |name, option|
              args += [option, ENV[name]] if ENV[name]
            end
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Translations.run(args) }
          end

          desc "Generate a typed RailsHx controller and optional HHX views"
          task :controller do
            controller = ENV["CONTROLLER"] || abort("CONTROLLER is required, for example: rake hxruby:gen:controller CONTROLLER=Todos ACTIONS=index,show")
            args = [controller]
            args.concat(ENV.fetch("ACTIONS", "").split(",").map(&:strip).reject(&:empty?))
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args += ["--haxe-dir", ENV["HAXE_DIR"]] if ENV["HAXE_DIR"]
            args += ["--package", ENV["PACKAGE"]] if ENV["PACKAGE"]
            args += ["--model", ENV["MODEL"]] if ENV["MODEL"]
            args += ["--fields", ENV["FIELDS"]] if ENV["FIELDS"]
            args += ["--routes", ENV["ROUTES"]] if ENV["ROUTES"]
            args << "--templates" if truthy?(ENV["TEMPLATES"])
            args << "--rails-views" if truthy?(ENV["RAILS_VIEWS"])
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Controller.run(args) }
          end

          desc "Generate a typed RailsHx ActionMailer, HHX templates, preview, and test"
          task :mailer do
            mailer = ENV["MAILER"] || abort("MAILER is required, for example: rake hxruby:gen:mailer MAILER=UserMailer ACTION=welcome")
            args = [mailer]
            args << ENV.fetch("ACTION", "welcome")
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args += ["--haxe-dir", ENV["HAXE_DIR"]] if ENV["HAXE_DIR"]
            args += ["--package", ENV["PACKAGE"]] if ENV["PACKAGE"]
            args += ["--views-dir", ENV["VIEWS_DIR"]] if ENV["VIEWS_DIR"]
            args += ["--views-package", ENV["VIEWS_PACKAGE"]] if ENV["VIEWS_PACKAGE"]
            args += ["--previews-dir", ENV["PREVIEWS_DIR"]] if ENV["PREVIEWS_DIR"]
            args += ["--previews-package", ENV["PREVIEWS_PACKAGE"]] if ENV["PREVIEWS_PACKAGE"]
            args += ["--tests-dir", ENV["TESTS_DIR"]] if ENV["TESTS_DIR"]
            args += ["--tests-package", ENV["TESTS_PACKAGE"]] if ENV["TESTS_PACKAGE"]
            args += ["--test-adapter", ENV["TEST_ADAPTER"]] if ENV["TEST_ADAPTER"]
            args << "--skip-preview" if truthy?(ENV["SKIP_PREVIEW"])
            args << "--rails-views" if truthy?(ENV["RAILS_VIEWS"])
            args << "--skip-test" if truthy?(ENV["SKIP_TEST"])
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Mailer.run(args) }
          end

          desc "Generate a typed RailsHx HHX template or partial"
          task :template do
            # Without the argument, ENV["PATH"] is the search path of the shell.
            path = ENV["PATH"].to_s
            abort("PATH is required, for example: rake hxruby:gen:template PATH=controllers/todos/index LOCALS=title:String") if path.empty? || path.start_with?("/") || path.include?(File::PATH_SEPARATOR)
            args = [path]
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args += ["--haxe-dir", ENV["HAXE_DIR"]] if ENV["HAXE_DIR"]
            args += ["--package", ENV["PACKAGE"]] if ENV["PACKAGE"]
            args += ["--locals", ENV["LOCALS"]] if ENV["LOCALS"]
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Template.run(args) }
          end

          desc "Generate a Haxe-authored Rails test source"
          task :test do
            name = ENV["NAME"] || abort("NAME is required, for example: rake hxruby:gen:test NAME=models/todo")
            args = [name]
            args += ["--type", ENV["TYPE"]] if ENV["TYPE"]
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args += ["--haxe-dir", ENV["HAXE_DIR"]] if ENV["HAXE_DIR"]
            args += ["--package", ENV["PACKAGE"]] if ENV["PACKAGE"]
            args += ["--description", ENV["DESCRIPTION"]] if ENV["DESCRIPTION"]
            args += ["--adapter", ENV["ADAPTER"]] if ENV["ADAPTER"]
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Test.run(args) }
          end

          desc "Generate a Rails-oriented Haxe model/controller scaffold"
          task :model do
            model = ENV["MODEL"] || abort("MODEL is required, for example: rake hxruby:gen:model MODEL=Todo FIELDS=title:String")
            args = ["--model", model]
            args += ["--fields", ENV["FIELDS"]] if ENV["FIELDS"]
            args += ["--validate", ENV["VALIDATE"]] if ENV["VALIDATE"]
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args += ["--routes", ENV["ROUTES"]] if ENV["ROUTES"]
            args += ["--test-adapter", ENV["TEST_ADAPTER"]] if ENV["TEST_ADAPTER"]
            args << (truthy?(ENV["CONTROLLER"]) ? "--controller" : "--skip-controller")
            args << "--skip-tests" if truthy?(ENV["SKIP_TESTS"])
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Scaffold.run(args) }
          end

          desc "Adopt Rails boundaries, review one migration through a no-write compiler dry-run, transfer a reviewed migration, or review a rewrite of a transferred migration"
          task :adopt do
            args = []
            args += ["--output", ENV["OUTPUT"]] if ENV["OUTPUT"]
            args += ["--package", ENV["PACKAGE"]] if ENV["PACKAGE"]
            args += ["--service", ENV["SERVICE"]] if ENV["SERVICE"]
            args += ["--service-source", ENV["SERVICE_SOURCE"]] if ENV["SERVICE_SOURCE"]
            args += ["--rbs", ENV["RBS"]] if ENV["RBS"]
            args += ["--yard", ENV["YARD"]] if ENV["YARD"]
            args += ["--template", ENV["TEMPLATE"]] if ENV["TEMPLATE"]
            args += ["--extension-source", ENV["EXTENSION_SOURCE"]] if ENV["EXTENSION_SOURCE"]
            args += ["--extension-module", ENV["EXTENSION_MODULE"]] if ENV["EXTENSION_MODULE"]
            args += ["--gem", ENV["GEM"]] if ENV["GEM"]
            args += ["--write", ENV["WRITE"]] if ENV["WRITE"]
            args << "--devise-hhx-views" if truthy?(ENV["DEVISE_HHX_VIEWS"])
            args << "--schema" if truthy?(ENV["SCHEMA"])
            args += ["--models", ENV["MODELS"]] if ENV["MODELS"]
            args += ["--from", ENV["FROM"]] if ENV["FROM"]
            args << "--allow-dynamic" if truthy?(ENV["ALLOW_DYNAMIC"])
            args << "--migrations" if truthy?(ENV["MIGRATIONS"])
            args << "--dry-run" if truthy?(ENV["DRY_RUN"])
            args << "--transfer" if truthy?(ENV["TRANSFER"])
            args << "--recover" if truthy?(ENV["RECOVER"])
            args << "--review-rewrite" if truthy?(ENV["REVIEW_REWRITE"])
            args += ["--candidate", ENV["CANDIDATE"]] if ENV["CANDIDATE"]
            args += ["--source-sha256", ENV["SOURCE_SHA256"]] if ENV["SOURCE_SHA256"]
            args += ["--haxe-sha256", ENV["HAXE_SHA256"]] if ENV["HAXE_SHA256"]
            args += ["--generated-ruby-sha256", ENV["GENERATED_RUBY_SHA256"]] if ENV["GENERATED_RUBY_SHA256"]
            args += ["--locals", ENV["LOCALS"]] if ENV["LOCALS"]
            args << "--force" if truthy?(ENV["FORCE"])
            generate { HXRuby::Generators::Adopt.run(args) }
          end
        end
      end

      @installed = true
    end

    # Runs a generator and prints one line for each file, as `bin/rails generate` does.
    def generate(&block)
      HXRuby::Generators::Common.with_report(->(status, path) { puts "#{status.to_s.rjust(12)}  #{path}" }, &block)
    end

    def gem_root
      File.expand_path("../..", __dir__)
    end

    def rails_command
      ENV.fetch("RAILS", "bin/rails")
    end

    # `RAILS` is the path of one program, which can contain a space, or a command
    # with arguments such as `bundle exec rails`.
    def rails_shell_command
      File.file?(rails_command) ? rails_command.shellescape : Shellwords.split(rails_command).shelljoin
    end

    # Runs a task body in the output format that `FORMAT` names.
    #
    # `FORMAT=text` (the default) changes nothing. With `FORMAT=json`, standard
    # output gets exactly one line: the JSON document of HXRuby::Diagnostics.
    # The text that the task and its child processes write to standard output
    # goes to the error stream for that time, so a person still sees it. The
    # task stops with status 1 when the body fails, without the Rake trace.
    def with_output_format(task_name)
      format = ENV.fetch("FORMAT", "text").downcase
      return yield if ["", "text"].include?(format)

      abort("FORMAT must be text or json, got #{ENV['FORMAT'].inspect}") unless format == "json"

      report = HXRuby::Diagnostics::Report.new(task: task_name, root: Dir.pwd)
      failure = nil
      document = STDOUT.dup
      STDOUT.flush
      # The file descriptor is redirected, not only `$stdout`, because `haxe`,
      # `ruby -c` and Rails inherit it.
      STDOUT.reopen(STDERR)
      begin
        @diagnostic_report = report
        yield
      rescue SystemExit => error
        failure = error unless error.success?
      rescue StandardError => error
        warn error.message
        failure = error
      ensure
        @diagnostic_report = nil
        STDOUT.flush
        STDOUT.reopen(document)
        document.close
      end

      # A failure that no step recorded still gives one error.
      report.add_message(failure.message.sub(/\A\[hxruby[^\]]*\] /, "")) if failure && !report.errors?
      puts report.to_json(ok: failure.nil?)
      exit(1) if failure
    end

    # Reads a backtrace, or any text with one, and writes it with Haxe positions.
    # It compiles nothing. The map comes from the last compile.
    def trace
      require "hxruby/trace"
      format = ENV.fetch("FORMAT", "text").downcase
      abort("FORMAT must be text or json, got #{ENV['FORMAT'].inspect}") unless ["", "text", "json"].include?(format)

      output = ENV["HXRUBY_RUBY_OUTPUT_ROOT"] || ruby_output_define(ENV.fetch("HXRUBY_HXML", "build.hxml"))
      map = HXRuby::Trace.map_in([output, "."].compact.reject(&:empty?).uniq)
      if map&.root.nil?
        abort("[hxruby:trace] No source map to read. Compile first: a Rails build writes tmp/hxruby/source_map.json. " \
              "A pure Ruby build needs -D reflaxe_ruby_source_map. " \
              "HXRUBY_RUBY_OUTPUT_ROOT names another output directory.")
      end

      warn("[hxruby:trace] Paste the backtrace, then press Ctrl-D.") if $stdin.tty?
      text = $stdin.read.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      report = HXRuby::Trace.new(map)
      puts(format == "json" ? report.json(text) : report.text(text))
    end

    # Records a task message for `FORMAT=json`. Without that format there is
    # no report and the message is only printed by its caller.
    def report_diagnostic(message, severity: "error")
      @diagnostic_report&.add_message(message, severity: severity)
    end

    # Runs one direct `haxe` build. With plain Haxe, a `-lib` that only a
    # `haxe_libraries/*.hxml` file can answer (the client libraries in the
    # gem) is expanded first: see HXRuby::HaxeLibraries.
    #
    # The compiler's error stream is copied to this process's error stream as
    # it arrives, and kept, so that a failed build can get Rails-level hints:
    # see HXRuby::DiagnosticHints. Standard output stays inherited.
    def compile_haxe(hxml)
      refresh_translations
      env = { "HXRUBY_GEM_ROOT" => gem_root }
      arguments = HXRuby::HaxeLibraries.arguments(hxml, root: Dir.pwd, environment: ENV.to_h.merge(env))
      command = env.map { |key, value| "#{key}=#{value.to_s.shellescape}" }.concat(["haxe", *arguments].map(&:shellescape)).join(" ")
      Rake.rake_output_message(command) if verbose == true
      status, errors = run_with_error_copy(env, ["haxe", *arguments])
      @diagnostic_report&.add_compiler_output(errors, failed: !status.zero?)
      return if status.zero?

      explain_haxe_errors(errors)
      explain_missing_haxe_libraries(hxml, status)
      raise "Command failed with status (#{status}): [#{command}]"
    end

    # Writes the typed texts again when a key of a locale file changed. It does
    # nothing in an app that never ran `hxruby:gen:translations`.
    def refresh_translations
      HXRuby::Generators::Translations::Refresh.new(root: Dir.pwd).call
    end

    # The report of `hxruby:translations`. Each generated file names its locale
    # files; without one, the report reads config/locales.
    def check_translations
      root = Dir.pwd
      outputs = HXRuby::Generators::Translations.outputs(root)
      files = outputs.map { |path| HXRuby::Generators::Translations.of_file(path, root).files }
      files = [HXRuby::LocaleFiles.new(root: root, default_locale: ENV["LOCALE"])] if files.empty?
      notices = files.flat_map { |found| found.tap(&:shape).notices }
      problems = files.flat_map(&:problems)
      notices.each { |text| puts "[hxruby:translations] #{text}" }
      problems.each { |problem| puts "[hxruby:translations] #{problem.message}" }
      locales = files.flat_map(&:locales).uniq
      return puts("[hxruby:translations] OK: #{locales.join(", ")}") if problems.empty?

      abort("[hxruby:translations] #{problems.length} #{problems.length == 1 ? "problem" : "problems"}") if truthy?(ENV["STRICT"])
    rescue HXRuby::Generators::Error, HXRuby::LocaleFiles::Error => error
      abort("[hxruby:translations] #{error.message}")
    end

    # The report of `hxruby:models`. The app answers the questions about its
    # models, so the comparison runs in `rails runner`.
    def check_models
      compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml"))
      path = File.expand_path(ModelContracts::PATH)
      return puts("[hxruby:models] OK: the Haxe code has no extern model") unless File.file?(path)

      library = File.expand_path("model_contracts.rb", __dir__)
      code = "require #{library.dump}; exit HXRuby::ModelContracts.report(#{path.dump}, strict: #{truthy?(ENV["STRICT"])})"
      exit(1) unless system("#{rails_shell_command} runner #{code.shellescape}")
    end

    # Runs a command and returns its exit status and its error output. The
    # error output also goes to `$stderr` unchanged while the command runs.
    def run_with_error_copy(env, command)
      reader, writer = IO.pipe
      pid = Process.spawn(env, *command, err: writer)
      writer.close
      captured = +""
      loop do
        chunk = reader.readpartial(4096)
        $stderr.write(chunk)
        # `warn` can bypass the buffer of a redirected `$stderr`; the flush
        # keeps the hints after the compiler output.
        $stderr.flush
        captured << chunk
      rescue EOFError
        break
      end
      _, process_status = Process.wait2(pid)
      [process_status.exitstatus || 1, captured]
    rescue Errno::ENOENT
      warn "[hxruby] #{command.first} is not on PATH."
      report_diagnostic("#{command.first} is not on PATH.")
      [127, ""]
    ensure
      writer.close if writer && !writer.closed?
      reader.close if reader && !reader.closed?
    end

    # After a failed build, adds one `[hxruby] hint:` line for each plain Haxe
    # type error that has a known RailsHx meaning. The compiler output is
    # already printed and is not changed.
    def explain_haxe_errors(errors)
      HXRuby::DiagnosticHints.messages(errors, root: Dir.pwd).each do |message|
        warn "[hxruby] #{message}"
      end
    rescue StandardError
      # A hint is an addition to the build failure and must not replace it.
      nil
    end

    # After a failed build, names each Haxe library that the toolchain cannot
    # find and the command that installs it. The lix shim can stop with status
    # 244 and no other output, so this must not depend on the compiler output.
    def explain_missing_haxe_libraries(hxml, status)
      missing_haxe_library_messages(hxml, status).each do |message|
        warn "[hxruby] #{message}"
        report_diagnostic(message)
      end
    end

    def missing_haxe_library_messages(hxml, status)
      environment = ENV.to_h.merge("HXRUBY_GEM_ROOT" => gem_root)
      HXRuby::HaxeLibraries.missing_library_help(hxml, root: Dir.pwd, environment: environment, status: status)
    rescue StandardError
      # The help is an addition to the build failure and must not replace it.
      []
    end

    def haxe_library_version_warning(hxml)
      HXRuby::HaxeLibraries.version_mismatch_help(hxml, root: Dir.pwd, environment: ENV.to_h.merge("HXRUBY_GEM_ROOT" => gem_root))
    end

    # The compile server of the watch/dev commands for one target, `:server`
    # (Ruby) or `:client`. One-shot tasks never call this: they stay direct
    # `haxe` runs. A session id in the environment lets `hxruby:dev` hand the
    # servers that its initial builds warmed to its child watcher.
    def managed_compile_server(name)
      HXRuby::CompileServer.new(
        name: name,
        root: Dir.pwd,
        args: name == :client ? client_compile_arguments : [target_hxml(name), *dependency_dump_args(name)],
        env: { "HXRUBY_GEM_ROOT" => gem_root },
        # Classpaths outside the app are found from the resolved arguments.
        # These two also cover a `-lib` that only haxelib can resolve.
        identity_paths: %w[src std].map { |directory| File.join(gem_root, directory) }.select { |path| File.directory?(path) },
        session: development_session
      )
    end

    def target_hxml(name)
      name == :client ? ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml") : ENV.fetch("HXRUBY_HXML", "build.hxml")
    end

    def dependency_dump_args(name)
      HXRuby::DevelopmentWatcher.dependency_dump_args(dependency_dump_dir(name))
    end

    # The same arguments as the direct client compile: with plain Haxe, only
    # the resolver files in `haxe_libraries/` can answer the client libraries.
    def client_compile_arguments
      environment = ENV.to_h.merge("HXRUBY_GEM_ROOT" => gem_root)
      HXRuby::HaxeLibraries.arguments(target_hxml(:client), root: Dir.pwd, environment: environment) + dependency_dump_args(:client)
    end

    # This macro of the `railshx.client` library makes Genes write every module
    # on a compile server (`reflaxe.js.GenesServerPolicy`).
    CLIENT_SERVER_MACRO = "rails.macros.HotwireContractMacro.enable()"

    # Why the client target compiles directly, or nil. Without the macro a
    # compile server writes only the modules that changed, so a build that does
    # not name it, for example in an app that an old release generated, is not
    # served.
    def client_direct_reason(server)
      return server.disabled_reason if server.disabled_reason

      environment = ENV.to_h.merge("HXRUBY_GEM_ROOT" => gem_root)
      inputs = HXRuby::DevelopmentWatcher.discover_build_inputs(target_hxml(:client), root: Dir.pwd, environment: environment)
      served = inputs.any? do |path|
        path.end_with?(".hxml") && File.file?(path) && File.foreach(path).any? { |line| line.match?(/\A\s*--macro[\s=]\s*#{Regexp.escape(CLIENT_SERVER_MACRO)}/) }
      end
      served ? nil : "the client build does not call #{CLIENT_SERVER_MACRO}"
    end

    # Starts the servers side by side: each start waits for its Haxe process.
    def start_compile_servers(servers)
      servers.filter_map do |name, server|
        Thread.new { server.start } unless name == :client && client_direct_reason(server)
      end.each(&:join)
    end

    # One client compile of a watch or dev command.
    def compile_client_haxe_through(server)
      server.args = client_compile_arguments
      result = compile_haxe_through(server, target_hxml(:client), direct_reason: client_direct_reason(server))
      rewrite_client_module_imports if result.success?
      result
    end

    # One id for a dev session. `hxruby:dev` sets it before its initial build,
    # and its child watcher inherits it, so both use one compile server and one
    # set of dependency dumps.
    def development_session
      ENV[HXRuby::CompileServer::SESSION_ENV] ||= HXRuby::CompileServer.new_session
    end

    # Where the watch and dev commands make Haxe write the dependency dump of
    # one target (see HXRuby::DevelopmentWatcher). The session id keeps a dump
    # of an earlier session from being read.
    def dependency_dump_dir(name)
      File.join(Dir.pwd, "tmp", "hxruby", "deps", development_session.gsub(/[^A-Za-z0-9_-]/, "_"), name.to_s)
    end

    # Where `hxruby:dev` leaves its source snapshot for the child watcher. It
    # lies beside the dumps, so it belongs to one session and goes with them.
    def watch_baseline_path
      File.join(File.dirname(dependency_dump_dir(:server)), "baseline.json")
    end

    # A watcher killed with SIGKILL leaves the dumps of its session. One
    # watcher runs for an app, so the dumps of every other session can go.
    def prune_dependency_dumps
      own = File.dirname(dependency_dump_dir(:server))
      Dir.glob(File.join(Dir.pwd, "tmp", "hxruby", "deps", "*")).each { |entry| FileUtils.rm_rf(entry) unless entry == own }
    end

    def remove_dependency_dumps
      FileUtils.rm_rf(File.dirname(dependency_dump_dir(:server)))
    end

    # One compile of a watch or dev command. The watcher prints the output that
    # the result holds, because another target can compile at the same time.
    def compile_haxe_through(server, hxml, direct_reason: nil)
      result = server.compile(direct_reason: direct_reason, print: false)
      result.err += missing_haxe_library_messages(hxml, result.status).map { |message| "[hxruby] #{message}\n" }.join unless result.success?
      result
    end

    def sync_routes
      mode = ENV.fetch("MODE", "auto")
      unless ["rails-owned", "haxe-owned", "auto"].include?(mode)
        abort("MODE must be rails-owned, haxe-owned, or auto")
      end

      haxe_owned = mode == "haxe-owned" || (mode == "auto" && haxe_owned_routes_available?)
      compile_haxe(ENV.fetch("HXRUBY_HXML", "build.hxml")) if haxe_owned

      output = ENV.fetch("OUTPUT", "src_haxe/routes/Routes.hx")
      package_name = ENV.fetch("PACKAGE", "routes")
      class_name = ENV.fetch("CLASS", "Routes")
      routes = capture_rails_routes

      unless haxe_owned
        HXRuby::Generators::Routes.run(route_generator_args(output, package_name, class_name), input: routes)
        return
      end

      manifest = ENV.fetch("HXRUBY_ROUTES_MANIFEST", ".railshx/routes.haxe.json")
      facts_file = nil
      parity_args = ["--manifest", manifest]
      if route_manifest_has_devise?(manifest)
        facts_file = Tempfile.new(["hxruby-devise-route-facts", ".json"])
        facts_file.write(capture_devise_mapping_facts)
        facts_file.flush
        parity_args += ["--devise-facts", facts_file.path]
      end

      HXRuby::Generators::RoutesParity.run(parity_args, input: routes)
      content = HXRuby::Generators::Routes.render_from_rails_routes(routes, package: package_name, class_name: class_name)
      write_route_extern_atomically(output, content)
    ensure
      facts_file&.close!
    end

    def haxe_owned_routes_available?
      File.file?(".railshx/routes.haxe.json") || File.file?("src_haxe/routes/AppRoutes.hx")
    end

    def capture_rails_routes
      capture_rails_stdout("routes", "Rails route helper extraction")
    end

    def capture_devise_mapping_facts
      code = [
        'require "json"',
        'unless defined?(Devise); warn "Devise is not loaded"; exit 2; end',
        'facts = { mappings: {} }',
        'Devise.mappings.each do |name, mapping|',
        '  model = mapping.to',
        '  facts[:mappings][name.to_s] = {',
        '    name: mapping.name.to_s,',
        '    className: mapping.class_name.to_s,',
        '    path: mapping.path.to_s,',
        '    scopedPath: mapping.scoped_path.to_s,',
        '    fullpath: mapping.fullpath.to_s,',
        '    modelHasDevise: model.respond_to?(:devise_modules)',
        '  }',
        'end',
        'puts JSON.generate(facts)',
      ].join("; ")
      capture_rails_stdout("runner #{code.shellescape}", "Devise mapping facts probe")
    end

    def capture_rails_stdout(command_suffix, description)
      stdout, stderr, status = Open3.capture3("#{rails_shell_command} #{command_suffix}")
      return stdout if status.success?

      abort("#{description} failed with status #{status.exitstatus}:\n#{stderr.empty? ? stdout : stderr}")
    end

    def route_manifest_has_devise?(manifest)
      path = File.expand_path(manifest)
      return false unless File.file?(path)

      payload = JSON.parse(File.read(path))
      contains_devise_declaration?(payload.fetch("declarations", []))
    rescue JSON::ParserError
      false
    end

    def contains_devise_declaration?(declarations)
      declarations.any? do |declaration|
        declaration["kind"] == "deviseFor" || contains_devise_declaration?(declaration.fetch("children", []))
      end
    end

    # Arguments for the route extern generator. FORCE=1 on the Rake task is
    # the generator's --force: it replaces an extern that was edited by hand.
    def route_generator_args(output, package_name, class_name)
      args = ["--output", output, "--package", package_name, "--class", class_name]
      args << "--force" if truthy?(ENV["FORCE"])
      args
    end

    def write_route_extern_atomically(output, content)
      path = File.expand_path(output)
      root = HXRuby::Generators::Routes.infer_output_root(path)
      HXRuby::Generators::Common.read_manifest(root)
      HXRuby::Generators::Common.assert_recordable_output!(path, root)
      HXRuby::Generators::Common.prepare_output_path!(path, root)
      if File.exist?(path) && !truthy?(ENV["FORCE"]) && !HXRuby::Generators::Common.owned_file?(path, root)
        raise HXRuby::Generators::Error, "Refusing to overwrite non-RailsHx-owned file #{path}. Re-run with FORCE=1 only if you intend to take ownership."
      end

      Tempfile.create([".#{File.basename(path)}.", ".tmp"], File.dirname(path)) do |tmp|
        tmp.write(content)
        tmp.flush
        tmp.close
        File.rename(tmp.path, path)
      end
      HXRuby::Generators::Common.record_manifest_entry(root, path, content, kind: "route_extern", source: "hxruby:routes")
    end

    def compile_client_haxe(hxml)
      compile_haxe(hxml)
      rewrite_client_module_imports
    end

    def rewrite_client_module_imports
      rewrite_importmap_module_imports(
        ENV.fetch("HXRUBY_CLIENT_MODULE_ROOT", "app/javascript/railshx"),
        ENV.fetch("HXRUBY_CLIENT_IMPORT_ROOT", "railshx")
      )
    end

    def doctor
      hxml = ENV.fetch("HXRUBY_HXML", "build.hxml")
      client_hxml = ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml")
      errors = []
      warnings = []
      info = ["hxruby #{HXRuby::VERSION}; Ruby #{RUBY_VERSION} (#{RUBY_ENGINE})"]

      ruby_error = HXRuby::SupportMatrix.ruby_error
      errors << ruby_error
      warnings << HXRuby::SupportMatrix.ruby_warning unless ruby_error
      warnings << HXRuby::SupportMatrix.platform_warning

      if executable_available?("haxe")
        haxe_version, haxe_version_error = command_version("haxe", "-version")
        errors << (haxe_version_error || HXRuby::SupportMatrix.haxe_error(haxe_version))
        info << "Haxe #{haxe_version}" if haxe_version_error.nil?
      else
        errors << "haxe executable is not available on PATH"
      end
      if executable_available?("node")
        node_version, node_version_error = command_version("node", "--version")
        node_error = node_version_error || HXRuby::SupportMatrix.node_error(node_version)
        errors << node_error
        warnings << HXRuby::SupportMatrix.node_warning(node_version) unless node_error
        info << "Node.js #{node_version}" if node_version_error.nil?
      else
        errors << "node executable is not available on PATH"
      end

      rails_version = Gem.loaded_specs["rails"]&.version&.to_s
      warnings << HXRuby::SupportMatrix.rails_warning(rails_version) if rails_version
      warnings << diagnose_json_rails_compatibility
      info << "Rails #{rails_version}" if rails_version
      errors << "server Haxe build file is missing: #{hxml}" unless File.file?(hxml)
      errors.concat([hxml, client_hxml].flat_map { |file| missing_haxe_library_messages(file, nil) }.uniq)
      warnings << haxe_library_version_warning(hxml)
      warnings << "client Haxe build file is missing: #{client_hxml}" unless File.file?(client_hxml)
      rails_program = Shellwords.split(rails_shell_command).first.to_s
      warnings << "Rails command is missing: #{rails_command}" unless File.executable?(rails_program) || executable_available?(rails_program)
      errors.concat(validate_json_file(ENV.fetch("HXRUBY_ROUTES_MANIFEST", ".railshx/routes.haxe.json"), required: false))
      scaffold_notes = []
      manifest_errors, manifest_warnings = diagnose_manifest_outputs(".railshx/manifest.json", notes: scaffold_notes, harmless: warnings)
      errors.concat(manifest_errors)
      warnings.concat(manifest_warnings)
      route_errors, route_warnings = diagnose_route_freshness(ENV.fetch("HXRUBY_ROUTES_MANIFEST", ".railshx/routes.haxe.json"))
      errors.concat(route_errors)
      warnings.concat(route_warnings)
      warnings.concat(diagnose_translations)
      migration_errors, migration_warnings = diagnose_migration_history
      errors.concat(migration_errors)
      warnings.concat(migration_warnings)
      warnings.concat(diagnose_client_importmap(client_hxml))
      errors.compact!
      warnings.compact!

      generated_roots = generated_ruby_roots(hxml)
      info << "generated Ruby roots from #{hxml}: #{generated_roots.join(', ')}" unless generated_roots.empty?
      manifest_info = describe_manifest_provenance(".railshx/manifest.json")
      info << manifest_info if manifest_info
      info.concat(scaffold_notes)

      generated_roots.each do |root|
        if unsafe_output_root?(root)
          errors << "unsafe generated Ruby output root: #{root.inspect}"
        elsif !File.exist?(root)
          warnings << "generated Ruby output root does not exist yet: #{root}"
        end
      end

      info.each { |message| puts "[hxruby:doctor] INFO: #{message}" }
      warnings.each { |message| puts "[hxruby:doctor] WARN: #{message}" }
      info.each { |message| report_diagnostic(message, severity: "info") }
      warnings.each { |message| report_diagnostic(message, severity: "warning") }
      if errors.empty?
        puts "[hxruby:doctor] OK"
      else
        errors.each { |message| warn "[hxruby:doctor] ERROR: #{message}" }
        errors.each { |message| report_diagnostic(message) }
        abort("[hxruby:doctor] failed")
      end
    end

    def check
      hxml = ENV.fetch("HXRUBY_HXML", "build.hxml")
      refuse_invalid_manifest
      refuse_hand_edited_outputs
      compile_haxe(hxml)
      compile_client_haxe(ENV.fetch("HXRUBY_CLIENT_HXML", "build-client.hxml")) if truthy?(ENV["CLIENT"])
      sync_routes if truthy?(ENV["ROUTES"])
      syntax_check_generated_ruby(generated_ruby_roots(hxml))
      validate_generated_artifacts_for_check
      rails(["zeitwerk:check"], env: ENV["RAILS_ENV"] ? { "RAILS_ENV" => ENV["RAILS_ENV"] } : {}) if truthy?(ENV["ZEITWERK"])
      puts "[hxruby:check] OK"
    end

    def clean
      root = ENV.fetch("ROOT", ".")
      dry_run = truthy?(ENV["DRY_RUN"])
      removed = HXRuby::Generators::Common.clean_owned_outputs(root, dry_run: dry_run)
      removed.each { |output| puts "[hxruby:clean] #{dry_run ? 'would remove' : 'removed'} #{output}" }
      summary = "#{removed.length} generated output file#{removed.length == 1 ? '' : 's'} under #{File.expand_path(root)}; scaffolded sources and config are kept"
      puts "[hxruby:clean] #{dry_run ? 'dry run: would remove' : 'removed'} #{summary}"
    end

    def rails(args, env: {})
      sh(env.map { |key, value| "#{key}=#{value.to_s.shellescape}" }.concat([rails_shell_command, *args.map(&:shellescape)]).join(" "))
    end

    def rspec(args)
      sh(["bundle", "exec", "rspec", *args].map(&:shellescape).join(" "))
    end

    def rake_command
      ENV.fetch("RAKE", "bundle exec rake")
    end

    def start_with_watch
      previous_term_handler = Signal.trap("TERM") { raise Interrupt }
      $stdout.sync = true
      # The initial builds go through the compile servers, so the first edit
      # already gets a warm rebuild. The child watcher adopts these servers
      # through the session id and both processes stop them on exit.
      development_session
      prune_dependency_dumps
      servers = %i[server client].to_h { |name| [name, managed_compile_server(name)] }
      refresh_translations
      # Before the builds: the child watcher starts after them, and must find
      # every edit that was saved since these builds began.
      watcher = development_watcher(servers)
      watcher.save_baseline(watch_baseline_path)
      start_compile_servers(servers)
      # The child watcher reads the dependency dumps of these two builds.
      watcher.build(verb: "built")
      puts "[hxruby] Starting Rails and the change-aware RailsHx watcher. Press Ctrl-C to stop both."
      pids = [
        spawn_shell("#{rails_shell_command} server"),
        spawn_shell("HXRUBY_WATCH_SKIP_INITIAL=1 #{rake_command} hxruby:watch:all"),
      ]
      wait_for_processes(pids)
    rescue HXRuby::DevelopmentWatcher::Error => error
      abort("[hxruby:watch] #{error.message}")
    rescue Interrupt
      puts "\n[hxruby] Stopping Rails and the RailsHx watcher."
      pids&.each { |pid| stop_process_group(pid) }
    ensure
      servers&.each_value(&:stop)
      remove_dependency_dumps
      Signal.trap("TERM", previous_term_handler) if previous_term_handler
    end

    # Runs the watcher and owns the compile servers of its targets for as long
    # as it runs. Ctrl-C, SIGTERM and SIGHUP all leave through the `ensure`,
    # which kills the process group of each server.
    def watch_projects(names)
      # Rebuild lines must appear when they happen, also in a pipe or a log file.
      $stdout.sync = true
      previous_handlers = (%w[TERM HUP] & Signal.list.keys).to_h { |signal| [signal, Signal.trap(signal) { raise Interrupt }] }
      development_session
      prune_dependency_dumps
      servers = names.to_h { |name| [name, managed_compile_server(name)] }
      watcher = development_watcher(servers)
      start_compile_servers(servers)
      # The runner that sets this variable built the targets and left its snapshot.
      watcher.run(baseline: truthy?(ENV["HXRUBY_WATCH_SKIP_INITIAL"]) ? watch_baseline_path : nil)
    rescue HXRuby::DevelopmentWatcher::Error => error
      abort("[hxruby:watch] #{error.message}")
    rescue Interrupt
      nil
    ensure
      servers&.each_value(&:stop)
      remove_dependency_dumps
      previous_handlers&.each { |signal, handler| Signal.trap(signal, handler) }
    end

    def development_watcher(servers)
      HXRuby::DevelopmentWatcher.new(
        targets: servers.map { |name, server| development_watch_target(name, server) },
        interval: ENV.fetch("HXRUBY_WATCH_INTERVAL", HXRuby::DevelopmentWatcher::DEFAULT_INTERVAL),
        debounce: ENV.fetch("HXRUBY_WATCH_DEBOUNCE", HXRuby::DevelopmentWatcher::DEFAULT_DEBOUNCE),
        refresh: HXRuby::Generators::Translations::Refresh.new(root: Dir.pwd)
      )
    end

    # Each target writes its dependency dump, so an edit rebuilds only the
    # targets that read the edited file. The targets are served: a dump decides
    # only for files inside the app (see HXRuby::DevelopmentWatcher).
    def development_watch_target(name, server)
      hxml = target_hxml(name)
      # The arguments of each server already carry the dump define.
      compile = case name
                when :server then -> { compile_haxe_through(server, hxml) }
                when :client then -> { compile_client_haxe_through(server) }
                else raise HXRuby::DevelopmentWatcher::Error, "unknown Haxe watch target #{name.inspect}"
                end

      HXRuby::DevelopmentWatcher.target(
        name: name,
        hxml: hxml,
        compile: compile,
        root: Dir.pwd,
        extra_paths: development_watch_paths(name),
        environment: ENV.to_h.merge("HXRUBY_GEM_ROOT" => gem_root),
        dependency_dump: dependency_dump_dir(name),
        trusted_root: Dir.pwd,
        follow: ->(directories) { server.read_directories = directories }
      )
    end

    def development_watch_paths(name)
      common = split_paths(ENV.fetch("HXRUBY_WATCH_PATHS", ""))
      target = split_paths(ENV.fetch("HXRUBY_#{name.to_s.upcase}_WATCH_PATHS", ""))
      common.concat(target).uniq
    end

    def spawn_shell(command)
      puts command
      Process.spawn(command, pgroup: true)
    end

    # Waits until Rails or the watcher exits. It waits for these two pids
    # only: the compile server is also a child of this process, and its exit
    # (a crash that the watcher recovers from) must not end the dev session.
    def wait_for_processes(pids)
      finished = Queue.new
      pids.each do |pid|
        Thread.new do
          Process.wait(pid)
        rescue Errno::ECHILD
          nil
        ensure
          finished << pid
        end
      end
      finished.pop
    ensure
      pids.each { |pid| stop_process_group(pid) }
      pids.each do |pid|
        Process.wait(pid)
      rescue Errno::ECHILD
        nil
      end
    end

    def stop_process_group(pid)
      pgid = Process.getpgid(pid)
      Process.kill("TERM", -pgid)
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    end

    def production_env
      env = { "RAILS_ENV" => ENV.fetch("RAILS_ENV", "production") }
      env["SECRET_KEY_BASE_DUMMY"] = ENV.fetch("SECRET_KEY_BASE_DUMMY", "1")
      env
    end

    def rewrite_importmap_module_imports(module_root, import_root)
      HXRuby::ImportmapImports.rewrite_tree(module_root, import_root)
    end

    def executable_available?(command)
      return File.executable?(command) if command.include?(File::SEPARATOR)

      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |dir|
        File.executable?(File.join(dir, command))
      end
    end

    def command_version(command, *arguments)
      stdout, stderr, status = Open3.capture3(command, *arguments)
      value = [stdout, stderr].map(&:strip).find { |candidate| !candidate.empty? }
      return [value, nil] if status.success? && value

      detail = [stderr, stdout].map(&:strip).find { |candidate| !candidate.empty? }
      [nil, "could not determine #{command} version#{detail ? ": #{detail}" : ""}"]
    end

    def validate_json_file(path, required:)
      expanded = File.expand_path(path)
      return required ? ["required JSON file is missing: #{path}"] : [] unless File.file?(expanded)

      JSON.parse(File.read(expanded))
      []
    rescue JSON::ParserError => error
      ["invalid JSON in #{path}: #{error.message}"]
    end

    # Reads the manifest with the rules of the generators
    # (`Common.check_manifest_entries`). Returns the valid entries, the repeats
    # that the rules accept, the errors and the harmless problems as messages.
    # The entries are nil when there is no manifest or no list in it.
    def read_manifest_entries(path)
      expanded = File.expand_path(path)
      return [nil, [], [], []] unless File.file?(expanded)

      common = HXRuby::Generators::Common
      entries, repeats, problems = common.check_manifest_entries(common.manifest_outputs(File.read(expanded), path))
      harmless, errors = problems.partition { |problem| harmless_manifest_problem?(problem) }
      [entries, repeats, *[errors, harmless].map { |list| list.map { |problem| manifest_problem_message(problem, path) } }]
    rescue HXRuby::Generators::Error => error
      [nil, [], ["#{error.message}. Restore the file from version control, or correct it by hand."], []]
    end

    # Whether a manifest problem is a warning and not an error.
    #
    # The compiler and the generators refuse a manifest with any problem. But a
    # build that does not write to the app root never reads this file, so
    # `hxruby:check` was green in earlier 1.x releases for two shapes that hide
    # no change of a file. They stay green:
    #
    # - a repeated entry that is equal to the first one or is a scaffold;
    # - an entry of a scaffold that was deleted, with a damaged checksum.
    #
    # Every other problem was an error before, can hide an edited file, or is
    # a shape that no release wrote.
    def harmless_manifest_problem?(problem)
      entry = problem.entry
      return false unless entry.is_a?(Hash)

      scaffold = HXRuby::Generators::Common.manifest_role(entry) == :scaffold
      case problem.kind
      when :repeat then scaffold || entry["sha256"] == problem.first["sha256"]
      when :checksum then scaffold && !File.file?(File.expand_path(entry["output"]))
      else false
      end
    end

    # The problem in the words of the shared reader, and what to do.
    def manifest_problem_message(problem, path)
      fix = if problem.kind == :repeat
              "Keep one entry for that output, the one whose sha256 is the checksum of the file, and remove the others."
            else
              "Correct or remove that entry. Without an entry, RailsHx treats the file as yours."
            end
      "Invalid RailsHx manifest #{path}: #{problem.message}. The compiler and the generators refuse this manifest. #{fix}"
    end

    # Reports manifest problems as `[errors, warnings]`. `hxruby:check` treats
    # both lists as failures; `hxruby:doctor` prints the warnings.
    #
    # A scaffold (see `Common.manifest_role`) is a user-owned starting point,
    # so an edited or deleted scaffold is neither. When `notes` is given, it
    # gets one summary line about such files, and one line for each repeated
    # entry that an earlier release wrote. `harmless` gets the problems that
    # must not fail `hxruby:check` (`harmless_manifest_problem?`).
    def diagnose_manifest_outputs(path, notes: nil, harmless: nil)
      outputs, repeats, errors, tolerated = read_manifest_entries(path)
      harmless&.concat(tolerated)
      warnings = []
      return [errors, warnings] unless outputs

      repeats.map { |entry| entry["output"] }.uniq.each do |output|
        notes&.push("manifest #{path} lists #{output} more than once, as releases v1.26.1 to v1.43.4 wrote it; the next compile (bundle exec rake hxruby:compile) records it once")
      end

      scaffolds_edited = 0
      scaffolds_removed = 0
      outputs.each do |entry|
        output = entry["output"]
        scaffold = HXRuby::Generators::Common.manifest_role(entry) == :scaffold
        absolute = File.expand_path(output)
        if !File.file?(absolute)
          if scaffold
            scaffolds_removed += 1
            next
          end
          warnings << "manifest output is missing: #{output} (run bundle exec rake hxruby:compile or hxruby:clean)"
          next
        end

        next if recorded_checksum?(entry, repeats, absolute)

        if scaffold
          scaffolds_edited += 1
        elsif HXRuby::Generators::Common.manifest_role(entry) == :output
          warnings << "manifest output checksum drifted: #{output} (this compiled file was edited outside RailsHx: move the change into the Haxe source and run bundle exec rake hxruby:compile)"
        else
          warnings << "manifest output checksum drifted: #{output} (run its generator again with --force, or FORCE=1 for a Rake task, to replace it; or remove its manifest entry and generated header to keep the edit under Rails ownership)"
        end
      end

      if notes && (scaffolds_edited + scaffolds_removed).positive?
        notes << "#{scaffolds_edited} scaffolded file(s) edited and #{scaffolds_removed} removed since generation; they are user-owned, so this is not drift"
      end

      [errors, warnings]
    end

    # Whether the file has the bytes that its entry records. Of a repeated
    # entry (`Common.released_repeat?`) only one checksum is that of the file on
    # disk, and it need not be the first.
    def recorded_checksum?(entry, repeats, absolute)
      same = repeats.select { |repeat| repeat["output"] == entry["output"] }
      [entry, *same].any? { |candidate| HXRuby::Generators::Common.manifest_checksum_matches?(candidate, absolute) }
    end

    # Summarizes generator-level ownership without pretending the manifest is
    # a Haxe-to-Ruby line map. Invalid manifests are reported by the validator.
    def describe_manifest_provenance(path)
      return "generated ownership manifest #{path} is not present yet" unless File.file?(File.expand_path(path))

      outputs, = read_manifest_entries(path)
      return nil unless outputs

      sources = outputs.filter_map { |entry| entry["source"].to_s unless entry["source"].to_s.empty? }.uniq.sort
      source_summary = sources.empty? ? "no recorded generator sources" : "generator sources #{JSON.generate(sources)}"
      "generated ownership manifest #{path} version #{HXRuby::Generators::Common::MANIFEST_VERSION} tracks #{outputs.length} outputs; #{source_summary}"
    end

    def diagnose_route_freshness(manifest_path)
      errors = []
      warnings = []
      app_routes = "src_haxe/routes/AppRoutes.hx"
      routes_extern = ENV.fetch("HXRUBY_ROUTES_OUTPUT", "src_haxe/routes/Routes.hx")

      if File.file?(app_routes) && !File.file?(manifest_path)
        warnings << "Haxe-owned routes exist but #{manifest_path} is missing (run bundle exec rake hxruby:routes MODE=haxe-owned)"
      end
      if File.file?(manifest_path) && !File.file?(routes_extern)
        warnings << "route manifest exists but typed route extern is missing: #{routes_extern} (run bundle exec rake hxruby:routes)"
      end
      if File.file?(app_routes) && File.file?(manifest_path) && File.mtime(app_routes) > File.mtime(manifest_path)
        warnings << "Haxe-owned route source is newer than #{manifest_path} (run bundle exec rake hxruby:routes MODE=haxe-owned)"
      end
      if File.file?(manifest_path) && File.file?(routes_extern) && File.mtime(manifest_path) > File.mtime(routes_extern)
        warnings << "route manifest is newer than #{routes_extern} (run bundle exec rake hxruby:routes)"
      end

      [errors, warnings]
    end

    def diagnose_translations
      HXRuby::Generators::Translations.outputs(Dir.pwd).filter_map do |path|
        next if HXRuby::Generators::Translations.of_file(path, Dir.pwd).current?

        "#{path.delete_prefix("#{Dir.pwd}/")} does not match the locale files (run bundle exec rake hxruby:compile)"
      end
    rescue HXRuby::Generators::Error => error
      ["the typed texts cannot be checked: #{error.message}"]
    end

    def diagnose_migration_history
      errors = []
      warnings = []
      migrations = Dir.glob("db/migrate/*.rb").sort
      return [errors, warnings] if migrations.empty?

      timestamps = Hash.new { |hash, key| hash[key] = [] }
      classes = Hash.new { |hash, key| hash[key] = [] }
      migrations.each do |path|
        basename = File.basename(path)
        if (match = basename.match(/\A([0-9]{14})_/))
          timestamps[match[1]] << path
        else
          warnings << "migration file does not start with a 14-digit Rails timestamp: #{path}"
        end

        File.read(path).scan(/^\s*class\s+([A-Z][A-Za-z0-9_:]*)\s*</).flatten.each do |class_name|
          classes[class_name] << path
        end
      end

      timestamps.each do |timestamp, paths|
        errors << "duplicate Rails migration timestamp #{timestamp}: #{paths.join(', ')}" if paths.length > 1
      end
      classes.each do |class_name, paths|
        errors << "duplicate Rails migration class #{class_name}: #{paths.join(', ')}" if paths.length > 1
      end

      [errors, warnings]
    end

    # A Rails release that cannot decode JSON under json 3 boots normally and
    # fails at request time (SupportMatrix.json_activesupport_warning), so the
    # doctor checks the versions that the application lockfile pins. The doctor
    # runs under the application bundle, so a lockfile without json means the
    # json default gem, which is the json this process loaded.
    def diagnose_json_rails_compatibility(lockfile = nil)
      require "bundler"
      lockfile ||= Bundler.default_lockfile.to_s
      return nil unless File.file?(lockfile)

      versions = Bundler::LockfileParser.new(File.read(lockfile)).specs.to_h { |spec| [spec.name, spec.version.to_s] }
      return nil unless versions.key?("activesupport")

      HXRuby::SupportMatrix.json_activesupport_warning(versions.fetch("activesupport"), versions.fetch("json", JSON::VERSION))
    rescue Bundler::GemfileNotFound, Bundler::LockfileError
      nil
    end

    def diagnose_client_importmap(client_hxml)
      return [] unless File.file?(client_hxml)

      warnings = []
      module_root = ENV.fetch("HXRUBY_CLIENT_MODULE_ROOT", "app/javascript/railshx")
      import_root = ENV.fetch("HXRUBY_CLIENT_IMPORT_ROOT", "railshx")
      application_js = "app/javascript/application.js"
      importmap = "config/importmap.rb"

      if Dir.exist?(module_root)
        warnings << "client module root exists but #{application_js} is missing" unless File.file?(application_js)
        if File.file?(importmap)
          importmap_body = File.read(importmap)
          unless importmap_body.include?(%Q(pin "#{import_root}")) || importmap_body.include?(%Q(pin_all_from "#{module_root}")) || importmap_body.include?(%Q(pin_all_from "app/javascript/#{import_root}"))
            warnings << "config/importmap.rb does not appear to pin #{import_root} modules"
          end
        else
          warnings << "client module root exists but #{importmap} is missing"
        end
      end

      warnings
    end

    def generated_ruby_roots(hxml)
      explicit = ENV["HXRUBY_CHECK_ROOTS"]
      return split_paths(explicit) if explicit && !explicit.empty?

      output = ENV["HXRUBY_RUBY_OUTPUT_ROOT"] || ruby_output_define(hxml)
      roots = []
      roots << output if output && !output.empty?
      roots << "app/haxe_gen" if roots.empty?
      roots.uniq
    end

    def split_paths(value)
      value.split(File::PATH_SEPARATOR).flat_map { |part| part.split(",") }.map(&:strip).reject(&:empty?)
    end

    def ruby_output_define(hxml)
      return nil unless File.file?(hxml)

      tokens = Shellwords.split(File.read(hxml))
      tokens.each_with_index do |token, index|
        return token.delete_prefix("-D").delete_prefix("ruby_output=") if token.start_with?("-Druby_output=")
        return token.delete_prefix("ruby_output=") if token.start_with?("ruby_output=")
        return tokens[index + 1].to_s.delete_prefix("ruby_output=") if ["-D", "--define"].include?(token) && tokens[index + 1].to_s.start_with?("ruby_output=")
      end
      nil
    end

    def unsafe_output_root?(root)
      expanded = File.expand_path(root)
      expanded == "/" || expanded == Dir.home || !expanded.start_with?(Dir.pwd)
    end

    # Compiles each file whose path is on standard input, and runs none of them.
    SYNTAX_CHECK_SCRIPT = 'STDIN.read.split("\0").each { |path| RubyVM::InstructionSequence.compile_file(path) }'

    # One Ruby process checks all files, because the start of a process takes
    # most of the time of `ruby -c`. Only when a file fails does `ruby -c` run
    # for each one, for its message.
    def syntax_check_generated_ruby(roots)
      paths = roots.select { |root| File.directory?(root) }.flat_map { |root| Dir.glob(File.join(root, "**", "*.rb")).sort }
      output, status = Open3.capture2e("ruby", "-e", SYNTAX_CHECK_SCRIPT, stdin_data: paths.join("\0"))
      if status.success?
        $stderr.write(output)
      else
        paths.each do |path|
          command = ["ruby", "-c", path].map(&:shellescape).join(" ")
          @diagnostic_report ? syntax_check_for_report(path, command) : sh(command)
        end
      end
      puts "[hxruby:check] ruby -c checked #{paths.length} generated Ruby files"
    end

    # The `FORMAT=json` form of one `ruby -c` run: a failure becomes a
    # diagnostic with the file and the line that Ruby names.
    def syntax_check_for_report(path, command)
      output, status = Open3.capture2e("ruby", "-c", path)
      return if status.success?

      $stderr.write(output)
      line = output[/#{Regexp.escape(path)}:(\d+):/, 1]
      @diagnostic_report.add(
        severity: "error",
        source: "hxruby",
        code: HXRuby::DiagnosticCodes.code("generated-ruby-syntax-error"),
        file: path,
        line: line&.to_i,
        message: "ruby -c rejected the generated file #{path}: #{output.strip}"
      )
      raise "Command failed with status (#{status.exitstatus}): [#{command}]"
    end

    # Stops the check before the compile for a manifest that would fail it
    # anyway, because the message of the compiler gives no next step. A
    # harmless problem is a warning here.
    def refuse_invalid_manifest(path = ".railshx/manifest.json")
      _outputs, _repeats, errors, harmless = read_manifest_entries(path)
      harmless.each { |message| warn "[hxruby:check] WARN: #{message}" }
      harmless.each { |message| report_diagnostic(message, severity: "warning") }
      return if errors.empty?

      errors.each { |message| warn "[hxruby:check] ERROR: #{message}" }
      errors.each { |message| report_diagnostic(message) }
      abort("[hxruby:check] stopped before compiling, because the generated-file manifest is not valid")
    end

    # A compile replaces every compiled file that the manifest lists. The
    # check runs a compile, so it looks for compiled files that were edited
    # outside RailsHx first and stops while those edits are still on disk.
    # Without this, the check would overwrite the edit and then pass.
    def refuse_hand_edited_outputs(path = ".railshx/manifest.json")
      edited = hand_edited_outputs(path)
      return if edited.empty?

      edited.each do |output|
        message = "manifest output checksum drifted: #{output} (this compiled file was edited outside RailsHx, and a compile replaces it)"
        warn "[hxruby:check] ERROR: #{message}"
        report_diagnostic(message)
      end
      abort("[hxruby:check] stopped before compiling, so the edits are still on disk. Move each change into the Haxe source, then run bundle exec rake hxruby:compile, which replaces the edited files.")
    end

    # Compiled outputs (not scaffolds or regenerated sources) whose bytes
    # differ from the checksum the compiler recorded. A missing file is not
    # an edit: the compile writes it again. `refuse_invalid_manifest` reports
    # the entries that are not valid.
    def hand_edited_outputs(path)
      outputs, repeats = read_manifest_entries(path)
      (outputs || []).filter_map do |entry|
        next unless HXRuby::Generators::Common.manifest_role(entry) == :output

        absolute = File.expand_path(entry["output"])
        entry["output"] if File.file?(absolute) && !recorded_checksum?(entry, repeats, absolute)
      end
    end

    def validate_generated_artifacts_for_check
      return unless File.file?(".railshx/manifest.json")

      notes = []
      errors, warnings = diagnose_manifest_outputs(".railshx/manifest.json", notes: notes)
      notes.each { |message| puts "[hxruby:check] INFO: #{message}" }
      notes.each { |message| report_diagnostic(message, severity: "info") }
      problems = errors + warnings
      return if problems.empty?

      problems.each { |message| warn "[hxruby:check] ERROR: #{message}" }
      problems.each { |message| report_diagnostic(message) }
      abort("[hxruby:check] generated artifact validation failed")
    end

    def truthy?(value)
      !value.nil? && !["", "0", "false", "no"].include?(value.downcase)
    end
  end
end

HXRuby::Tasks.install
