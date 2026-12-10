# frozen_string_literal: true

require "spec_helper"

describe UpdateAlertAuthoritiesJob do
  it "checks which authority covers each alert" do
    allow(UpdateAlertAuthoritiesService).to receive(:call)

    described_class.new.perform

    expect(UpdateAlertAuthoritiesService).to have_received(:call)
  end
end
