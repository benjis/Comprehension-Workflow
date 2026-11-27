#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'optparse'
require 'pathname'
require 'rbconfig'

core = File.join(__dir__, 'comprehension-artifacts-core')
arguments = ARGV.dup
projects = []
slice = nil
parser = OptionParser.new do |options|
  options.on('--project DIR') { |value| projects << value }
  options.on('--slice ID') { |value| slice = value }
  options.on('-h', '--help') { exec(RbConfig.ruby, core, '--help') }
  options.on('--version') { exec(RbConfig.ruby, core, '--version') }
end

begin
  parser.order!(arguments)
  exec(RbConfig.ruby, core, 'version') if arguments == ['version']

  raise ArgumentError, 'Supply exactly one explicit --project DIR' unless projects.length == 1
  raise ArgumentError, '--slice is required' unless slice

  target = File.realpath(projects.first)
  installation = File.realpath(File.join(__dir__, '..', '..'))
  release = JSON.parse(File.read(File.join(installation, 'RELEASE.json')))
  roots = [installation, release.fetch('development_source')]
  if Pathname.new(target).ascend.any? { |path| roots.any? { |root| File.identical?(path, root) } }
    raise ArgumentError, 'The target must be outside the installed Skill and development source'
  end

  exec(RbConfig.ruby, core, '--project', target, '--slice', slice, '--', *arguments)
rescue ArgumentError, OptionParser::ParseError, JSON::ParserError, KeyError, SystemCallError => e
  warn e.message
  exit 1
end
