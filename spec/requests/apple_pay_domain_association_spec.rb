# frozen_string_literal: true

require "spec_helper"

describe "Apple Pay domain verification file" do
  # SHA-256 of the file exactly as Apple supplied it. Update it only when
  # Apple issues a replacement.
  let(:expected_sha256) { "2de7b483319c713bf649352f7f158f1fedbda92f546bebfe576ae0a2d2c526c6" }

  it "is served unchanged from /.well-known" do
    get "/.well-known/apple-developer-merchantid-domain-association"

    expect(response).to have_http_status(:ok)
    expect(Digest::SHA256.hexdigest(response.body)).to eq(expected_sha256)
  end
end
