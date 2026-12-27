# frozen_string_literal: true

require "json"
require "open3"
require "pathname"
require_relative "version"

module HXRuby
  # Library resolution for the `haxe` runs of the Rake tasks.
  #
  # A generated app names its Haxe libraries with `-lib`. Two tools can answer
  # a `-lib`, and an app must build with either:
  #
  # - lix. Its `haxe` shim reads `.haxerc` and expands each `-lib name` through
  #   `haxe_libraries/name.hxml`. `hxruby:install` writes those files.
  # - Plain Haxe. The compiler asks `haxelib path name`, and never reads
  #   `haxe_libraries/`.
  #
  # `reflaxe.ruby` is a real Haxelib package (the release ZIP), so both tools
  # find it. `railshx.client` and `genes` are not packages: their sources ship
  # in the hxruby gem, and `haxe_libraries/*.hxml` points at the gem through
  # `${HXRUBY_GEM_ROOT}`. Haxelib cannot know that. So for plain Haxe this
  # module does the one step that lix would do: it expands a `-lib` whose
  # resolver file needs only variables that the Rake task has set. Every other
  # `-lib` stays as written, and Haxelib answers it.
  #
  # The module also explains a failed build that a missing library caused. It
  # names the library and the command that installs it.
  module HaxeLibraries
    RESOLVER_DIRECTORY = "haxe_libraries"
    LIBRARY_FLAGS = %w[-lib -L --library].freeze
    CLASSPATH_FLAGS = %w[-cp -p --class-path].freeze
    VARIABLE = /\$\{([A-Za-z_][A-Za-z0-9_]*)\}/
    # The exit status of the lix shim when it stops before the compiler starts.
    LIX_SHIM_FAILURE_STATUS = 244
    # Resolver files that `hxruby:install` writes.
    INSTALLED_BY_GENERATOR = %w[reflaxe.ruby railshx.client genes helder.set].freeze
    SOURCE_VERSION = "0.0.0"
    INSTALL_GENERATOR = "bin/rails generate hxruby:install"

    module_function

    # The arguments for `haxe` that build `hxml`.
    #
    # With the lix shim the answer is `[hxml]`: lix resolves every library.
    # With plain Haxe the answer is also `[hxml]`, unless the file names a
    # library that only a resolver file can provide. Then the HXML lines are
    # returned as separate arguments, with those libraries expanded.
    def arguments(hxml, root:, environment:)
      haxe = find_executable("haxe", environment)
      path = File.expand_path(hxml, root)
      return [hxml] if haxe.nil? || lix_shim?(haxe) || !File.file?(path)

      expanded = []
      lines = expand(hxml_lines(File.read(path)), root, environment, expanded)
      expanded.empty? ? [hxml] : lines.flatten
    end

    # Messages for a failed `haxe` run, one for each library that the build
    # names and the toolchain cannot find. Empty when no library is missing.
    def missing_library_help(hxml, root:, environment:, status: nil)
      haxe = find_executable("haxe", environment)
      path = File.expand_path(hxml, root)
      return [] if haxe.nil? || !File.file?(path)

      lines = hxml_lines(File.read(path))
      unless lix_shim?(haxe)
        return haxelib_help(library_names(expand(lines, root, environment, [])), root, environment)
      end

      help = scoped?(root) ? lix_help(library_names(lines), root, environment) : []
      if help.empty? && status == LIX_SHIM_FAILURE_STATUS
        help << "Status #{LIX_SHIM_FAILURE_STATUS} is from the lix `haxe` command. It stopped before the compiler started. " \
          "Check .haxerc and the files in #{RESOLVER_DIRECTORY}/, then run `lix download`."
      end
      help
    end

    # A message when the build uses another reflaxe.ruby than this gem, or nil.
    # The two are one release: the compiler writes Ruby for the runtime in the
    # gem. A source checkout has the version 0.0.0, which says nothing.
    def version_mismatch_help(hxml, root:, environment:, gem_version: HXRuby::VERSION)
      haxe = find_executable("haxe", environment)
      path = File.expand_path(hxml, root)
      return nil if haxe.nil? || !File.file?(path) || !library_names(hxml_lines(File.read(path))).include?("reflaxe.ruby")

      lix = lix_shim?(haxe) && scoped?(root)
      version = lix ? resolver_version("reflaxe.ruby", root) : haxelib_version("reflaxe.ruby", root, environment)
      return nil if [version, gem_version].any? { |value| value.nil? || value == SOURCE_VERSION } || version == gem_version

      message = "The build uses the Haxe library reflaxe.ruby #{version}, and the gem hxruby is #{gem_version}. Use the same version of both. " \
        "#{release_zip_install(gem_version, local_repository: lix && !File.directory?(File.join(root, '.haxelib')))}"
      lix ? "#{message} && #{INSTALL_GENERATOR}" : message
    end

    # The version in the `-D name=version` line of `haxelib path name`.
    def haxelib_version(name, root, environment)
      output, status = Open3.capture2e(environment, "haxelib", "path", name, chdir: root)
      status.success? ? output[/^-D #{Regexp.escape(name)}=(\S+)/, 1] : nil
    rescue SystemCallError
      nil
    end

    # lix installs `haxe` as a script (or a link to `haxeshim.js`) that reads
    # `.haxerc`, expands `-lib` through `haxe_libraries/*.hxml`, and then starts
    # the real compiler.
    def lix_shim?(path)
      real = File.realpath(path)
      File.basename(real).include?("haxeshim") || File.open(real, "rb") { |file| file.read(4096).to_s }.include?("haxeshim")
    rescue SystemCallError
      false
    end

    def find_executable(command, environment)
      environment.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |directory|
        candidate = File.join(directory, command)
        return candidate if File.file?(candidate) && File.executable?(candidate)
      end
      nil
    end

    # Splits HXML text the way the compiler does: one argument for each line,
    # or a flag and its value when the line starts with `-`. A `#` starts a
    # comment only at the start of a line.
    def hxml_lines(content)
      content.each_line.filter_map do |raw|
        line = unquote(raw.strip)
        next if line.empty? || line.start_with?("#")
        next [line] unless line.start_with?("-")

        flag, value = line.split(/\s+/, 2)
        value.nil? ? [flag] : [flag, unquote(value.strip)]
      end
    end

    def unquote(text)
      quoted = text.length >= 2 && ['"', "'"].include?(text[0]) && text[-1] == text[0]
      quoted ? text[1..-2] : text
    end

    def library_name(line)
      return nil unless LIBRARY_FLAGS.include?(line[0]) && line[1]

      name = line[1].split(":", 2).first.to_s
      name.empty? || name.match?(%r{[/\\\0]}) || name.start_with?(".") ? nil : name
    end

    def library_names(lines)
      lines.filter_map { |line| library_name(line) }.uniq
    end

    def resolver_path(name, root)
      File.join(root, RESOLVER_DIRECTORY, "#{name}.hxml")
    end

    # The lines of a resolver file with each `${VARIABLE}` replaced, or nil
    # when the file is missing or needs a variable that is not set. lix sets
    # `SCOPE_DIR` and `HAXE_LIBCACHE` itself, so a file that uses them is for
    # lix only, unless the caller supplies them.
    def resolver_lines(name, root, environment)
      path = resolver_path(name, root)
      return nil unless File.file?(path)

      unresolved = false
      lines = hxml_lines(File.read(path)).map do |line|
        line.map do |argument|
          argument.gsub(VARIABLE) do
            value = environment[Regexp.last_match(1)].to_s
            unresolved = true if value.empty?
            value
          end
        end
      end
      unresolved ? nil : lines
    end

    # Replaces each `-lib` that has a usable resolver file with the lines of
    # that file. `expanded` collects the names, so a library is included once.
    def expand(lines, root, environment, expanded)
      lines.flat_map do |line|
        name = library_name(line)
        resolver = name && resolver_lines(name, root, environment)
        next [line] unless resolver
        next [] if expanded.include?(name)

        expanded << name
        expand(resolver, root, environment, expanded)
      end
    end

    def scoped?(root)
      JSON.parse(File.read(File.join(root, ".haxerc")))["resolveLibs"] == "scoped"
    rescue SystemCallError, JSON::ParserError
      false
    end

    # ---- messages ---------------------------------------------------------

    def haxelib_help(names, root, environment)
      names.filter_map do |name|
        output, status = Open3.capture2e(environment, "haxelib", "path", name, chdir: root)
        next if status.success? && !output.include?("is not installed")

        haxelib_message(name, root)
      rescue SystemCallError
        "The `haxelib` command is not on the PATH, so Haxe cannot find the library #{name}."
      end
    end

    def haxelib_message(name, root)
      if name == "reflaxe.ruby"
        "The Haxe library reflaxe.ruby is not installed. #{release_zip_install(HXRuby::VERSION)}"
      elsif INSTALLED_BY_GENERATOR.include?(name) && !File.file?(resolver_path(name, root))
        "The Haxe library #{name} is not installed, and #{RESOLVER_DIRECTORY}/#{name}.hxml is missing. Run: #{INSTALL_GENERATOR}"
      else
        version = resolver_version(name, root)
        "The Haxe library #{name} is not installed. Run: haxelib install #{[name, version].compact.join(' ')}"
      end
    end

    def lix_help(names, root, environment)
      scope = environment.merge("SCOPE_DIR" => root)
      help = []
      seen = []
      queue = names.dup
      until queue.empty?
        name = queue.shift
        next if seen.include?(name)

        seen << name
        path = resolver_path(name, root)
        unless File.file?(path)
          fix = INSTALLED_BY_GENERATOR.include?(name) ? INSTALL_GENERATOR : "lix install haxelib:#{name}"
          help << "The lix `haxe` command reads #{RESOLVER_DIRECTORY}/#{name}.hxml for the library #{name}, and that file is missing. Run: #{fix}"
          next
        end
        lines = hxml_lines(File.read(path))
        queue.concat(library_names(lines))
        # lix downloads a library that has an install directive by itself.
        next if File.read(path).match?(/^\s*#\s*@install:/)

        missing = missing_classpaths(lines, root, scope)
        help << missing_classpath_message(name, missing.first, root) unless missing.empty?
      end
      help
    end

    def missing_classpaths(lines, root, scope)
      lines.filter_map do |line|
        next unless CLASSPATH_FLAGS.include?(line[0]) && line[1]

        unresolved = false
        directory = line[1].gsub(VARIABLE) do
          value = scope[Regexp.last_match(1)].to_s
          unresolved = true if value.empty?
          value
        end
        next if unresolved

        directory = File.expand_path(directory, root)
        File.directory?(directory) ? nil : directory
      end
    end

    def missing_classpath_message(name, directory, root)
      message = "#{RESOLVER_DIRECTORY}/#{name}.hxml points at #{relative(directory, root)}, and that directory does not exist."
      return message unless name == "reflaxe.ruby"

      version = resolver_version(name, root) || HXRuby::VERSION
      "#{message} #{release_zip_install(version, local_repository: true)}"
    end

    def release_zip_install(version, local_repository: false)
      steps = ["haxelib install ./reflaxe.ruby-#{version}.zip --skip-dependencies"]
      steps.unshift("haxelib newrepo") if local_repository
      "The package is the release file reflaxe.ruby-#{version}.zip. In the application root, run: #{steps.join(' && ')}"
    end

    # The version that a resolver file declares with `-D name=version`.
    def resolver_version(name, root)
      path = resolver_path(name, root)
      return nil unless File.file?(path)

      hxml_lines(File.read(path)).each do |flag, value|
        return value.delete_prefix("#{name}=") if %w[-D --define].include?(flag) && value.to_s.start_with?("#{name}=")
      end
      nil
    end

    def relative(path, root)
      Pathname.new(path).relative_path_from(Pathname.new(root)).to_s
    rescue ArgumentError
      path
    end
  end
end
