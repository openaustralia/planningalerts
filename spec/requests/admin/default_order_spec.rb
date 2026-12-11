# frozen_string_literal: true

require "spec_helper"

describe "Admin index default order" do
  # TODO: #2166 Include this in spec/spec_helper.rb instead
  include Devise::Test::IntegrationHelpers

  before do
    sign_in(create(:confirmed_user).tap { |user| user.add_role(:admin) })
    # Created oldest first, with names in the opposite order to their ids
    create(:authority, full_name: "Aardvark Council")
    create(:authority, full_name: "Zebra Council")
  end

  def positions(*names)
    names.map { |name| response.body.index(name) }
  end

  it "lists the newest first" do
    get admin_authorities_path
    newest, oldest = positions("Zebra Council", "Aardvark Council")
    expect(newest).to be < oldest
  end

  it "still sorts by a column heading when one is clicked" do
    get admin_authorities_path, params: { authority: { order: "full_name", direction: "asc" } }
    first, second = positions("Aardvark Council", "Zebra Council")
    expect(first).to be < second
  end
end
