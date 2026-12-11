# frozen_string_literal: true

require "spec_helper"

describe "Admin authority list" do
  # TODO: #2166 Include this in spec/spec_helper.rb instead
  include Devise::Test::IntegrationHelpers

  before { sign_in(create(:confirmed_user).tap { |user| user.add_role(:admin) }) }

  describe "show page" do
    let(:authority) { create(:authority, short_name: "Logan") }

    def application(reference, hidden: false)
      create(:geocoded_application, authority:, council_reference: reference, hidden:, hidden_reason: hidden ? "Personal information" : nil)
    end

    def shown
      get admin_authority_path(authority)
      response.body
    end

    it "links the slug to the public page" do
      expect(shown).to include(%(<a href="/authorities/logan">logan</a>))
    end

    it "counts applications and how many are hidden" do
      application("DA-1")
      application("DA-2")
      application("DA-3", hidden: true)
      expect(shown).to include("3 (1 hidden)")
    end

    it "counts comments, how many are published, and how many of those are hidden" do
      on = application("DA-1")
      create(:comment, application: on)
      create_list(:published_comment, 2, application: on)
      create(:published_comment, application: on, hidden: true)
      group = Nokogiri::HTML(shown).xpath("//fieldset[legend='Comments']")
      expect(group.css("dt").text.squish).to eq "Total"
      expect(group.css("dd").text.squish).to eq "4 (1 hidden out of 3 published)"
    end

    it "links the GitHub issue" do
      GithubIssue.create!(authority:, github_repo: "planningalerts-scrapers/issues", github_number: 123)
      expect(shown).to include(%(<a href="https://github.com/planningalerts-scrapers/issues/issues/123">#123</a>))
    end

    it "leaves the GitHub issue blank when there isn't one" do
      issue = Nokogiri::HTML(shown).at_css("dt#github_issue + dd")
      expect(response).to have_http_status(:ok)
      expect(issue.inner_html.strip).to be_empty
    end
  end

  def broken_authority(name, alerts:, population:)
    create(:authority, full_name: name, morph_name: "planningalerts-scrapers/example", population_2021: population).tap do |authority|
      create_list(:alert, alerts, authority:)
    end
  end

  describe "filtered to broken" do
    before do
      broken_authority("Few Alerts Council", alerts: 1, population: 900_000)
      broken_authority("Unknown Population Council", alerts: 2, population: nil)
      broken_authority("Small Council", alerts: 2, population: 100)
      broken_authority("Most Alerts Council", alerts: 3, population: 10)
      broken_authority("Big Council", alerts: 2, population: 5_000)
      get admin_authorities_path, params: { search: "broken:" }
    end

    it "shows the alerts, last new application and population" do
      expect(response.body).to include("Alerts", "Last new application", "Population 2021", "never")
    end

    it "lists the most alerts first, then the largest population, then no population" do
      names = ["Most Alerts Council", "Big Council", "Small Council", "Unknown Population Council", "Few Alerts Council"]
      positions = names.map { |name| response.body.index(name) }
      expect(positions).to all(be_an(Integer))
      expect(positions).to eq positions.sort
    end
  end

  it "leaves the extra columns off other lists" do
    create(:authority, full_name: "Some Council")
    get admin_authorities_path
    expect(response.body).to include("Some Council")
    expect(response.body).not_to include("Last new application")
  end
end
