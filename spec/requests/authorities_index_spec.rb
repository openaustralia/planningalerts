# frozen_string_literal: true

require "spec_helper"

# The index loads only some authority columns, so this makes sure everything
# the page asks of each authority, including its broken limit, is loaded.
describe "Authorities index" do
  let(:authority) { create(:authority, full_name: "Wombat District Council", short_name: "Wombat") }

  before { create(:geocoded_application, authority:, date_scraped: 20.days.ago) }

  # The page's legend always says "Possibly broken", so look only at the authority's row
  def authority_row
    Capybara.string(response.body).find("tr", text: "Wombat District Council")
  end

  it "marks an authority possibly broken when its newest application is older than the default limit" do
    get "/authorities"

    expect(response).to have_http_status(:ok)
    expect(authority_row).to have_content("Possibly broken")
  end

  it "does not mark it possibly broken when the authority's own limit is longer" do
    authority.update!(broken_after_days: 33)

    get "/authorities"

    expect(response).to have_http_status(:ok)
    expect(authority_row).to have_no_content("Possibly broken")
  end
end
