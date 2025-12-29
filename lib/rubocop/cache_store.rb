# frozen_string_literal: true

require 'json'

module RuboCop
  # @api private
  class CacheStore
    NON_CHANGING = %i[color format formatters out debug display_time fail_level
                      fix_layout autocorrect safe_autocorrect autocorrect_all
                      cache fail_fast stdin parallel].freeze

    DL_EXTENSIONS = ::RbConfig::CONFIG
                    .values_at('DLEXT', 'DLEXT2')
                    .reject { |ext| !ext || ext.empty? }
                    .map    { |ext| ".#{ext}" }
                    .freeze

    class << self
      def source_checksum
        @source_checksum ||= begin
          digest = Digest::SHA1.new
          rubocop_extra_features
            .select { |path| File.file?(path) }
            .sort!
            .each do |path|
              digest << digest(path)
            end
          digest << RuboCop::Version::STRING << RuboCop::AST::Version::STRING
          digest.hexdigest
        end
      end

      private

      def digest(path)
        content = if path.end_with?(*DL_EXTENSIONS)
                    # Shared libraries often contain timestamps of when
                    # they were compiled and other non-stable data.
                    File.basename(path)
                  else
                    File.binread(path) # mtime not reliable
                  end
        Zlib.crc32(content).to_s
      end

      def rubocop_extra_features
        lib_root = File.join(File.dirname(__FILE__), '..')
        exe_root = File.join(lib_root, '..', 'exe')

        # Make sure to use an absolute path to prevent errors on Windows
        # when traversing the relative paths with symlinks.
        exe_root = File.absolute_path(exe_root)

        # These are all the files we have `require`d plus everything in the
        # exe directory. A change to any of them could affect the cop output
        # so we include them in the cache hash.
        source_files = $LOADED_FEATURES + Find.find(exe_root).to_a
        source_files -= ResultCache.rubocop_required_features # Rely on gem versions

        source_files
      end
    end

    def initialize(options, config_store, cache_root_override = nil)
      @relevant_options_digest = relevant_options_digest(options)
      cache_root_override ||= options[:cache_root] if options[:cache_root]
      rubocop_cache_dir = ResultCache.cache_root(config_store, cache_root_override)
      root_key = Digest::SHA1.hexdigest(config_store.for_pwd.loaded_path)
      @path = File.join(rubocop_cache_dir, "#{root_key}.json")
      @teams_files = {}.compare_by_identity
    end

    def load
      @data = begin
        JSON.load_file(@path)
      rescue SystemCallError
        {}
      end

      if @data["relevant_options_digest"] != @relevant_options_digest ||
        @data["source_checksum"] != self.class.source_checksum

        @data = {
          "source_checksum" => self.class.source_checksum,
          "relevant_options_digest" => @relevant_options_digest,
        }
      end
    end

    def lookup(team, file)
      team_offenses = lookup_team(team)
      team_offenses[file]
    end

    def store(team, file, digest, offenses)
      team_offenses = lookup_team(team)
      team_offenses[file] = [digest, offenses]
    end

    def persist
      atomic_write(@path, JSON.generate(@data, strict: true))
    end

    private

    def atomic_write(path, content)
      # TODO: error handling
      tmp_path = "#{@path}.#{rand(1_000_000)}"
      File.open(tmp_path, File::RDWR | File::CREAT | File::EXCL | File::SHARE_DELETE) do |f|
        f.write(content)
      end
      File.rename(tmp_path, path)
    end

    def lookup_team(team)
      @teams_files.fetch(team) do
        data = @data[team.loaded_path]
        checksum = team.external_dependency_checksum
        signature = team.signature
        if data.nil? || data["checksum"] != checksum || data["signature"] != signature
          data = @data[team.loaded_path] = {
            "checksum" => checksum,
            "signature" => signature,
            "files" => {},
          }
        end
        @teams_files[team] = data["files"]
      end
    end

    # Return a hash of the options given at invocation, minus the ones that have
    # no effect on which offenses and disabled line ranges are found, and thus
    # don't affect caching.
    def relevant_options_digest(options)
      options = options.reject { |key, _| NON_CHANGING.include?(key) }
      options.to_s.gsub(/[^a-z]+/i, '_')
    end
  end
end
