# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require_relative "common"
require_relative "migration_adoption_dry_run"
require_relative "migration_parser"
require_relative "migration_source_reader"

module HXRuby
  module Generators
    class MigrationTransferError < Error; end

    # The working directory, journal, and durable file steps that a migration
    # ownership transfer and its recovery share.
    #
    # Layout under `.railshx/migration-transfer/`:
    #
    # - `lock`: held with `flock` while a transfer or recovery runs, so a
    #   recovery cannot roll back a transfer that is still running.
    # - `staging/<role>`: the after-bytes of each target, written and synced
    #   before the journal.
    # - `backup/<role>`: the before-bytes of each target that existed.
    # - `journal.json`: the undo record. It is written (through a synced
    #   temporary file and a rename) before the first file outside this
    #   directory changes, and is rewritten with state `committed` after the
    #   last one. Without a journal, no file outside this directory changed,
    #   or the transfer committed and only its cleanup was interrupted.
    #
    # The roles are fixed: `haxe` (created), `ruby` (replaced), and
    # `manifest` (replaced, or created when the app had no manifest).
    class MigrationTransferStore
      JOURNAL_FORMAT = "railshx-migration-transfer-journal"
      JOURNAL_VERSION = 1
      ROLES = %w[haxe ruby manifest].freeze
      STATES = %w[prepared committed].freeze
      MANIFEST_PATH = ".railshx/manifest.json"
      RAILSHX_DIRECTORY = ".railshx"
      HAXE_DIRECTORY = MigrationAdoptionDryRun::HAXE_OUTPUT_PATH
      HAXE_PATH_PATTERN = %r{\A#{Regexp.escape(HAXE_DIRECTORY)}/[A-Z][A-Za-z0-9]*[.]hx\z}
      # The only directories a transfer creates, so the only ones a journal
      # can ask recovery to remove (when they are empty).
      DIRECTORY_NAMES = [RAILSHX_DIRECTORY, File.dirname(HAXE_DIRECTORY), HAXE_DIRECTORY].freeze
      SHA256_PATTERN = /\A[0-9a-f]{64}\z/
      # A manifest above this size is refused rather than read into memory.
      MAX_TARGET_BYTES = 64 * 1024 * 1024

      attr_reader :root, :directory

      def initialize(application_root)
        @root = File.expand_path(application_root)
        @directory = Common.migration_transfer_path(@root)
        @lock = nil
      end

      def exists?
        File.exist?(@directory) || File.symlink?(@directory)
      end

      # Creates the working directory exclusively and takes its lock. A second
      # transfer fails here, before it stages anything.
      def create!
        Dir.mkdir(@directory, 0o700)
        lock!
        fsync_directory(File.dirname(@directory))
      rescue Errno::EEXIST
        raise MigrationTransferError, pending_message
      end

      # Takes the lock of the working directory without waiting.
      def lock!
        assert_real_directory!(@directory, Common::MIGRATION_TRANSFER_DIRECTORY)
        @lock = File.open(lock_path, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600)
        return if @lock.flock(File::LOCK_EX | File::LOCK_NB)

        @lock.close
        @lock = nil
        raise MigrationTransferError,
          "Another migration ownership transfer or recovery is running in this application. Wait for it to finish."
      end

      def unlock
        @lock&.close
        @lock = nil
      end

      def pending_message
        "A migration ownership transfer is unfinished (#{Common::MIGRATION_TRANSFER_DIRECTORY} exists). " \
          "Run `bin/rails generate hxruby:adopt --migrations --recover` first. No file changed."
      end

      def lock_path
        File.join(@directory, "lock")
      end

      def journal_path
        File.join(@directory, "journal.json")
      end

      def staged_path(role)
        File.join(@directory, "staging", role)
      end

      def backup_path(role)
        File.join(@directory, "backup", role)
      end

      def absolute(relative)
        File.join(@root, relative)
      end

      # Writes a new file, syncs it, and gives it `mode` when one is given.
      # The file must not exist: staging never replaces a file.
      def write_new(path, bytes, mode: nil)
        flags = File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW
        File.open(path, flags, 0o600) do |file|
          file.write(bytes)
          file.chmod(mode || (0o666 & ~File.umask))
          file.flush
          file.fsync
        end
      end

      def fsync_directory(path)
        File.open(path, File::RDONLY) { |directory| directory.fsync }
      rescue Errno::EINVAL, Errno::EBADF, Errno::EISDIR, NotImplementedError
        # Some file systems cannot sync a directory. The rename is still
        # atomic; only its durability across power loss is weaker.
        nil
      end

      # Writes the journal through a synced temporary file and one rename, so
      # a reader sees the complete previous journal or the complete new one.
      def write_journal(journal, checkpoint)
        temporary = "#{journal_path}.tmp"
        File.unlink(temporary) if File.exist?(temporary) || File.symlink?(temporary)
        write_new(temporary, "#{JSON.pretty_generate(journal)}\n", mode: 0o600)
        checkpoint.call(:"journal_#{journal.fetch("state")}_temporary")
        File.rename(temporary, journal_path)
        fsync_directory(@directory)
      end

      # Returns nil when no journal was published. A stale temporary journal
      # does not count: its rename never happened.
      def read_journal
        stat = File.lstat(journal_path)
        unless stat.file? && !stat.symlink?
          raise MigrationTransferError, "The migration transfer journal #{relative_journal} is not a regular file. #{manual_repair}"
        end

        validate_journal(JSON.parse(File.read(journal_path)))
      rescue Errno::ENOENT
        nil
      rescue JSON::ParserError => error
        raise MigrationTransferError, "The migration transfer journal #{relative_journal} is not valid JSON (#{error.message}). #{manual_repair}"
      end

      def relative_journal
        "#{Common::MIGRATION_TRANSFER_DIRECTORY}/journal.json"
      end

      def manual_repair
        "Recovery changed nothing. Compare each file the journal names with #{Common::MIGRATION_TRANSFER_DIRECTORY}/backup/, " \
          "restore the Rails-owned bytes by hand, then remove #{Common::MIGRATION_TRANSFER_DIRECTORY}."
      end

      # Reads a target without following a link. Returns `[:absent]`,
      # `[:irregular]`, or `[:present, sha256, bytes, mode]`.
      def read_target(relative)
        path = absolute(relative)
        stat = File.lstat(path)
        return [:irregular] unless stat.file? && !stat.symlink?
        return [:irregular] if stat.size > MAX_TARGET_BYTES

        File.open(path, File::RDONLY | File::NOFOLLOW) do |file|
          bytes = file.read(MAX_TARGET_BYTES + 1) || +""
          return [:irregular] if bytes.bytesize > MAX_TARGET_BYTES

          [:present, Digest::SHA256.hexdigest(bytes), bytes, stat.mode & 0o7777]
        end
      rescue Errno::ENOENT, Errno::ENOTDIR
        [:absent]
      rescue Errno::ELOOP
        [:irregular]
      end

      def sha256_of_file(path)
        stat = File.lstat(path)
        return nil unless stat.file? && !stat.symlink?

        Digest::SHA256.file(path).hexdigest
      rescue Errno::ENOENT
        nil
      end

      # Each existing component of a target directory must be a real
      # directory inside the application root, so no rename or unlink can
      # follow a link out of it.
      def assert_directory_chain!(relative_directory)
        segments = relative_directory.split("/")
        segments.each_index do |index|
          relative = segments[0..index].join("/")
          path = absolute(relative)
          next unless File.exist?(path) || File.symlink?(path)

          assert_real_directory!(path, relative)
        end
      end

      def assert_real_directory!(path, relative)
        stat = File.lstat(path)
        return if stat.directory? && !stat.symlink?

        raise MigrationTransferError, "Migration ownership transfer needs #{relative} to be a real directory and not a link."
      end

      # Removes the working directory after a commit, a rollback, or an
      # unprepared attempt, then the `.railshx` directory when the transfer
      # created it and it is empty.
      def remove!(created_railshx: false)
        unlock
        if File.exist?(@directory) || File.symlink?(@directory)
          assert_real_directory!(@directory, Common::MIGRATION_TRANSFER_DIRECTORY)
          FileUtils.rm_rf(@directory)
        end
        railshx = absolute(RAILSHX_DIRECTORY)
        Dir.rmdir(railshx) if created_railshx && Dir.exist?(railshx) && Dir.empty?(railshx)
        fsync_directory(Dir.exist?(railshx) ? railshx : @root)
      end

      private

      # Accepts only the journal this hxruby writes. Recovery must not guess
      # what an unknown or edited journal means.
      def validate_journal(journal)
        invalid = ->(reason) { raise MigrationTransferError, "The migration transfer journal #{relative_journal} is invalid: #{reason}. #{manual_repair}" }
        invalid.call("unknown format") unless journal.is_a?(Hash) && journal["format"] == JOURNAL_FORMAT
        invalid.call("unsupported version #{journal["version"].inspect}") unless journal["version"] == JOURNAL_VERSION
        invalid.call("unknown state #{journal["state"].inspect}") unless STATES.include?(journal["state"])
        invalid.call("the candidate is not a SHA-256") unless journal["candidate"].is_a?(String) && journal["candidate"].match?(SHA256_PATTERN)

        directories = journal["created_directories"]
        unless directories.is_a?(Array) && directories.all? { |entry| DIRECTORY_NAMES.include?(entry) } && directories.uniq == directories
          invalid.call("created_directories names a directory that a transfer never creates")
        end

        targets = journal["targets"]
        invalid.call("targets must list haxe, ruby, and manifest in that order") unless targets.is_a?(Array) && targets.map { |target| target.is_a?(Hash) ? target["role"] : nil } == ROLES
        targets.each do |target|
          role = target.fetch("role")
          path = target["path"]
          valid_path = case role
          when "haxe" then path.is_a?(String) && path.match?(HAXE_PATH_PATTERN)
          when "ruby" then path.is_a?(String) && migration_path?(path)
          when "manifest" then path == MANIFEST_PATH
          end
          invalid.call("the #{role} target has an unexpected path #{path.inspect}") unless valid_path

          before = target["before"]
          after = target["after"]
          invalid.call("the #{role} target has no after digest") unless after.is_a?(String) && after.match?(SHA256_PATTERN)
          unless before.nil? || (before.is_a?(String) && before.match?(SHA256_PATTERN))
            invalid.call("the #{role} target has an invalid before digest")
          end
          invalid.call("the haxe target must not have existed") if role == "haxe" && !before.nil?
          invalid.call("the ruby target must have existed") if role == "ruby" && before.nil?
          invalid.call("the #{role} target has equal before and after digests") if before == after
        end
        journal
      end

      def migration_path?(path)
        match = MigrationSourceReader::RELATIVE_PATH_PATTERN.match(path)
        match && MigrationSourceReader::FILE_NAME_PATTERN.match?(match[:basename])
      end
    end

    # Completes or rolls back an interrupted migration ownership transfer.
    #
    # A journal in state `prepared` means the transfer had not committed:
    # recovery restores every target that holds its after-bytes from the
    # backup (or removes it when it did not exist), in the reverse order of
    # the transfer. A journal in state `committed` means every target holds
    # its after-bytes: recovery only removes the working directory. In both
    # cases each target must hold exactly its recorded before-bytes or
    # after-bytes; any other content stops recovery without a change, because
    # the state can no longer be proven.
    class MigrationTransferRecovery
      # `store` is given only by the transfer, which already holds the lock.
      def initialize(application_root, checkpoint: nil, store: nil)
        @store = store || MigrationTransferStore.new(application_root)
        @checkpoint = checkpoint || ->(_name) {}
      end

      def run
        return report("none", "No migration ownership transfer is unfinished. No file changed.") unless @store.exists?

        @store.lock!
        journal = @store.read_journal
        if journal.nil?
          @store.remove!(created_railshx: true)
          return report("discarded", "The interrupted transfer had not changed any application file. Its working directory is removed.")
        end

        outcome = resolve(journal)
        lines = outcome == :completed ? ["The transfer had committed. RailsHx owns these files:"] : ["The transfer had not committed. Rails owns the migration again; these files are restored:"]
        journal.fetch("targets").each { |target| lines << "  #{target.fetch("role")}: #{target.fetch("path")}" }
        report(outcome == :completed ? "completed" : "rolled-back", lines.join("\n"))
      ensure
        @store.unlock
      end

      # Completes or rolls back the transfer that `journal` describes. The
      # caller holds the lock. Returns `:completed` or `:rolled_back`.
      def resolve(journal)
        store = @store
        checkpoint = @checkpoint
        targets = journal.fetch("targets")
        targets.each { |target| store.assert_directory_chain!(File.dirname(target.fetch("path"))) }
        states = targets.map { |target| [target, classify(store, target)] }
        unknown = states.find { |_target, state| state == :unknown }
        if unknown
          raise MigrationTransferError,
            "Migration transfer recovery cannot prove the state of #{unknown.first.fetch("path")}: it holds neither " \
              "the recorded before-bytes nor the recorded after-bytes. #{store.manual_repair}"
        end

        if journal.fetch("state") == "committed"
          incomplete = states.find { |_target, state| state != :after }
          if incomplete
            raise MigrationTransferError,
              "The migration transfer journal says the transfer committed, but #{incomplete.first.fetch("path")} " \
                "does not hold its recorded after-bytes. #{store.manual_repair}"
          end
          store.remove!
          return :completed
        end

        states.reverse_each do |target, state|
          next unless state == :after

          restore(store, target)
          checkpoint.call(:"rollback_#{target.fetch("role")}")
        end
        targets.each do |target|
          next if classify(store, target) == :before

          raise MigrationTransferError, "Migration transfer rollback did not restore #{target.fetch("path")}. #{store.manual_repair}"
        end
        journal.fetch("created_directories").reverse_each do |relative|
          path = store.absolute(relative)
          next unless Dir.exist?(path) && !File.symlink?(path) && Dir.empty?(path)
          next if relative == MigrationTransferStore::RAILSHX_DIRECTORY # removed with the working directory

          Dir.rmdir(path)
          store.fsync_directory(File.dirname(path))
        end
        store.remove!(created_railshx: journal.fetch("created_directories").include?(MigrationTransferStore::RAILSHX_DIRECTORY))
        :rolled_back
      end

      private

      def classify(store, target)
        state = store.read_target(target.fetch("path"))
        before = target["before"]
        after = target.fetch("after")
        case state.first
        when :absent
          before.nil? ? :before : :unknown
        when :present
          return :before if state[1] == before
          return :after if state[1] == after

          :unknown
        else
          :unknown
        end
      end

      # Restores one target with a single rename of its backup, or removes it
      # when it did not exist before. Both steps are atomic, so a crash here
      # leaves the target at its before-bytes or its after-bytes and a second
      # recovery continues.
      def restore(store, target)
        path = store.absolute(target.fetch("path"))
        before = target["before"]
        if before.nil?
          File.unlink(path)
        else
          backup = store.backup_path(target.fetch("role"))
          unless store.sha256_of_file(backup) == before
            raise MigrationTransferError,
              "The backup of #{target.fetch("path")} is missing or changed, so rollback cannot restore it. #{store.manual_repair}"
          end
          File.rename(backup, path)
        end
        store.fsync_directory(File.dirname(path))
      end

      def report(state, message)
        ["[rails:adopt:migration:recover]", "state: #{state}", message].join("\n")
      end
    end

    # Moves one reviewed Rails-owned migration to RailsHx ownership.
    #
    # The caller supplies the four values of the reviewed dry-run report:
    # candidate identity, source digest, Haxe digest, and generated-Ruby
    # digest. The transfer derives everything again from the current files
    # and stops before any write when one value differs. It then commits the
    # Haxe source, the generated Ruby migration, and the ownership manifest as
    # one journaled operation (see `MigrationTransferStore`). An ordinary error
    # after the journal rolls the operation back at once; a crash leaves the
    # journal for `MigrationTransferRecovery`.
    #
    # The generic generator `--force` and the compiler force define do not
    # reach this code: the command line refuses `--force` with a transfer.
    class MigrationOwnershipTransfer
      TRANSFER_NOTICE = "// Adopted from Rails by a reviewed hxruby:adopt transfer. Databases already ran this " \
        "migration: do not edit it; add a new migration instead."
      # The Haxe entry and the Ruby entry together identify the transfer
      # (`Common.transferred_migration_outputs`): the compiler then refuses to
      # change or drop the migration, and `hxruby:clean` keeps it.
      HAXE_KIND = Common::TRANSFER_HAXE_KIND
      HAXE_SOURCE = Common::TRANSFER_HAXE_SOURCE
      RUBY_KIND = "rails_migration"
      # The manifest `source` that the compiler records for this migration
      # (`"@:railsMigration " + fullTypeName` in `RubyCompiler`). Recording the
      # same value lets the next compile treat the file as its own output.
      RUBY_SOURCE_PREFIX = "@:railsMigration #{MigrationAdoptionDryRun::HAXE_PACKAGE}."
      RUBY_HEADER_PREFIXES = ["# Generated by RailsHx", "# Generated by reflaxe.ruby"].freeze

      Plan = Data.define(:candidate, :source, :haxe_path, :haxe_bytes, :ruby_bytes, :ruby_mode, :manifest_before, :manifest_bytes, :manifest_mode, :created_directories)
      private_constant :Plan

      def initialize(application_root, compiler: nil, checkpoint: nil)
        @root = File.expand_path(application_root)
        @store = MigrationTransferStore.new(@root)
        @dry_run = MigrationAdoptionDryRun.new(@root, compiler: compiler)
        @checkpoint = checkpoint || ->(_name) {}
      end

      def run(relative_path, candidate_id:, source_sha256:, haxe_sha256:, generated_ruby_sha256:)
        raise MigrationTransferError, @store.pending_message if @store.exists?

        plan = prepare(relative_path, candidate_id, source_sha256, haxe_sha256, generated_ruby_sha256)
        commit(plan)
        report(plan)
      end

      private

      # Every check that needs no write. The compile runs here, in a
      # disposable root, so the slow step is over before the journal exists.
      def prepare(relative_path, candidate_id, source_sha256, haxe_sha256, generated_ruby_sha256)
        source = MigrationSourceReader.new(@root).read(relative_path)
        unless source.sha256 == source_sha256
          raise MigrationTransferError,
            "#{source.relative_path} changed since the reviewed dry-run: the review names source-sha256 " \
              "#{source_sha256}, and the file now has #{source.sha256}. No file changed. Run the dry-run again and review the new report."
        end

        manifest_state = @store.read_target(MigrationTransferStore::MANIFEST_PATH)
        raise MigrationTransferError, "#{MigrationTransferStore::MANIFEST_PATH} must be a regular file and not a link. No file changed." if manifest_state.first == :irregular

        manifest = manifest_state.first == :present ? Common.parse_manifest_text(manifest_state[2], MigrationTransferStore::MANIFEST_PATH) : { "version" => Common::MANIFEST_VERSION, "outputs" => [] }
        assert_rails_owned!(source, manifest)

        candidate = MigrationParser.parse(source)
        unless candidate.candidate_id == candidate_id
          raise MigrationTransferError,
            "The candidate #{candidate_id} is not the candidate that this hxruby derives from #{source.relative_path} " \
              "(#{candidate.candidate_id}). The review belongs to another migration, or the parser or catalog identity changed. " \
              "No file changed. Run the dry-run again and review the new report."
        end

        reviewed_haxe = @dry_run.render_haxe(candidate)
        rendered_sha256 = Digest::SHA256.hexdigest(reviewed_haxe.b)
        unless rendered_sha256 == haxe_sha256
          raise MigrationTransferError,
            "This hxruby renders different Haxe for the candidate (haxe-sha256 #{rendered_sha256}) than the reviewed dry-run " \
              "(#{haxe_sha256}). No file changed. Run the dry-run again and review the new report."
        end
        unless reviewed_haxe.scan(MigrationAdoptionDryRun::DRY_RUN_NOTICE).length == 1
          raise MigrationTransferError, "The rendered Haxe does not contain the dry-run notice exactly once. No file changed."
        end

        haxe_bytes = reviewed_haxe.sub(MigrationAdoptionDryRun::DRY_RUN_NOTICE, TRANSFER_NOTICE)
        compiled = @dry_run.compile_verified(candidate, haxe_bytes)
        unless compiled.validated_source.sha256 == generated_ruby_sha256
          raise MigrationTransferError,
            "The compiler now generates different Ruby for the candidate (generated-ruby-sha256 #{compiled.validated_source.sha256}) " \
              "than the reviewed dry-run (#{generated_ruby_sha256}). No file changed. Run the dry-run again and review the new report."
        end

        haxe_path = "#{MigrationTransferStore::HAXE_DIRECTORY}/#{candidate.class_name}.hx"
        assert_destination_free!(haxe_path, candidate, manifest)
        manifest_bytes = render_manifest(manifest, haxe_path, haxe_bytes, candidate, compiled.validated_source.source)
        assert_one_file_system!(haxe_path, candidate.source_path)

        Plan.new(
          candidate: candidate,
          source: source,
          haxe_path: haxe_path,
          haxe_bytes: haxe_bytes,
          ruby_bytes: compiled.validated_source.source,
          ruby_mode: File.lstat(@store.absolute(candidate.source_path)).mode & 0o7777,
          manifest_before: manifest_state,
          manifest_bytes: manifest_bytes,
          manifest_mode: manifest_state.first == :present ? manifest_state[3] : nil,
          created_directories: missing_directories(haxe_path)
        )
      end

      # The same signals the compiler accepts as RailsHx ownership. A transfer
      # moves Rails-owned bytes only; an owned file has nothing to transfer.
      def assert_rails_owned!(source, manifest)
        reason = if manifest.fetch("outputs").any? { |entry| entry["output"] == source.relative_path }
          "#{MigrationTransferStore::MANIFEST_PATH} lists it"
        elsif RUBY_HEADER_PREFIXES.any? { |prefix| source.source.start_with?(prefix) }
          "it starts with a RailsHx generated header"
        elsif reflaxe_generated?(source.relative_path)
          "the previous compile's _GeneratedFiles.json lists it"
        end
        return unless reason

        raise MigrationTransferError,
          "Migration ownership transfer refuses #{source.relative_path}: RailsHx already owns it (#{reason}). " \
            "A transfer moves a Rails-owned migration only. No file changed."
      end

      def reflaxe_generated?(relative)
        list = File.join(@root, "_GeneratedFiles.json")
        return false unless File.file?(list) && !File.symlink?(list)

        files = JSON.parse(File.read(list))
        files = files.is_a?(Hash) ? files["filesGenerated"] : nil
        files.is_a?(Array) && files.any? { |file| file.to_s.delete_prefix("./") == relative }
      rescue JSON::ParserError
        false
      end

      def assert_destination_free!(haxe_path, candidate, manifest)
        @store.assert_directory_chain!(MigrationTransferStore::HAXE_DIRECTORY)
        @store.assert_directory_chain!(MigrationTransferStore::RAILSHX_DIRECTORY)
        unless @store.read_target(haxe_path).first == :absent
          raise MigrationTransferError,
            "Migration ownership transfer creates #{haxe_path} and never replaces a file, but the path exists. No file changed."
        end
        if manifest.fetch("outputs").any? { |entry| entry["output"] == haxe_path }
          raise MigrationTransferError, "#{MigrationTransferStore::MANIFEST_PATH} already lists #{haxe_path}. No file changed."
        end

        haxe_root = File.join(@root, "src_haxe")
        return unless Dir.exist?(haxe_root)

        Dir.glob(File.join(haxe_root, "**", "*.hx")).sort.each do |path|
          content = File.read(path)
          relative = Common.relative_path(@root, path)
          if content.include?("timestamp: #{Common.haxe_string(candidate.timestamp)}")
            raise MigrationTransferError, "#{relative} already declares migration timestamp #{candidate.timestamp}. No file changed."
          end
          if content.include?("className: #{Common.haxe_string(candidate.class_name)}")
            raise MigrationTransferError, "#{relative} already declares migration class #{candidate.class_name}. No file changed."
          end
        end
      end

      # One rename cannot cross file systems. Stop before the journal instead
      # of failing between two renames.
      def assert_one_file_system!(haxe_path, ruby_path)
        devices = [File.dirname(haxe_path), File.dirname(ruby_path), MigrationTransferStore::RAILSHX_DIRECTORY].map do |relative|
          File.stat(nearest_existing(@store.absolute(relative))).dev
        end
        return if devices.uniq.length == 1

        raise MigrationTransferError,
          "Migration ownership transfer needs src_haxe, db/migrate, and .railshx on one file system, because each file " \
            "moves into place with one atomic rename. No file changed."
      end

      def nearest_existing(path)
        path = File.dirname(path) until File.exist?(path)
        path
      end

      def missing_directories(haxe_path)
        names = [MigrationTransferStore::RAILSHX_DIRECTORY]
        segments = File.dirname(haxe_path).split("/")
        segments.each_index { |index| names << segments[0..index].join("/") }
        names.reject { |relative| File.exist?(@store.absolute(relative)) }
      end

      def render_manifest(manifest, haxe_path, haxe_bytes, candidate, ruby_bytes)
        outputs = manifest.fetch("outputs").reject { |entry| [haxe_path, candidate.source_path].include?(entry["output"]) }
        outputs << {
          "output" => haxe_path,
          "kind" => HAXE_KIND,
          "source" => HAXE_SOURCE,
          "sha256" => Digest::SHA256.hexdigest(haxe_bytes.b),
        }
        outputs << {
          "output" => candidate.source_path,
          "kind" => RUBY_KIND,
          "source" => "#{RUBY_SOURCE_PREFIX}#{candidate.class_name}",
          "sha256" => Digest::SHA256.hexdigest(ruby_bytes.b),
        }
        next_manifest = { "version" => Common::MANIFEST_VERSION, "outputs" => outputs.sort_by { |entry| entry.fetch("output") } }
        "#{JSON.pretty_generate(next_manifest)}\n"
      end

      def targets(plan)
        manifest_before = plan.manifest_before.first == :present ? plan.manifest_before[1] : nil
        [
          { "role" => "haxe", "path" => plan.haxe_path, "before" => nil, "after" => sha(plan.haxe_bytes) },
          { "role" => "ruby", "path" => plan.candidate.source_path, "before" => plan.source.sha256, "after" => sha(plan.ruby_bytes) },
          { "role" => "manifest", "path" => MigrationTransferStore::MANIFEST_PATH, "before" => manifest_before, "after" => sha(plan.manifest_bytes) },
        ]
      end

      def sha(bytes)
        Digest::SHA256.hexdigest(bytes.b)
      end

      # Stage, journal, verify again, then move each file into place. See
      # `MigrationTransferStore` for the recovery meaning of each step.
      def commit(plan)
        journal = nil
        owns_directory = false
        mutating = false
        created_railshx = !File.exist?(@store.absolute(MigrationTransferStore::RAILSHX_DIRECTORY))
        Dir.mkdir(@store.absolute(MigrationTransferStore::RAILSHX_DIRECTORY), 0o755) if created_railshx
        @store.create!
        owns_directory = true
        @checkpoint.call(:after_lock)

        stage(plan)
        @checkpoint.call(:after_staging)

        journal = {
          "format" => MigrationTransferStore::JOURNAL_FORMAT,
          "version" => MigrationTransferStore::JOURNAL_VERSION,
          "state" => "prepared",
          "candidate" => plan.candidate.candidate_id,
          "created_directories" => plan.created_directories,
          "targets" => targets(plan),
        }
        @store.write_journal(journal, @checkpoint)
        @checkpoint.call(:after_journal)

        verify_unchanged(plan, journal)
        @checkpoint.call(:after_verify)

        # From here on, files outside the working directory change.
        mutating = true
        plan.created_directories.each do |relative|
          next if relative == MigrationTransferStore::RAILSHX_DIRECTORY

          path = @store.absolute(relative)
          Dir.mkdir(path, 0o755) unless Dir.exist?(path)
          @store.fsync_directory(File.dirname(path))
        end
        @checkpoint.call(:after_directories)

        place_new("haxe", plan.haxe_path)
        @checkpoint.call(:after_haxe)
        replace("ruby", plan.candidate.source_path)
        @checkpoint.call(:after_ruby)
        if plan.manifest_before.first == :present
          replace("manifest", MigrationTransferStore::MANIFEST_PATH)
        else
          place_new("manifest", MigrationTransferStore::MANIFEST_PATH)
        end
        @checkpoint.call(:after_manifest)

        @store.write_journal(journal.merge("state" => "committed"), @checkpoint)
        @checkpoint.call(:after_commit)
      rescue StandardError, SignalException => error
        raise roll_back_attempt(error, owns_directory, mutating, created_railshx)
      else
        finish
      end

      def stage(plan)
        Dir.mkdir(File.join(@store.directory, "staging"), 0o700)
        Dir.mkdir(File.join(@store.directory, "backup"), 0o700)
        @store.write_new(@store.staged_path("haxe"), plan.haxe_bytes)
        @store.write_new(@store.staged_path("ruby"), plan.ruby_bytes, mode: plan.ruby_mode)
        @store.write_new(@store.staged_path("manifest"), plan.manifest_bytes, mode: plan.manifest_mode)
        @store.write_new(@store.backup_path("ruby"), plan.source.source, mode: plan.ruby_mode)
        if plan.manifest_before.first == :present
          @store.write_new(@store.backup_path("manifest"), plan.manifest_before[2], mode: plan.manifest_mode)
        end
        %w[staging backup].each { |name| @store.fsync_directory(File.join(@store.directory, name)) }
        @store.fsync_directory(@store.directory)
      end

      # The last read before the first change outside the working directory.
      # The compile took seconds, so the inputs are read and hashed again;
      # the staged and backup copies are checked against the journal too.
      def verify_unchanged(plan, journal)
        begin
          current = MigrationSourceReader.new(@root).read(plan.candidate.source_path)
        rescue Error => error
          raise MigrationTransferError, "#{plan.candidate.source_path} changed during the transfer (#{error.message})."
        end
        unless current.sha256 == plan.source.sha256
          raise MigrationTransferError, "#{plan.candidate.source_path} changed during the transfer: it now has source-sha256 #{current.sha256}."
        end
        unless @store.read_target(plan.haxe_path).first == :absent
          raise MigrationTransferError, "#{plan.haxe_path} appeared during the transfer."
        end
        manifest_now = @store.read_target(MigrationTransferStore::MANIFEST_PATH)
        unless manifest_now.first == plan.manifest_before.first && manifest_now[1] == plan.manifest_before[1]
          raise MigrationTransferError, "#{MigrationTransferStore::MANIFEST_PATH} changed during the transfer."
        end
        journal.fetch("targets").each do |target|
          role = target.fetch("role")
          unless @store.sha256_of_file(@store.staged_path(role)) == target.fetch("after")
            raise MigrationTransferError, "The staged #{role} file does not match the journal."
          end
          next if target["before"].nil?
          next if @store.sha256_of_file(@store.backup_path(role)) == target["before"]

          raise MigrationTransferError, "The #{role} backup does not match the journal."
        end
      end

      # Creates a target that did not exist. A hard link fails when the path
      # exists, so this never replaces a file that appeared after the check.
      def place_new(role, relative)
        target = @store.absolute(relative)
        File.link(@store.staged_path(role), target)
        @checkpoint.call(:"#{role}_linked")
        File.unlink(@store.staged_path(role))
        @store.fsync_directory(File.dirname(target))
        @store.fsync_directory(File.dirname(@store.staged_path(role)))
      end

      def replace(role, relative)
        target = @store.absolute(relative)
        File.rename(@store.staged_path(role), target)
        @store.fsync_directory(File.dirname(target))
      end

      # Removes the working directory of a committed transfer. A failure here
      # leaves only bookkeeping: recovery sees the committed journal, or no
      # journal, and keeps the transferred files.
      def finish
        @store.remove!
      rescue StandardError => error
        raise MigrationTransferError,
          "The migration ownership transfer committed, but RailsHx could not remove #{Common::MIGRATION_TRANSFER_DIRECTORY} " \
            "(#{error.message}). Run `bin/rails generate hxruby:adopt --migrations --recover` to finish."
      end

      # Undoes an attempt that failed in this process. Before the first change
      # outside the working directory, removing that directory is enough, even
      # when another writer changed an input (the final check exists to catch
      # that). After it, the recovery rollback restores the before-bytes.
      #
      # A failure to create the working directory means another transfer owns
      # it, so nothing is removed then.
      def roll_back_attempt(error, owns_directory, mutating, created_railshx)
        return error if error.is_a?(MigrationTransferError) && !owns_directory && !created_railshx

        if owns_directory && mutating
          MigrationTransferRecovery.new(@root, store: @store).resolve(@store.read_journal)
        elsif owns_directory
          @store.remove!(created_railshx: created_railshx)
        elsif created_railshx
          railshx = @store.absolute(MigrationTransferStore::RAILSHX_DIRECTORY)
          Dir.rmdir(railshx) if Dir.exist?(railshx) && Dir.empty?(railshx)
        end
        message = error.is_a?(MigrationTransferError) ? error.message : "#{error.class}: #{error.message}"
        MigrationTransferError.new("Migration ownership transfer stopped and rolled back: #{message} Rails still owns the migration.")
      rescue Error => recovery_error
        MigrationTransferError.new(
          "Migration ownership transfer stopped (#{error.message}) and could not roll back (#{recovery_error.message}). " \
            "Run `bin/rails generate hxruby:adopt --migrations --recover`."
        )
      ensure
        @store.unlock
      end

      def report(plan)
        candidate = plan.candidate
        [
          "[rails:adopt:migration:transfer]",
          "source: #{candidate.source_path}",
          "candidate: #{candidate.candidate_id}",
          "source-sha256: #{plan.source.sha256}",
          "haxe: #{plan.haxe_path} sha256=#{sha(plan.haxe_bytes)}",
          "ruby: #{candidate.source_path} sha256=#{sha(plan.ruby_bytes)}",
          "manifest: #{MigrationTransferStore::MANIFEST_PATH} sha256=#{sha(plan.manifest_bytes)}",
          "owner: railshx",
          "next: add `import #{MigrationAdoptionDryRun::HAXE_PACKAGE}.#{candidate.class_name};` to the main class of build.hxml, " \
            "so each compile emits #{candidate.source_path} with the same bytes. A compile that would change or drop it stops with RHX2025.",
          "next: bundle exec rake hxruby:compile, then bundle exec rake hxruby:check.",
        ].join("\n")
      end
    end

    private_constant :MigrationTransferError
    private_constant :MigrationTransferStore
    private_constant :MigrationTransferRecovery
    private_constant :MigrationOwnershipTransfer
  end
end
