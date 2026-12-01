#!/usr/bin/env ruby
# Normalize only application asset/code-generation declarations in a disposable
# dependency-resolution manifest. The checkout's pubspec is never changed.
require 'psych'

path = ARGV.fetch(0)
manifest = Psych.safe_load(File.read(path), aliases: false)
abort 'invalid pubspec' unless manifest.is_a?(Hash) && manifest['flutter'].is_a?(Hash)
%w[generate assets fonts shaders].each { |key| manifest['flutter'].delete(key) }
File.write(path, Psych.dump(manifest))
