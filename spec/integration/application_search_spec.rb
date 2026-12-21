# frozen_string_literal: true

require "spec_helper"

# Full text search through the real Elasticsearch. The rest of the suite turns
# Searchkick off, so without this an upgrade to searchkick, elasticsearch,
# faraday, multi_json or oj (which multi_json uses to read and write the JSON)
# could break search with every other spec still passing.
describe Application, ".search" do
  include RealServiceHelpers

  around do |example|
    with_real_http(Rails.configuration.x.elasticsearch_url) do
      skip_unless_reachable("Elasticsearch") { Searchkick.client.cluster.health }
      example.run
      described_class.searchkick_index.delete if described_class.searchkick_index.exists?
    end
  end

  it "reads and writes the JSON with oj, as production does" do
    expect(MultiJson.adapter.to_s).to eq "MultiJson::Adapters::Oj"
  end

  it "indexes applications and finds the matching one" do
    tree = create(:geocoded_application, description: "Remove one tree – café “courtyard” 😀")
    create(:geocoded_application, description: "Erect a two storey dwelling")

    described_class.reindex

    results = described_class.search("tree", fields: [:description], highlight: { tag: "<em>" })
    expect(results.to_a).to eq [tree]
    expect(results.highlights.first[:description]).to include "<em>tree</em>"
  end

  it "keeps the index up to date as an application changes" do
    application = create(:geocoded_application, description: "Erect a carport")
    described_class.reindex

    # Inline rather than the model's :async, so the update reaches the index before the search
    Searchkick.callbacks(:inline) { application.update!(description: "Erect a garage") }
    described_class.searchkick_index.refresh

    expect(described_class.search("garage", fields: [:description]).to_a).to eq [application]
    expect(described_class.search("carport", fields: [:description]).to_a).to be_empty
  end
end
