# typed: strict
# frozen_string_literal: true

require "administrate/field/base"

# Links to the GitHub issue tracking an authority's scraper, if there is one
class GithubIssueField < Administrate::Field::Base
  extend T::Sig

  sig { returns(T.nilable(String)) }
  def to_s
    issue = T.let(data, T.nilable(GithubIssue))
    "##{issue.github_number}" if issue
  end

  sig { returns(T.nilable(String)) }
  def url
    issue = T.let(data, T.nilable(GithubIssue))
    "https://github.com/#{issue.github_repo}/issues/#{issue.github_number}" if issue
  end
end
