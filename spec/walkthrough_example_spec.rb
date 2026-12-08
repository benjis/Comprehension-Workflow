# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative 'fixtures/walkthrough/stock_reservation'

RSpec.describe WalkthroughFixture::StockReservation do
  it 'provides distinct outcomes for an exact reservation and insufficient stock' do
    expect(described_class.reserve(available_units: 6, requested_units: 6)).to eq(status: :reserved, available_units: 0)
    refused = described_class.reserve(available_units: 6, requested_units: 7)
    expect(refused).to eq(status: :insufficient_stock, available_units: 6)
    expect { described_class.reserve(available_units: 6, requested_units: 0) }.to raise_error(ArgumentError)
  end

  def git(project, *args)
    output, status = Open3.capture2e('git', '-C', project, *args)
    expect(status).to be_success, output
    output
  end

  it 'keeps recorded, staged, and working source distinct during read-only inspection' do
    Dir.mktmpdir('cw-walkthrough-source') do |project|
      filename = 'stock_reservation.rb'
      pinned = File.binread(File.join(__dir__, 'fixtures/walkthrough', filename))
      path = File.join(project, filename)
      File.binwrite(path, pinned)
      git(project, 'init', '-q')
      git(project, 'add', filename)
      git(project, '-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test', '-c', 'commit.gpgsign=false',
          '-c', 'core.hooksPath=/dev/null', 'commit', '-qm', 'Record fixture')
      commit = git(project, 'rev-parse', 'HEAD').strip
      File.binwrite(path, "#{pinned}\n# Staged clarification\n")
      git(project, 'add', filename)
      working = "#{File.binread(path)}# Working clarification\n"
      File.binwrite(path, working)
      status = git(project, 'status', '--porcelain')

      expect(git(project, 'show', "#{commit}:#{filename}")).to eq(pinned)
      staged = git(project, 'diff', '--no-ext-diff', '--no-textconv', '--cached', '--', filename)
      unstaged = git(project, 'diff', '--no-ext-diff', '--no-textconv', '--', filename)
      expect(staged).to include('+# Staged clarification')
      expect(staged).not_to include('Working clarification')
      expect(unstaged).to include('+# Working clarification')
      expect(git(project, 'status', '--porcelain')).to eq(status)
      expect(File.binread(path)).to eq(working)
    end
  end
end
