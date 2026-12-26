# frozen_string_literal: true

# Unit test for the library resolution of the Rake task `haxe` runs
# (`npm run test:haxe-libraries`). It uses fake `haxe` and `haxelib` commands,
# so it needs no Haxe installation. `npm run test:release-consumer-install`
# proves the same behaviour with the real toolchains and the release files.

require "fileutils"
require "minitest/autorun"
require "tmpdir"
require "hxruby/haxe_libraries"

class HaxeLibrariesTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("hxruby-haxe-libraries.")
    @gem_root = File.join(@root, "gem")
    @bin = File.join(@root, "bin")
    FileUtils.mkdir_p([File.join(@gem_root, "std"), File.join(@gem_root, "vendor", "genes", "src"), @bin])
    write("build.hxml", "-lib reflaxe.ruby\n-cp src_haxe\n-main Main\n")
    write("build-client.hxml", <<~HXML)
      -cp src_haxe
      -lib railshx.client
      # A comment line.
      -lib genes
      --macro addMetadata('@:genes.disableNativeAccessors', 'haxe.Exception')
      -main client.Boot
    HXML
    write(".haxerc", "{\"version\": \"4.3.7\", \"resolveLibs\": \"scoped\"}\n")
    write("haxe_libraries/reflaxe.ruby.hxml", "-cp ${SCOPE_DIR}/.haxelib/reflaxe,ruby/1,2,3/src/\n-D reflaxe.ruby=1.2.3\n")
    write("haxe_libraries/railshx.client.hxml", "# From the gem.\n-cp ${HXRUBY_GEM_ROOT}/std\n-D railshx.client=1.2.3\n")
    write("haxe_libraries/genes.hxml", "-cp ${HXRUBY_GEM_ROOT}/vendor/genes/src\n-lib helder.set\n-D genes=0.4.14\n")
    write("haxe_libraries/helder.set.hxml", "# @install: lix --silent download \"haxelib:/helder.set#0.3.1\" into helder.set/0.3.1/haxelib\n-cp ${HAXE_LIBCACHE}/helder.set/0.3.1/haxelib/src\n-D helder.set=0.3.1\n")
    @environment = { "PATH" => @bin, "HXRUBY_GEM_ROOT" => @gem_root }
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  def test_plain_haxe_expands_only_the_libraries_that_the_gem_provides
    plain_haxe

    assert_equal(
      [
        "-cp", "src_haxe",
        "-cp", File.join(@gem_root, "std"),
        "-D", "railshx.client=1.2.3",
        "-cp", File.join(@gem_root, "vendor", "genes", "src"),
        "-lib", "helder.set",
        "-D", "genes=0.4.14",
        "--macro", "addMetadata('@:genes.disableNativeAccessors', 'haxe.Exception')",
        "-main", "client.Boot",
      ],
      arguments("build-client.hxml")
    )
  end

  def test_plain_haxe_leaves_a_haxelib_package_and_a_lix_only_resolver_to_haxelib
    plain_haxe

    assert_equal(["build.hxml"], arguments("build.hxml"))
  end

  def test_lix_shim_and_missing_haxe_keep_the_hxml_argument
    assert_equal(["build-client.hxml"], arguments("build-client.hxml"))
    lix_shim
    assert_equal(["build-client.hxml"], arguments("build-client.hxml"))
  end

  def test_plain_haxe_help_names_each_missing_library_and_its_install_command
    plain_haxe
    executable("haxelib", "#!/bin/sh\necho \"Error: Library $2 is not installed\"\nexit 1\n")

    assert_equal(
      ["The Haxe library reflaxe.ruby is not installed. The package is the release file reflaxe.ruby-#{HXRuby::VERSION}.zip. " \
        "In the application root, run: haxelib install ./reflaxe.ruby-#{HXRuby::VERSION}.zip --skip-dependencies"],
      help("build.hxml", 1)
    )
    assert_equal(["The Haxe library helder.set is not installed. Run: haxelib install helder.set 0.3.1"], help("build-client.hxml", 1))

    FileUtils.rm(File.join(@root, "haxe_libraries", "railshx.client.hxml"))
    assert_includes(
      help("build-client.hxml", 1),
      "The Haxe library railshx.client is not installed, and haxe_libraries/railshx.client.hxml is missing. Run: bin/rails generate hxruby:install"
    )
  end

  def test_plain_haxe_help_is_empty_when_haxelib_has_every_library
    plain_haxe
    executable("haxelib", "#!/bin/sh\necho \"-D $2=1.0.0\"\n")

    assert_empty(help("build.hxml", 1))
    assert_empty(help("build-client.hxml", 1))
  end

  def test_lix_help_names_a_missing_resolver_file
    lix_shim
    FileUtils.rm(File.join(@root, "haxe_libraries", "reflaxe.ruby.hxml"))

    assert_equal(
      ["The lix `haxe` command reads haxe_libraries/reflaxe.ruby.hxml for the library reflaxe.ruby, and that file is missing. " \
        "Run: bin/rails generate hxruby:install"],
      help("build.hxml", 244)
    )
  end

  def test_lix_help_names_a_resolver_file_that_points_at_a_missing_package
    lix_shim

    assert_equal(
      ["haxe_libraries/reflaxe.ruby.hxml points at .haxelib/reflaxe,ruby/1,2,3/src, and that directory does not exist. " \
        "The package is the release file reflaxe.ruby-1.2.3.zip. In the application root, run: " \
        "haxelib newrepo && haxelib install ./reflaxe.ruby-1.2.3.zip --skip-dependencies"],
      help("build.hxml", 244)
    )

    FileUtils.mkdir_p(File.join(@root, ".haxelib", "reflaxe,ruby", "1,2,3", "src"))
    assert_equal(1, help("build.hxml", 244).length)
    assert_match(/Status 244 is from the lix `haxe` command/, help("build.hxml", 244).first)
    assert_empty(help("build.hxml", 1))
  end

  def test_lix_help_follows_nested_libraries_and_trusts_an_install_directive
    lix_shim
    FileUtils.rm(File.join(@root, "haxe_libraries", "helder.set.hxml"))

    assert_equal(
      ["The lix `haxe` command reads haxe_libraries/helder.set.hxml for the library helder.set, and that file is missing. " \
        "Run: bin/rails generate hxruby:install"],
      help("build-client.hxml", 244)
    )
  end

  def test_a_haxelib_package_of_another_version_than_the_gem_is_reported
    plain_haxe
    executable("haxelib", "#!/bin/sh\necho /somewhere/src/\necho \"-D $2=1.2.3\"\n")

    assert_equal(
      "The build uses the Haxe library reflaxe.ruby 1.2.3, and the gem hxruby is 1.3.0. Use the same version of both. " \
      "The package is the release file reflaxe.ruby-1.3.0.zip. In the application root, run: " \
      "haxelib install ./reflaxe.ruby-1.3.0.zip --skip-dependencies",
      mismatch("1.3.0")
    )
    assert_nil mismatch("1.2.3")
    assert_nil mismatch("0.0.0")
  end

  def test_a_lix_resolver_file_of_another_version_than_the_gem_is_reported
    lix_shim
    FileUtils.mkdir_p(File.join(@root, ".haxelib"))

    assert_equal(
      "The build uses the Haxe library reflaxe.ruby 1.2.3, and the gem hxruby is 1.3.0. Use the same version of both. " \
      "The package is the release file reflaxe.ruby-1.3.0.zip. In the application root, run: " \
      "haxelib install ./reflaxe.ruby-1.3.0.zip --skip-dependencies && bin/rails generate hxruby:install",
      mismatch("1.3.0")
    )
    assert_nil mismatch("1.2.3")
    write("haxe_libraries/reflaxe.ruby.hxml", "-cp /checkout/src\n-D reflaxe.ruby=0.0.0\n")
    assert_nil mismatch("1.3.0")
  end

  def test_the_version_is_not_reported_without_a_library_to_compare
    assert_nil mismatch("1.3.0")
    plain_haxe
    executable("haxelib", "#!/bin/sh\nexit 1\n")
    assert_nil mismatch("1.3.0")
    write("build.hxml", "-cp src\n-main Main\n")
    executable("haxelib", "#!/bin/sh\necho \"-D $2=1.2.3\"\n")
    assert_nil mismatch("1.3.0")
  end

  private

  def mismatch(gem_version)
    HXRuby::HaxeLibraries.version_mismatch_help("build.hxml", root: @root, environment: @environment, gem_version: gem_version)
  end

  def arguments(hxml)
    HXRuby::HaxeLibraries.arguments(hxml, root: @root, environment: @environment)
  end

  def help(hxml, status)
    HXRuby::HaxeLibraries.missing_library_help(hxml, root: @root, environment: @environment, status: status)
  end

  def plain_haxe
    executable("haxe", "#!/bin/sh\nexit 0\n")
  end

  def lix_shim
    executable("haxe", "#!/bin/sh\nexec node haxeshim.js \"$@\"\n")
  end

  def executable(name, content)
    path = File.join(@bin, name)
    File.write(path, content)
    File.chmod(0o755, path)
  end

  def write(relative_path, content)
    path = File.join(@root, relative_path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end
end
