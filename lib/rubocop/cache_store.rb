# frozen_string_literal: true

require 'json'

module RuboCop
  # @api private
  class CacheStore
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
      cache_root_override ||= options[:cache_root] if options[:cache_root]
      rubocop_cache_dir = ResultCache.cache_root(config_store, cache_root_override)
      
    end
  end
end
