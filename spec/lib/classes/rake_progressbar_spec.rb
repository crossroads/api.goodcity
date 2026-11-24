require 'rails_helper'

describe RakeProgressbar do
  let(:io) { StringIO.new }

  it 'prints percentage progress and a finish line' do
    bar = described_class.new(4, io: io)
    4.times { bar.inc }
    bar.finished
    expect(io.string).to include('25% (1/4)', '100% (4/4)', 'Finished in')
  end

  it 'copes with an empty total' do
    bar = described_class.new(0, io: io)
    bar.inc
    expect(io.string).to include('100%')
  end
end
