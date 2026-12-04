# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: github_issues
#
#  id            :bigint           not null, primary key
#  github_number :integer          not null
#  github_repo   :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  authority_id  :integer          not null
#
# Indexes
#
#  index_github_issues_on_authority_id  (authority_id)
#
# Foreign Keys
#
#  fk_rails_...  (authority_id => authorities.id)
#
class GithubIssue < ApplicationRecord
  extend T::Sig
  belongs_to :authority

  # Use the GitHub API to get the issue state
  sig { params(client: Octokit::Client).returns(String) }
  def state(client)
    github_issue(client).state
  end

  sig { params(client: Octokit::Client).returns(T::Boolean) }
  def closed?(client)
    state(client) == "closed"
  end

  # Add label to issue on github. If the label already is there it does nothing
  sig { params(client: Octokit::Client, name: String).void }
  def add_label!(client, name)
    client.add_labels_to_an_issue(github_repo, github_number, [name])
  end

  private

  sig { params(client: Octokit::Client).returns(T.untyped) }
  def github_issue(client)
    @github_issue ||= T.let(client.issue(github_repo, github_number), T.nilable(Sawyer::Resource))
  end
end
