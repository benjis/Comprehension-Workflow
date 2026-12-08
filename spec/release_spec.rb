# frozen_string_literal: true

require 'open3'
require 'rbconfig'

RSpec.describe 'Skill package command' do
  it 'reports the version from the checkout' do
    checkout = File.expand_path('..', __dir__)
    executable = File.join(checkout, 'bin/release')
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, executable, '--version')

    expect(status).to be_success, stderr
    expect(stdout).to eq(File.read(File.join(checkout, 'VERSION')))
  end
end
