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
end
