# frozen_string_literal: true

require "spec_helper"

describe "Under the hood page for an authority" do
  # TODO: #2166 Include this in spec/spec_helper.rb instead
  include Devise::Test::IntegrationHelpers

  let(:authority) { create(:authority, short_name: "Logan", morph_name: "planningalerts-scrapers/logan") }

  def admin_links
    get authority_under_the_hood_path(authority.short_name_encoded)
    Nokogiri::HTML(response.body).css("a").select { |a| a["href"].to_s.start_with?("/admin/") }.map { |a| [a.text.squish, a["href"]] }
  end

  it "links an admin to view or edit the authority in admin" do
    sign_in(create(:confirmed_user).tap { |user| user.add_role(:admin) })
    expect(admin_links).to eq [["View", "/admin/authorities/#{authority.id}"], ["edit", "/admin/authorities/#{authority.id}/edit"]]
  end

  it "puts the admin item first in what to do next" do
    sign_in(create(:confirmed_user).tap { |user| user.add_role(:admin) })
    get authority_under_the_hood_path(authority.short_name_encoded)
    expect(response.body.index("the administration entry")).to be < response.body.index("Report or view scraper issues")
  end

  it "has no admin links for someone signed in who isn't an admin" do
    sign_in(create(:confirmed_user))
    expect(admin_links).to be_empty
  end

  it "has no admin links when signed out" do
    expect(admin_links).to be_empty
  end
end
