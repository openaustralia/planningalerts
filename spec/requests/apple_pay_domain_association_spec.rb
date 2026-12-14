# frozen_string_literal: true

require "spec_helper"

describe "Apple Pay domain verification file" do
  it "is served unchanged from /.well-known" do
    get "/.well-known/apple-developer-merchantid-domain-association"

    expect(response).to have_http_status(:ok)
    expect(response.body).to eq(
      Rails.public_path.join(".well-known/apple-developer-merchantid-domain-association").binread
    )
    expect(response.body).to start_with("7B227073704964223A")
  end
end
