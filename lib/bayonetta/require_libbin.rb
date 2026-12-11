# frozen_string_literal: true

module Bayonetta
  LIBBIN_VERSION_REQUIREMENT = '~> 3.0'
end

unless $LOAD_PATH.any? { |dir| File.exist?(File.join(dir, 'libbin.rb')) }
  begin
    gem 'libbin', Bayonetta::LIBBIN_VERSION_REQUIREMENT
  rescue Gem::MissingSpecVersionError => e
    abort "bayonetta_tools requires libbin #{Bayonetta::LIBBIN_VERSION_REQUIREMENT} (#{e.message}). " \
          "Install a compatible version with: gem install --user-install 'libbin:#{Bayonetta::LIBBIN_VERSION_REQUIREMENT}'"
  rescue Gem::MissingSpecError
    # Allow loading libbin directly from $LOAD_PATH (e.g. via -I); verified below.
  end
end

require 'libbin'

libbin_version = if defined?(LibBin::VERSION)
                   Gem::Version.new(LibBin::VERSION)
                 else
                   Gem.loaded_specs['libbin']&.version
                 end

if libbin_version && !Gem::Requirement.new(Bayonetta::LIBBIN_VERSION_REQUIREMENT).satisfied_by?(libbin_version)
  abort "bayonetta_tools requires libbin #{Bayonetta::LIBBIN_VERSION_REQUIREMENT} (found #{libbin_version}). " \
        "Install a compatible version with: gem install --user-install 'libbin:#{Bayonetta::LIBBIN_VERSION_REQUIREMENT}'"
end
