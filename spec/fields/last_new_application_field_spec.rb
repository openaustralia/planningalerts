# frozen_string_literal: true

require "spec_helper"

describe LastNewApplicationField do
  include ActiveSupport::Testing::TimeHelpers

  def shown(data)
    travel_to(Time.utc(2026, 12, 10, 12)) { described_class.new(:last_new_application_at, data, :index).to_s }
  end

  it("says never with no applications") { expect(shown(nil)).to eq "never" }
  it("gives the date and whole months ago") { expect(shown(Time.utc(2026, 5, 11))).to eq "11 May 2026 (6 months ago)" }
  it("counts a month once the day is reached") { expect(shown(Time.utc(2026, 5, 10))).to eq "10 May 2026 (7 months ago)" }
  it("says one month in the singular") { expect(shown(Time.utc(2026, 11, 1))).to eq "1 Nov 2026 (1 month ago)" }
  it("counts across years") { expect(shown(Time.utc(2024, 12, 10))).to eq "10 Dec 2024 (24 months ago)" }
  it("says less than a month") { expect(shown(Time.utc(2026, 11, 20))).to eq "20 Nov 2026 (less than a month ago)" }
end
