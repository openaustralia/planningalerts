# frozen_string_literal: true

require "spec_helper"

# Smoke tests for every admin page. These use the administrate layout, so
# they skip have_site_layout.
describe "Admin pages" do
  # TODO: #2166 Include this in spec/spec_helper.rb instead
  include Devise::Test::IntegrationHelpers

  let(:admin) { create(:confirmed_user, name: "Avery Admin").tap { |user| user.add_role(:admin) } }
  let(:person) { create(:confirmed_user, name: "Alex Example", email: "alex@example.com") }
  let(:authority) { create(:authority, full_name: "Exampleton City Council") }
  let(:application) do
    create(:geocoded_application, authority:, council_reference: "DA-2026/123",
                                  description: "Build a granny flat")
  end
  let(:comment) do
    create(:published_comment, application:, user: person, name: "Alex Example",
                               text: "Please consider the parking")
  end
  let(:report) { create(:report, comment:, details: "This comment is abusive") }
  let(:api_key) { create(:api_key, user: person) }

  before { sign_in admin }

  def expect_working_admin_page
    expect(response).to have_http_status(:ok)
    expect(response).to have_no_broken_internal_links
    expect(response).to have_no_missing_assets
  end

  it "has the admin home page" do
    get admin_root_path

    expect_working_admin_page
    expect(response.body).to include("Administration Panel")
  end

  describe "applications" do
    before { application }

    it "lists them" do
      get admin_applications_path

      expect_working_admin_page
      expect(response.body).to include("DA-2026/123", "Exampleton City Council")
    end

    it "shows one" do
      get admin_application_path(application)

      expect_working_admin_page
      expect(response.body).to include("DA-2026/123", "Build a granny flat")
    end

    it "edits one" do
      get edit_admin_application_path(application)

      expect_working_admin_page
      expect(response.body).to include("Edit DA-2026/123")
    end
  end

  describe "authorities" do
    before { authority }

    it "lists them" do
      get admin_authorities_path

      expect_working_admin_page
      expect(response.body).to include("Exampleton City Council")
    end

    it "shows one" do
      get admin_authority_path(authority)

      expect_working_admin_page
      expect(response.body).to include("Exampleton City Council")
    end

    it "edits one" do
      get edit_admin_authority_path(authority)

      expect_working_admin_page
      expect(response.body).to include("Edit Exampleton City Council")
    end

    it "queues an import of its applications" do
      Sidekiq::Testing.fake! do
        ImportApplicationsJob.clear

        post import_admin_authority_path(authority)

        expect(ImportApplicationsJob.jobs.pluck("args")).to eq [[authority.id]]
        expect(response).to redirect_to(admin_authority_path(authority))
        expect(flash[:notice]).to eq "Queued for importing!"
      end
    end

    it "has a form for a new one" do
      get new_admin_authority_path

      expect_working_admin_page
      # administrate 0.20 titles this page with the plural, "New Authorities"
      expect(response.body).to include("New Authorit", "Full name")
    end
  end

  describe "comments" do
    before { comment }

    it "lists them" do
      get admin_comments_path

      expect_working_admin_page
      expect(response.body).to include("Please consider the parking")
    end

    it "shows one" do
      get admin_comment_path(comment)

      expect_working_admin_page
      expect(response.body).to include("Please consider the parking", "Alex Example")
    end

    it "edits one" do
      get edit_admin_comment_path(comment)

      expect_working_admin_page
      expect(response.body).to include("Please consider the parking")
    end
  end

  describe "reports" do
    before { report }

    it "lists them" do
      get admin_reports_path

      expect_working_admin_page
      expect(response.body).to include("This comment is abusive")
    end

    it "shows one" do
      get admin_report_path(report)

      expect_working_admin_page
      expect(response.body).to include("This comment is abusive")
    end
  end

  describe "users" do
    before { person }

    it "lists them" do
      get admin_users_path

      expect_working_admin_page
      expect(response.body).to include("alex@example.com")
    end

    it "shows one" do
      get admin_user_path(person)

      expect_working_admin_page
      expect(response.body).to include("Alex Example", "alex@example.com")
    end

    it "edits one" do
      get edit_admin_user_path(person)

      expect_working_admin_page
      expect(response.body).to include("Edit Alex Example")
    end
  end

  describe "API keys" do
    before { api_key }

    it "lists them" do
      get admin_api_keys_path

      expect_working_admin_page
      expect(response.body).to include("Alex Example")
    end

    it "shows one" do
      get admin_api_key_path(api_key)

      expect_working_admin_page
      expect(response.body).to include("ApiKey ##{api_key.id} (alex@example.com)")
    end

    it "edits one" do
      get edit_admin_api_key_path(api_key)

      expect_working_admin_page
      expect(response.body).to include("Edit ApiKey ##{api_key.id} (alex@example.com)")
    end
  end

  it "edits an announcement" do
    announcement = create(:announcement, body: "Planning Alerts will be offline on Sunday")

    get edit_admin_announcement_path(announcement)

    expect_working_admin_page
    expect(response.body).to include("Planning Alerts will be offline on Sunday")
  end

  it "lists the top API users" do
    DailyApiUsage.create!(api_key:, date: Time.zone.today, count: 42)

    get admin_api_usages_path(period: 30)

    expect_working_admin_page
    expect(response.body).to include("Top 50 users of the API", "Alex Example", "alex@example.com", "42")
  end

  describe "uncovered alerts" do
    def create_checked_alert(address, authority: nil)
      create(:alert, address:, authority:, authority_checked_at: Time.zone.now)
    end

    # Saved without validation, which skips the geocoding that would give it a location
    def create_unplaced_alert(address)
      alert = create(:alert, address:, authority_checked_at: Time.zone.now)
      alert.lonlat = nil
      alert.save!(validate: false)
    end

    it "reports unchecked alerts, uncovered ones by state and postcode, and authorities with no boundary or population" do
      create(:alert, created_at: Time.zone.local(2026, 12, 1, 9, 30))
      create_checked_alert("1 Example St, Exampleton NSW 2110")
      create_checked_alert("2 Example St, Exampleton NSW 2110")
      create_checked_alert("3 Sample Rd, Sampleville VIC, 3225")
      create_checked_alert("4 Sample Rd, Somewhere")
      create_checked_alert("5 Covered St, Coveredtown NSW 2000", authority: create(:authority))
      create(:authority, full_name: "Boundaryless Shire Council", morph_name: "a_scraper", state: "VIC",
                         wikidata_id: "Q12345", asgs_2021: "LGA99999")

      # These have a boundary and population, so only their codes can get them listed
      factory = RGeo::Geographic.spherical_factory(srid: 4326)
      ring = factory.linear_ring([factory.point(0, 0), factory.point(1, 0), factory.point(1, 1), factory.point(0, 0)])
      complete = { morph_name: "a_scraper", population_2021: 100, boundary: factory.multi_polygon([factory.polygon(ring)]) }

      # Codes in the wrong field, or the wrong shape, are listed
      create(:authority, full_name: "Mixed Up Shire Council", wikidata_id: "LGA11111", asgs_2021: "Q22222", **complete)
      create(:authority, full_name: "Short Code Shire Council", wikidata_id: "Q55555", asgs_2021: "LGA1234", **complete)
      create(:authority, full_name: "Junk Id Shire Council", wikidata_id: "Q123junk", asgs_2021: "LGA88888", **complete)
      # A code shared with another authority, even a disabled one, is listed for the active one
      create(:authority, full_name: "Twin One Council", wikidata_id: "Q66666", asgs_2021: "LGA55555", **complete)
      create(:authority, full_name: "Twin Two Council", disabled: true, wikidata_id: "Q77777", asgs_2021: "LGA55555", **complete)
      create(:authority, full_name: "Complete City Council", wikidata_id: "Q33333", asgs_2021: "LGA44444", **complete)

      get admin_uncovered_alerts_path

      expect(response.body).to include("Mixed Up Shire Council", "Wikidata ID: LGA11111 and ASGS 2021: Q22222")
      expect(response.body).to include("Short Code Shire Council", "ASGS 2021: LGA1234")
      expect(response.body).to include("Junk Id Shire Council", "Wikidata ID: Q123junk")
      expect(response.body).to include("Twin One Council", "ASGS 2021 LGA55555 is also used by Twin Two Council")
      expect(response.body).not_to include("Complete City Council", "Wikidata ID Q66666 is also used")
      expect(response.body.scan("Twin Two Council").size).to eq 1
      expect_working_admin_page
      expect(response.body).to include("Alerts not covered by an authority", "1 December 2026",
                                       "Boundaryless Shire Council", "Q12345", "LGA99999", "Population and Boundary")
      expect(response.body).to match(%r{NSW 2110</a></td>\s*<td>2<})
      expect(response.body).to match(%r{VIC 3225</a></td>\s*<td>1<})
      expect(response.body).not_to include("NSW 2000", "Example St", "Somewhere")
    end

    it "links each state and postcode to a map, a council search and the authority lookup" do
      create_checked_alert("1 Example St, Exampleton NSW 2110")

      get admin_uncovered_alerts_path

      expect(response.body).to include("https://www.google.com/maps/search/?api=1&amp;query=NSW+2110+postcode%2C+Australia")
      expect(response.body).to include("https://www.google.com/search?q=NSW+2110+postcode+local+council")
      expect(response.body).to include(lookup_admin_uncovered_alerts_path(state_and_postcode: "NSW 2110").gsub("&", "&amp;"))
    end

    describe "authority lookup" do
      let(:factory) { RGeo::Geographic.spherical_factory(srid: 4326) }

      # A square boundary around a point
      def boundary_around(lng, lat)
        ring = factory.linear_ring([
                                     factory.point(lng - 0.1, lat - 0.1), factory.point(lng + 0.1, lat - 0.1),
                                     factory.point(lng + 0.1, lat + 0.1), factory.point(lng - 0.1, lat + 0.1),
                                     factory.point(lng - 0.1, lat - 0.1)
                                   ])
        factory.multi_polygon([factory.polygon(ring)])
      end

      def create_checked_alert_at(address, lng, lat, authority: nil)
        create(:alert, address:, authority:, authority_checked_at: Time.zone.now, lat:, lng:, lonlat: factory.point(lng, lat))
      end

      it "lists every authority whose boundary covers the uncovered alerts in that state and postcode" do
        here = [151.15, -33.91]
        create(:authority, full_name: "Old Exampleton Council", disabled: true, morph_name: "a_scraper", boundary: boundary_around(*here))
        create(:authority, full_name: "Unscraped Shire Council", morph_name: "", boundary: boundary_around(*here))
        create(:authority, full_name: "Faraway City Council", morph_name: "a_scraper", boundary: boundary_around(140.0, -30.0))
        create_checked_alert_at("1 Example St, Exampleton NSW 2110", *here)
        create_checked_alert_at("2 Example St, Exampleton NSW 2110", *here)
        create_checked_alert_at("3 Example St, Exampleton NSW 2110", 120.0, -25.0)
        create_checked_alert_at("4 Sample Rd, Sampleville VIC 3225", *here)
        create_checked_alert_at("5 Example St, Exampleton NSW 2110", *here, authority: create(:authority))

        get lookup_admin_uncovered_alerts_path(state_and_postcode: "NSW 2110")

        expect_working_admin_page
        expect(response.body).to include("NSW 2110", "3 uncovered alerts")
        expect(response.body).to match(%r{Old Exampleton Council, NSW</a></td>\s*<td>Disabled</td>\s*<td>2<})
        expect(response.body).to match(%r{Unscraped Shire Council, NSW</a></td>\s*<td>No scraper</td>\s*<td>2<})
        expect(response.body).to include("No authority's boundary covers 1 of them")
        expect(response.body).not_to include("Faraway City Council", "Example St")
      end

      it "says when no authority's boundary covers any of them" do
        create_checked_alert_at("1 Example St, Exampleton NSW 2110", 120.0, -25.0)

        get lookup_admin_uncovered_alerts_path(state_and_postcode: "NSW 2110")

        expect_working_admin_page
        expect(response.body).to include("No authority's boundary covers 1 of them")
      end

      it "is only for admins" do
        sign_in create(:confirmed_user)

        get lookup_admin_uncovered_alerts_path(state_and_postcode: "NSW 2110")

        expect(response).to have_http_status(:forbidden)
      end
    end

    it "reports alerts with no location by state, and leaves them out of the uncovered list" do
      create_unplaced_alert("1 Example St, Exampleton NSW 2110")
      create_unplaced_alert("2 Example St, Exampleton NSW 2110")
      create_unplaced_alert("3 Sample Rd, Somewhere")
      create_checked_alert("4 Sample Rd, Sampleville VIC 3225")

      get admin_uncovered_alerts_path

      expect(response.body).to include("3 of 4 active alerts", "75.0%")
      expect(response.body).to match(%r{NSW</td>\s*<td>2<})
      expect(response.body).to include("No state at the end of the address")
      expect(response.body).to match(%r{VIC 3225</a></td>\s*<td>1<})
      expect(response.body).not_to include("NSW 2110")
    end

    it "says when only the largest state and postcode groups are listed" do
      stub_const("UncoveredAlertsReport::GROUP_LIMIT", 1)
      create_checked_alert("1 Example St, Exampleton NSW 2110")
      create_checked_alert("2 Example St, Exampleton NSW 2110")
      create_checked_alert("3 Sample Rd, Sampleville VIC 3225")

      get admin_uncovered_alerts_path

      expect(response.body).to include("Showing the 1 largest of 2 state and postcode groups")
      expect(response.body).to include("NSW 2110")
      expect(response.body).not_to include("VIC 3225")
    end

    it "is only for admins" do
      sign_in create(:confirmed_user)

      get admin_uncovered_alerts_path

      expect(response).to have_http_status(:forbidden)
    end

    %i[api_editor scraper_editor].each do |role|
      it "refuses a #{role}, who can use the admin panel but not this report" do
        user = create(:confirmed_user)
        user.add_role(role)
        sign_in user

        get admin_uncovered_alerts_path

        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  it "has the background jobs page" do
    get admin_background_jobs_path

    expect_working_admin_page
    # The page embeds the Sidekiq dashboard
    expect(response.body).to include('<iframe src="/admin/jobs"')
  end

  describe "roles" do
    let(:role) { Role.find_by!(name: "admin") }

    before { admin }

    it "lists them" do
      get admin_roles_path

      expect_working_admin_page
      # The index shows how many people have each role, not who
      expect(response.body).to include("admin", "1 user")
    end

    it "shows one" do
      get admin_role_path(role)

      expect_working_admin_page
      expect(response.body).to include("admin", "Avery Admin")
    end
  end
end
