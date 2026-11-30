#!/usr/bin/env ruby
# frozen_string_literal: true

require 'optparse'
require 'pathname'
require 'rbconfig'

bin = __dir__
core = File.join(bin, 'comprehension-artifacts-core')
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
  installation = File.expand_path('../..', bin)
  if Pathname.new(target).ascend.any? { |path| path.to_s == installation }
    raise ArgumentError, 'The target must be outside the installed Skill'
  end

  exec(RbConfig.ruby, core, '--project', target, '--slice', slice, '--', *arguments)
rescue ArgumentError, OptionParser::ParseError, SystemCallError => e
  warn e.message
  exit 1
end
