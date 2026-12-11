# frozen_string_literal: true

require "spec_helper"

# What Plannies Mate needs to see which alerts no authority covers (#2423)
describe "Authorities API codes and uncovered alerts" do
  let(:admin_key) do
    user = create(:confirmed_user)
    user.add_role(:admin)
    create(:api_key, user:)
  end

  let(:boundary) do
    factory = RGeo::Geographic.spherical_factory(srid: 4326)
    ring = factory.linear_ring([factory.point(0, 0), factory.point(1, 0), factory.point(1, 1), factory.point(0, 0)])
    factory.multi_polygon([factory.polygon(ring)])
  end

  before do
    allow(LogApiCallService).to receive(:call)
    host! "api.planningalerts.org.au"
  end

  def json = response.parsed_body

  describe "GET /authorities.json" do
    before { Flipper.enable_group(:authorities_api, :admins) }

    it "includes each authority's codes and whether it has a boundary" do
      create(:authority, full_name: "Bounded Council", wikidata_id: "Q12345", asgs_2021: "LGA11111", boundary:)
      create(:authority, full_name: "Unbounded Council", wikidata_id: "", asgs_2021: nil)

      get "/authorities.json", params: { key: admin_key.value }

      authorities = json.pluck("authority").index_by { |authority| authority["full_name"] }
      expect(authorities["Bounded Council"]).to include("wikidata_id" => "Q12345", "asgs_2021" => "LGA11111", "has_boundary" => true)
      expect(authorities["Unbounded Council"]).to include("wikidata_id" => "", "asgs_2021" => nil, "has_boundary" => false)
    end
  end

  describe "GET /authorities/uncovered_alerts.json" do
    before { Flipper.enable_group(:authorities_api_uncovered_alerts, :admins) }

    def create_checked_alert(address, authority: nil)
      create(:alert, address:, authority:, authority_checked_at: Time.zone.now)
    end

    # Saved without validation, which skips the geocoding that would give it a location
    def create_unplaced_alert(address)
      alert = create(:alert, address:, authority_checked_at: Time.zone.now)
      alert.lonlat = nil
      alert.save!(validate: false)
    end

    it "gives the same counts as the admin page, without any addresses" do
      create(:alert, address: "9 Unchecked Lane, Exampleton NSW 2110", created_at: Time.zone.local(2026, 12, 1, 9, 30))
      create_unplaced_alert("1 Nowhere Parade, Exampleton NSW 2110")
      create_unplaced_alert("2 Nowhere Parade, Somewhere")
      create_checked_alert("1 Example St, Exampleton NSW 2110")
      create_checked_alert("2 Example St, Exampleton NSW 2110")
      create_checked_alert("3 Sample Rd, Sampleville VIC, 3225")
      create_checked_alert("4 Sample Rd, Somewhere")
      create_checked_alert("5 Covered St, Coveredtown NSW 2000", authority: create(:authority, population_2021: 1, boundary:))

      get "/authorities/uncovered_alerts.json", params: { key: admin_key.value }

      expect(response).to have_http_status(:ok)
      expect(json).to include(
        "active_alerts" => 8,
        "not_yet_checked" => { "count" => 1, "oldest_created_at" => "2026-12-01T09:30:00.000Z" },
        "without_location" => {
          "count" => 2,
          "by_state" => [{ "state" => "NSW", "count" => 1 }, { "state" => nil, "count" => 1 }]
        },
        "uncovered" => {
          "count" => 4,
          "without_state_and_postcode" => 1,
          "group_count" => 2,
          "group_limit" => UncoveredAlertsReport::GROUP_LIMIT,
          "by_state_and_postcode" => [
            { "state" => "NSW", "postcode" => "2110", "count" => 2 },
            { "state" => "VIC", "postcode" => "3225", "count" => 1 }
          ]
        }
      )
      expect(response.body).not_to include("Unchecked Lane", "Nowhere Parade", "Example St", "Sample Rd", "Covered St", "Somewhere")
    end

    it "lists only the largest state and postcode groups, saying how many there are" do
      stub_const("UncoveredAlertsReport::GROUP_LIMIT", 1)
      create_checked_alert("1 Example St, Exampleton NSW 2110")
      create_checked_alert("2 Example St, Exampleton NSW 2110")
      create_checked_alert("3 Sample Rd, Sampleville VIC 3225")

      get "/authorities/uncovered_alerts.json", params: { key: admin_key.value }

      expect(json["uncovered"]).to include(
        "group_count" => 2,
        "group_limit" => 1,
        "by_state_and_postcode" => [{ "state" => "NSW", "postcode" => "2110", "count" => 2 }]
      )
    end

    it "gives a null oldest date when every alert has been checked" do
      get "/authorities/uncovered_alerts.json", params: { key: admin_key.value }

      expect(json["not_yet_checked"]).to eq("count" => 0, "oldest_created_at" => nil)
    end

    it "lists active authorities missing data, with what is blank, invalid or duplicated" do
      missing = create(:authority, full_name: "Boundaryless Shire Council", state: "VIC", morph_name: "a_scraper",
                                   wikidata_id: "LGA11111", asgs_2021: "LGA55555")
      twin = create(:authority, full_name: "Twin Council", disabled: true, asgs_2021: "LGA55555")
      create(:authority, full_name: "Complete City Council", morph_name: "a_scraper", population_2021: 100, boundary:,
                         wikidata_id: "Q33333", asgs_2021: "LGA44444")

      get "/authorities/uncovered_alerts.json", params: { key: admin_key.value }

      expect(json["authorities_missing_data"]).to eq(
        [
          {
            "id" => missing.id,
            "full_name" => "Boundaryless Shire Council",
            "state" => "VIC",
            "wikidata_id" => "LGA11111",
            "asgs_2021" => "LGA55555",
            "blank" => %w[population_2021 boundary],
            "invalid" => %w[wikidata_id],
            "duplicates" => [
              { "field" => "asgs_2021", "value" => "LGA55555",
                "also_used_by" => [{ "id" => twin.id, "full_name" => "Twin Council" }] }
            ]
          }
        ]
      )
    end

    it "refuses a key whose owner does not have authorities_api_uncovered_alerts" do
      Flipper.disable(:authorities_api_uncovered_alerts)

      get "/authorities/uncovered_alerts.json", params: { key: admin_key.value }

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "no uncovered alerts api access")
    end

    it "answers only in JSON" do
      get "/authorities/uncovered_alerts.rss", params: { key: admin_key.value }

      expect(response).to have_http_status(:not_acceptable)
    end

    it "refuses a request without an API key" do
      get "/authorities/uncovered_alerts.json"

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "not authorised - use a valid api key")
    end
  end
end
