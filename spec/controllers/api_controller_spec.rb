# frozen_string_literal: true

require "spec_helper"

describe ApiController do
  before do
    # Disable the logging of the API call to elasticsearch
    allow(LogApiCallService).to receive(:call).and_return(nil)
  end

  render_views

  shared_examples "an authenticated API" do
    shared_examples "not authorised" do
      it { expect(subject.status).to eq 401 }
      it { expect(subject.body).to eq '{"error":"not authorised - use a valid api key"}' }
    end

    shared_examples "not authorised disabled" do
      it { expect(subject.status).to eq 401 }
      it { expect(subject.body).to eq '{"error":"not authorised - api key is disabled"}' }
    end

    shared_examples "not authorised expired" do
      it { expect(subject.status).to eq 401 }
      it { expect(subject.body).to eq '{"error":"not authorised - api key has expired"}' }
    end

    context "when no API key is given" do
      subject { get method, params: params.merge(key: nil) }

      include_examples "not authorised"
    end

    context "when invalid API key is given" do
      subject { get method, params: params.merge(key: "jsdfhsd") }

      include_examples "not authorised"
    end

    context "when user has API access disabled" do
      subject do
        key = create(:api_key, disabled: true)
        get method, params: params.merge(key: key.value)
      end

      include_examples "not authorised disabled"
    end

    context "when user has an expired api key" do
      subject do
        key = create(:api_key, expires_at: 7.days.ago)
        get method, params: params.merge(key: key.value)
      end

      include_examples "not authorised expired"
    end
  end

  let(:key) { create(:api_key) }

  describe "#authorities" do
    before { Flipper.enable(:authorities_api) }

    it_behaves_like "an authenticated API" do
      let(:method) { :authorities }
      let(:params) { { format: "json" } }
    end

    it "refuses a key whose owner does not have authorities_api" do
      Flipper.disable(:authorities_api)

      get :authorities, params: { key: key.value, format: "json" }

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).to eq('{"error":"no authorities api access"}')
    end

    it "allows a key whose owner is in a group with authorities_api" do
      Flipper.disable(:authorities_api)
      Flipper.enable_group(:authorities_api, :scraper_editors)
      user = create(:confirmed_user)
      user.add_role(:scraper_editor)

      get :authorities, params: { key: create(:api_key, user:).value, format: "json" }

      expect(response).to have_http_status(:ok)
    end

    it "returns list of enabled authorities ordered by state and name" do
      _authority1 = create(:authority,
                           state: "VIC",
                           full_name: "Melbourne City Council",
                           population_2021: 50000)
      _authority2 = create(:authority,
                           state: "NSW",
                           full_name: "Sydney City Council",
                           population_2021: 100000)
      create(:authority, disabled: true) # Should not appear

      get :authorities, params: { key: key.value, format: "json" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.count).to eq(2)

      # Should be ordered by state then name (NSW before VIC)
      expect(response.parsed_body[0]["authority"]["state"]).to eq("NSW")
      expect(response.parsed_body[1]["authority"]["state"]).to eq("VIC")

      # Each authority in the response should include the expected fields
      response.parsed_body.each do |item|
        authority = item["authority"]
        expect(authority).to be_a(Hash)
        expect(authority.keys).to include(
          "id",
          "state",
          "full_name",
          "short_name",
          "slug",
          "morph_name",
          "scraper_authority_label",
          "population_2021",
          "broken"
        )
      end
    end

    describe "stats and log lines" do
      before { Flipper.enable_group(:authorities_api_stats, :admins) }

      let(:admin_key) do
        user = create(:confirmed_user)
        user.add_role(:admin)
        create(:api_key, user:)
      end

      let(:stats_fields) do
        %w[
          last_application_scraped_at last_application_updated_at last_application_received_on
          first_application_scraped_at week_count month_count total_count median_per_week github_issue alert_count
        ]
      end

      def authority_json(api_key, extra_params = {})
        get :authorities, params: { key: api_key.value, format: "json" }.merge(extra_params)
        expect(response).to have_http_status(:ok)
        response.parsed_body.first["authority"]
      end

      it "leaves the response unchanged without either param" do
        create(:authority, last_scraper_run_log: "a log")

        expect(authority_json(admin_key).keys).to contain_exactly(
          "id", "state", "full_name", "short_name", "slug", "morph_name",
          "scraper_authority_label", "population_2021", "broken", "broken_after_days",
          "wikidata_id", "asgs_2021", "website_url", "has_boundary"
        )
      end

      it "includes the council's website" do
        create(:authority, website_url: "https://www.example.nsw.gov.au")

        expect(authority_json(admin_key)["website_url"]).to eq("https://www.example.nsw.gov.au")
      end

      [{ stats: "1" }, { last_log_lines: "10" }].each do |extra_params|
        it "refuses #{extra_params.keys.first} for a key whose owner does not have authorities_api_stats" do
          create(:authority)

          get :authorities, params: { key: key.value, format: "json" }.merge(extra_params)

          expect(response).to have_http_status(:unauthorized)
          expect(response.body).to eq('{"error":"no authorities api stats access"}')
        end
      end

      describe "stats=1" do
        around do |example|
          # A Wednesday, at midday so no application falls near a day boundary
          Timecop.freeze(Time.utc(2026, 12, 9, 12)) { example.run }
        end

        it "adds the stats for each authority" do
          authority = create(:authority)
          # Weeks start on Sunday. Week of 25 Oct has 1, weeks of 1 to 22 Nov have 0,
          # week of 29 Nov has 2 and week of 6 Dec has 2, so the median of non-empty weeks is 2
          oldest = create(:application, authority:, council_reference: "1", date_scraped: 40.days.ago)
          create(:application, authority:, council_reference: "2", date_scraped: 10.days.ago, date_received: 3.days.ago.to_date)
          create(:application, authority:, council_reference: "3", date_scraped: 9.days.ago)
          create(:application, authority:, council_reference: "4", date_scraped: 2.days.ago, date_received: 20.days.ago.to_date)
          create(:application, authority:, council_reference: "5", date_scraped: 1.day.ago)
          oldest.update!(date_scraped: 1.hour.ago)
          GithubIssue.create!(authority:, github_repo: "planningalerts-scrapers/example", github_number: 42)
          # Counts only active alerts linked to this authority
          create_list(:alert, 2, authority:)
          create(:unsubscribed_alert, authority:)
          create(:alert, authority: create(:authority, disabled: true))

          json = authority_json(admin_key, stats: "1")

          expect(json.slice(*stats_fields)).to eq(
            "last_application_scraped_at" => 1.day.ago.as_json,
            "last_application_updated_at" => 1.hour.ago.as_json,
            "last_application_received_on" => 3.days.ago.to_date.as_json,
            "first_application_scraped_at" => 40.days.ago.as_json,
            "week_count" => 2,
            "month_count" => 4,
            "total_count" => 5,
            "median_per_week" => 2,
            "github_issue" => { "github_repo" => "planningalerts-scrapers/example", "github_number" => 42 },
            "alert_count" => 2
          )
        end

        it "returns nulls and zero counts for an authority with no applications" do
          create(:authority)

          json = authority_json(admin_key, stats: "1")

          expect(json.slice(*stats_fields)).to eq(
            "last_application_scraped_at" => nil,
            "last_application_updated_at" => nil,
            "last_application_received_on" => nil,
            "first_application_scraped_at" => nil,
            "week_count" => 0,
            "month_count" => 0,
            "total_count" => 0,
            "median_per_week" => nil,
            "github_issue" => nil,
            "alert_count" => 0
          )
        end

        it "does not add the log lines" do
          create(:authority, last_scraper_run_log: "a log")

          expect(authority_json(admin_key, stats: "1")).not_to have_key("last_log_lines")
        end
      end

      describe "last_log_lines" do
        it "adds the last N lines of the scraper log, without their line endings" do
          create(:authority, last_scraper_run_log: "line 1\nline 2\nline 3\n")

          expect(authority_json(admin_key, last_log_lines: "2")["last_log_lines"]).to eq(["line 2", "line 3"])
        end

        it "removes Windows line endings too" do
          create(:authority, last_scraper_run_log: "line 1\r\nline 2\r\n")

          expect(authority_json(admin_key, last_log_lines: "10")["last_log_lines"]).to eq(["line 1", "line 2"])
        end

        it "adds the whole log when it is shorter than N lines" do
          create(:authority, last_scraper_run_log: "line 1\nline 2")

          expect(authority_json(admin_key, last_log_lines: "10")["last_log_lines"]).to eq(["line 1", "line 2"])
        end

        it "returns an empty list when the log is empty" do
          create(:authority, last_scraper_run_log: "")

          expect(authority_json(admin_key, last_log_lines: "10")["last_log_lines"]).to eq([])
        end

        it "returns null when there is no log" do
          create(:authority, last_scraper_run_log: nil)

          json = authority_json(admin_key, last_log_lines: "10")

          expect(json).to have_key("last_log_lines")
          expect(json["last_log_lines"]).to be_nil
        end

        it "returns at most 1000 lines" do
          create(:authority, last_scraper_run_log: (1..1005).map { |n| "line #{n}\n" }.join)

          lines = authority_json(admin_key, last_log_lines: "2000")["last_log_lines"]

          expect(lines.count).to eq(1000)
          expect(lines.first).to eq("line 6")
        end

        it "reads a leading zero as decimal, not octal" do
          create(:authority, last_scraper_run_log: (1..12).map { |n| "line #{n}\n" }.join)

          expect(authority_json(admin_key, last_log_lines: "010")["last_log_lines"].count).to eq(10)
        end

        %w[0 -1 abc 0x10].each do |value|
          it "ignores #{value}, as it is not a positive integer" do
            create(:authority, last_scraper_run_log: "a log")

            expect(authority_json(admin_key, last_log_lines: value)).not_to have_key("last_log_lines")
          end
        end

        it "does not add the stats" do
          create(:authority, last_scraper_run_log: "a log")

          expect(authority_json(admin_key, last_log_lines: "10").keys).not_to include(*stats_fields)
        end
      end
    end
  end

  describe "#all" do
    describe "rss" do
      it "does not support rss" do
        key.update(bulk: true)
        expect { get :all, params: { format: "rss", key: key.value } }.to raise_error ActionController::UnknownFormat
      end
    end

    describe "json" do
      it_behaves_like "an authenticated API" do
        let(:method) { :all }
        let(:params) { { format: "js" } }
      end

      it "errors if valid api key is given but no bulk api access" do
        result = create(:geocoded_application, id: 10, date_scraped: Time.utc(2001, 1, 1))
        # rubocop:disable RSpec/MessageChain
        allow(Application).to receive_message_chain(:where, :paginate).and_return([result])
        # rubocop:enable RSpec/MessageChain
        get :all, params: { key: key.value, format: "js" }
        expect(response).to have_http_status(:unauthorized)
        expect(response.body).to eq('{"error":"no bulk api access"}')
      end

      it "finds recent applications if api key is given" do
        key.update(bulk: true)
        authority = create(:authority, full_name: "Acme Local Planning Authority")
        result = create(:geocoded_application, id: 10, date_scraped: Time.utc(2001, 1, 1), authority:)
        # rubocop:disable RSpec/MessageChain
        allow(Application).to receive_message_chain(:where, :paginate).and_return([result])
        # rubocop:enable RSpec/MessageChain
        get :all, params: { key: key.value, format: "js" }
        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to eq(
          "application_count" => 1,
          "max_id" => 10,
          "applications" => [{
            "application" => {
              "id" => 10,
              "council_reference" => "001",
              "address" => "A test address",
              "description" => "Pretty",
              "info_url" => "http://foo.com",
              "comment_url" => nil,
              "lat" => 1.0,
              "lng" => 2.0,
              "date_scraped" => "2001-01-01T00:00:00.000Z",
              "date_received" => nil,
              "on_notice_from" => nil,
              "on_notice_to" => nil,
              "authority" => {
                "full_name" => "Acme Local Planning Authority"
              }
            }
          }]
        )
      end

      it "does not move the cursor backwards when all the applications after since_id are hidden" do
        key.update(bulk: true)
        create(:geocoded_application, id: 10, date_scraped: Time.utc(2001, 1, 1))
        create(:geocoded_application, :hidden, id: 20, date_scraped: Time.utc(2001, 1, 2))

        get :all, params: { key: key.value, since_id: 20, format: "js" }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to include(
          "application_count" => 0,
          "max_id" => 20
        )
      end

      it "returns max_id 0 rather than null when there is no since_id and nothing is visible" do
        key.update(bulk: true)
        create(:geocoded_application, :hidden, id: 10, date_scraped: Time.utc(2001, 1, 1))

        get :all, params: { key: key.value, format: "js" }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to include(
          "application_count" => 0,
          "max_id" => 0
        )
      end
    end
  end

  describe "#suburb_postcode" do
    # TODO: #2161 Make errors work with rss format
    it_behaves_like "an authenticated API" do
      let(:method) { :suburb_postcode }
      let(:params) { { format: "js", postcode: "2780" } }
    end

    it_behaves_like "an authenticated API" do
      let(:method) { :suburb_postcode }
      let(:params) { { format: "js", suburb: "Katoomba" } }
    end

    it "finds recent applications for a postcode" do
      result = Application.none
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none
      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:order).and_return(scope1)
      allow(scope1).to receive(:where).with(postcode: "2780").and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).with(nil).and_return(scope4)
      allow(scope4).to receive(:per).with(100).and_return(result)
      get :suburb_postcode, params: { key: key.value, format: "rss", postcode: "2780" }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications in 2780")
    end

    it "supports json api version 1" do
      authority = create(:authority, full_name: "Acme Local Planning Authority")
      application = create(:geocoded_application, id: 10, date_scraped: Time.utc(2001, 1, 1), authority:)
      result = Application.where(id: application.id)
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none
      allow(result).to receive(:total_pages).and_return(5)
      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:order).and_return(scope1)
      allow(scope1).to receive(:where).and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).and_return(scope4)
      allow(scope4).to receive(:per).and_return(result)
      get :suburb_postcode, params: { key: key.value, format: "js", postcode: "2780" }
      expect(response.parsed_body).to eq(
        [{
          "application" => {
            "id" => 10,
            "council_reference" => "001",
            "address" => "A test address",
            "description" => "Pretty",
            "info_url" => "http://foo.com",
            "comment_url" => nil,
            "lat" => 1.0,
            "lng" => 2.0,
            "date_scraped" => "2001-01-01T00:00:00.000Z",
            "date_received" => nil,
            "on_notice_from" => nil,
            "on_notice_to" => nil,
            "authority" => {
              "full_name" => "Acme Local Planning Authority"
            }
          }
        }]
      )
    end

    it "supports json api version 2" do
      authority = create(:authority, full_name: "Acme Local Planning Authority")
      application = create(:geocoded_application, id: 10, date_scraped: Time.utc(2001, 1, 1), authority:)
      result = Application.where(id: application.id)
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none
      allow(result).to receive(:total_pages).and_return(5)
      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:order).and_return(scope1)
      allow(scope1).to receive(:where).and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).and_return(scope4)
      allow(scope4).to receive(:per).and_return(result)
      get :suburb_postcode, params: { key: key.value, format: "js", v: "2", postcode: "2780" }
      expect(response.parsed_body).to eq(
        "application_count" => 1,
        "page_count" => 5,
        "applications" => [{
          "application" => {
            "id" => 10,
            "council_reference" => "001",
            "address" => "A test address",
            "description" => "Pretty",
            "info_url" => "http://foo.com",
            "comment_url" => nil,
            "lat" => 1.0,
            "lng" => 2.0,
            "date_scraped" => "2001-01-01T00:00:00.000Z",
            "date_received" => nil,
            "on_notice_from" => nil,
            "on_notice_to" => nil,
            "authority" => {
              "full_name" => "Acme Local Planning Authority"
            }
          }
        }]
      )
    end

    it "supports geojson" do
      authority = create(:authority, full_name: "Acme Local Planning Authority")
      application = create(:geocoded_application, id: 10, date_scraped: Time.utc(2001, 1, 1), authority:)
      result = Application.where(id: application.id)
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none
      allow(result).to receive(:total_pages).and_return(5)
      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:order).and_return(scope1)
      allow(scope1).to receive(:where).and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).and_return(scope4)
      allow(scope4).to receive(:per).and_return(result)
      get :suburb_postcode, params: { key: key.value, format: "geojson", postcode: "2780" }
      # rubocop:disable Rails/ResponseParsedBody
      expect(JSON.parse(response.body)).to eq(
        "type" => "FeatureCollection",
        "features" => [
          {
            "type" => "Feature",
            "geometry" => { "type" => "Point", "coordinates" => [2.0, 1.0] },
            "properties" => {
              "id" => 10,
              "council_reference" => "001",
              "address" => "A test address",
              "description" => "Pretty",
              "info_url" => "http://foo.com",
              "comment_url" => nil,
              "date_scraped" => "2001-01-01T00:00:00.000Z",
              "date_received" => nil,
              "on_notice_from" => nil,
              "on_notice_to" => nil,
              "authority" => {
                "full_name" => "Acme Local Planning Authority"
              }
            }
          }
        ]
      )
      # rubocop:enable Rails/ResponseParsedBody
    end

    it "finds recent applications for a suburb" do
      result = Application.none
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none
      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:order).and_return(scope1)
      allow(scope1).to receive(:where).with(suburb: "Katoomba").and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).with(nil).and_return(scope4)
      allow(scope4).to receive(:per).with(100).and_return(result)
      get :suburb_postcode, params: { key: key.value, format: "rss", suburb: "Katoomba" }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications in Katoomba")
    end

    describe "search by suburb and state" do
      it "finds recent applications for a suburb and state" do
        result = Application.none
        scope1 = Application.none
        scope2 = Application.none
        scope3 = Application.none
        scope4 = Application.none
        scope5 = Application.none
        visible_scope = Application.none
        allow(Application).to receive(:visible).and_return(visible_scope)
        allow(visible_scope).to receive(:order).and_return(scope1)
        allow(scope1).to receive(:where).with(suburb: "Katoomba").and_return(scope2)
        allow(scope2).to receive(:where).with(state: "NSW").and_return(scope3)
        allow(scope3).to receive(:includes).and_return(scope4)
        allow(scope4).to receive(:page).with(nil).and_return(scope5)
        allow(scope5).to receive(:per).with(100).and_return(result)
        get :suburb_postcode, params: { key: key.value, format: "rss", suburb: "Katoomba", state: "NSW" }
        expect(assigns[:applications]).to eq(result)
        expect(assigns[:description]).to eq("Recent applications in Katoomba, NSW")
      end
    end

    describe "search by suburb, state and postcode" do
      it "finds recent applications for a suburb, state and postcode" do
        result = Application.none
        scope1 = Application.none
        scope2 = Application.none
        scope3 = Application.none
        scope4 = Application.none
        scope5 = Application.none
        scope6 = Application.none
        visible_scope = Application.none
        allow(Application).to receive(:visible).and_return(visible_scope)
        allow(visible_scope).to receive(:order).and_return(scope1)
        allow(scope1).to receive(:where).with(suburb: "Katoomba").and_return(scope2)
        allow(scope2).to receive(:where).with(state: "NSW").and_return(scope3)
        allow(scope3).to receive(:where).with(postcode: "2780").and_return(scope4)
        allow(scope4).to receive(:includes).and_return(scope5)
        allow(scope5).to receive(:page).with(nil).and_return(scope6)
        allow(scope6).to receive(:per).with(100).and_return(result)
        get :suburb_postcode, params: { key: key.value, format: "rss", suburb: "Katoomba", state: "NSW", postcode: "2780" }
        expect(assigns[:applications]).to eq(result)
        expect(assigns[:description]).to eq("Recent applications in Katoomba, NSW, 2780")
      end
    end
  end

  describe "#point" do
    # Calls using address are no longer supported. See
    # https://github.com/openaustralia/planningalerts/issues/1356
    let(:result) { Application.none }

    before do
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none

      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:where).and_return(scope1)
      allow(scope1).to receive(:reorder).and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).and_return(scope4)
      allow(scope4).to receive(:per).and_return(result)
    end

    it "errors when using deprecated API call" do
      get :point, params: { format: "rss", address: "24 Bruce Road Glenbrook" }
      expect(response.body).to eq("Bad request: Invalid parameter(s) used: address")
      expect(response).to have_http_status(:bad_request)
    end

    it_behaves_like "an authenticated API" do
      let(:method) { :point }
      let(:params) { { format: "js", lat: 1.0, lng: 2.0 } }
    end

    it "finds recent applications near the point" do
      get :point, params: { key: key.value, format: "rss", lat: 1.0, lng: 2.0, radius: 4000 }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications within 4 km of 1.0,2.0")
    end

    it "finds recent applications near the point using the old parameter name" do
      get :point, params: { key: key.value, format: "rss", lat: 1.0, lng: 2.0, area_size: 4000 }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications within 4 km of 1.0,2.0")
    end

    it "uses a search radius of 2000 when none is specified" do
      get :point, params: { key: key.value, format: "rss", lat: 1.0, lng: 2.0 }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications within 2 km of 1.0,2.0")
    end

    it "logs the api call" do
      Timecop.freeze do
        # There is some truncation that happens in the serialisation
        expected_time = Time.at(Time.zone.now.to_f).utc
        allow(LogApiCallService).to receive(:call)
        Sidekiq::Testing.inline! do
          get :point, params: { key: key.value, format: "rss", lat: 1.0, lng: 2.0, radius: 4000 }
        end
        expect(LogApiCallService).to have_received(:call).with(
          time: expected_time,
          key:,
          ip_address: "0.0.0.0",
          query: "/applications.rss?key=#{CGI.escape(key.value)}&lat=1.0&lng=2.0&radius=4000",
          params: {
            "controller" => "api",
            "action" => "point",
            "format" => "rss",
            "lat" => "1.0",
            "lng" => "2.0",
            "key" => key.value,
            "radius" => "4000"
          },
          user_agent: "Rails Testing"
        )
      end
    end
  end

  describe "#area" do
    it_behaves_like "an authenticated API" do
      let(:method) { :area }
      let(:params) do
        { format: "js", bottom_left_lat: 1.0, bottom_left_lng: 2.0,
          top_right_lat: 3.0, top_right_lng: 4.0 }
      end
    end

    it "finds recent applications in an area" do
      result = Application.none
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none
      scope4 = Application.none
      visible_scope = Application.none
      allow(Application).to receive(:visible).and_return(visible_scope)
      allow(visible_scope).to receive(:order).and_return(scope1)
      allow(scope1).to receive(:where).with(lat: "1.0".."3.0", lng: "2.0".."4.0").and_return(scope2)
      allow(scope2).to receive(:includes).and_return(scope3)
      allow(scope3).to receive(:page).with(nil).and_return(scope4)
      allow(scope4).to receive(:per).with(100).and_return(result)

      get :area, params: {
        key: key.value,
        format: "rss",
        bottom_left_lat: 1.0,
        bottom_left_lng: 2.0,
        top_right_lat: 3.0,
        top_right_lng: 4.0
      }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications in the area (1.0,2.0) (3.0,4.0)")
    end
  end

  describe "#authority" do
    it_behaves_like "an authenticated API" do
      let(:method) { :authority }
      let(:params) { { format: "js", authority_id: "blue_mountains" } }
    end

    it "finds recent applications for an authority" do
      authority = build(:authority, full_name: "Blue Mountains City Council", state: "NSW")
      result = Application.none
      scope1 = Application.none
      scope2 = Application.none
      scope3 = Application.none

      allow(Authority).to receive(:find_short_name_encoded).with("blue_mountains").and_return(authority)
      allow(authority).to receive(:applications).and_return(scope1)
      allow(scope1).to receive(:includes).and_return(scope2)
      allow(scope2).to receive(:page).with(nil).and_return(scope3)
      allow(scope3).to receive(:per).with(100).and_return(result)

      get :authority, params: { key: key.value, format: "rss", authority_id: "blue_mountains" }
      expect(assigns[:applications]).to eq(result)
      expect(assigns[:description]).to eq("Recent applications from Blue Mountains City Council, NSW")
    end
  end

  describe "#date_scraped" do
    it_behaves_like "an authenticated API" do
      let(:method) { :date_scraped }
      let(:params) { { format: "js", date_scraped: "2015-05-06" } }
    end

    context "when valid api key is given but no bulk api access" do
      subject(:page) { get :date_scraped, params: { key: create(:api_key).value, format: "js", date_scraped: "2015-05-06" } }

      it { expect(page.status).to eq 401 }
      it { expect(page.body).to eq '{"error":"no bulk api access"}' }
    end

    context "with valid authentication" do
      subject(:page) { get :date_scraped, params: { key: key.value, format: "js", date_scraped: "2015-05-06" } }

      let(:key) { create(:api_key, bulk: true) }

      before do
        5.times do
          create(:geocoded_application, date_scraped: Time.utc(2015, 5, 5, 12, 0, 0))
          create(:geocoded_application, date_scraped: Time.utc(2015, 5, 6, 12, 0, 0))
        end
      end

      it { expect(page).to be_successful }
      it { expect(JSON.parse(page.body).count).to eq 5 }

      context "when invalid date" do
        subject(:page) { get :date_scraped, params: { key: key.value, format: "js", date_scraped: "foobar" } }

        it { expect(page).not_to be_successful }
        it { expect(page.body).to eq '{"error":"invalid date_scraped"}' }
      end
    end
  end

  describe "hidden applications" do
    let(:authority) { create(:authority, full_name: "Acme Local Planning Authority", short_name: "acme") }
    let!(:visible_application) do
      create(:geocoded_application, id: 1, authority:, council_reference: "V1", date_scraped: Time.utc(2015, 5, 6, 12, 0, 0))
    end
    let!(:hidden_application) do
      create(:geocoded_application, :hidden, id: 2, authority:, council_reference: "H1", date_scraped: Time.utc(2015, 5, 6, 12, 0, 0))
    end

    def returned_ids
      response.parsed_body.map { |a| a["application"]["id"] }
    end

    it "is not included in the authority endpoint" do
      get :authority, params: { key: key.value, format: "js", authority_id: "acme" }
      expect(returned_ids).to eq [visible_application.id]
      expect(returned_ids).not_to include(hidden_application.id)
    end

    it "is not included in the suburb_postcode endpoint" do
      get :suburb_postcode, params: { key: key.value, format: "js", suburb: "Sydney" }
      expect(returned_ids).to eq [visible_application.id]
      expect(returned_ids).not_to include(hidden_application.id)
    end

    it "is not included in the point endpoint" do
      get :point, params: { key: key.value, format: "js", lat: 1.0, lng: 2.0, radius: 1000 }
      expect(returned_ids).to eq [visible_application.id]
      expect(returned_ids).not_to include(hidden_application.id)
    end

    it "is not included in the area endpoint" do
      get :area, params: { key: key.value, format: "js", bottom_left_lat: 0.0, bottom_left_lng: 1.0, top_right_lat: 2.0, top_right_lng: 3.0 }
      expect(returned_ids).to eq [visible_application.id]
      expect(returned_ids).not_to include(hidden_application.id)
    end

    context "with a bulk api key" do
      let(:key) { create(:api_key, bulk: true) }

      it "is not included in the date_scraped endpoint" do
        get :date_scraped, params: { key: key.value, format: "js", date_scraped: "2015-05-06" }
        expect(returned_ids).to eq [visible_application.id]
        expect(returned_ids).not_to include(hidden_application.id)
      end

      it "is not included in the all endpoint" do
        get :all, params: { key: key.value, format: "js" }
        expect(response.parsed_body["application_count"]).to eq 1
        expect(response.parsed_body["applications"].map { |a| a["application"]["id"] }).to eq [visible_application.id]
        expect(response.parsed_body["applications"].map { |a| a["application"]["id"] }).not_to include(hidden_application.id)
      end
    end
  end
end
