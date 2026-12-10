# typed: strict
# frozen_string_literal: true

require "administrate/base_dashboard"

class AuthorityDashboard < Administrate::BaseDashboard
  extend T::Sig

  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  ATTRIBUTE_TYPES = T.let({
    id: Field::Number,
    # Only loaded by the broken filter (see BROKEN_COLLECTION_ATTRIBUTES)
    alert_count: Field::Number,
    last_new_application_at: LastNewApplicationField,
    applications: ApplicationCountsField,
    asgs_2021: Field::String,
    broken_after_days: BrokenAfterDaysField,
    comments: CommentCountsField,
    disabled: YesNoBooleanField,
    email: Field::String,
    full_name: Field::String,
    github_issue: GithubIssueField,
    last_scraper_run_log: Field::Text,
    morph_name: MorphNameField,
    population_2021: Field::Number,
    scraper_authority_label: Field::String,
    short_name: Field::String,
    short_name_encoded: AuthoritySlugField,
    state: Field::String,
    website_url: UrlField,
    wikidata_id: WikidataField,
    versions: Field::PaperTrail
  }.freeze, T::Hash[Symbol, T.untyped])

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = T.let(%i[
    full_name
    state
    email
  ].freeze, T::Array[Symbol])

  # The list filtered to broken, with what helps decide which to fix first
  BROKEN_COLLECTION_ATTRIBUTES = T.let(%i[
    full_name
    state
    email
    alert_count
    population_2021
    last_new_application_at
  ].freeze, T::Array[Symbol])

  sig { params(broken: T::Boolean).void }
  def initialize(broken: false)
    super()
    @broken = broken
  end

  sig { returns(T::Array[Symbol]) }
  def collection_attributes
    @broken ? BROKEN_COLLECTION_ATTRIBUTES : super
  end

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = T.let(
    {
      "Name" => %i[full_name short_name short_name_encoded],
      "Details" => %i[state email wikidata_id website_url population_2021 asgs_2021],
      "Scraping" => %i[morph_name scraper_authority_label disabled broken_after_days github_issue applications last_scraper_run_log],
      "Comments" => %i[comments],
      "History" => %i[versions]
    }.freeze, T::Hash[String, T::Array[Symbol]]
  )

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  FORM_ATTRIBUTES = T.let(
    {
      "Name" => %i[full_name short_name],
      "Details" => %i[state email wikidata_id website_url population_2021],
      "Scraping" => %i[morph_name scraper_authority_label disabled broken_after_days]
    }.freeze, T::Hash[String, T::Array[Symbol]]
  )

  FORM_ATTRIBUTES_EDIT = T.let(
    {
      "" => %i[full_name],
      "Details" => %i[state email wikidata_id website_url population_2021],
      "Scraping" => %i[morph_name scraper_authority_label disabled broken_after_days]
    }.freeze, T::Hash[String, T::Array[Symbol]]
  )

  # COLLECTION_FILTERS
  # a hash that defines filters that can be used while searching via the search
  # field of the dashboard.
  #
  # For example to add an option to search for open resources by typing "open:"
  # in the search field:
  #
  #   COLLECTION_FILTERS = {
  #     open: ->(resources) { resources.where(open: true) }
  #   }.freeze
  COLLECTION_FILTERS = T.let({
    active: ->(resources) { resources.active },
    disabled: ->(resources) { resources.where(disabled: true) },
    # The ones affecting the most people first
    broken: lambda { |resources|
      resources.broken.with_alert_count_and_last_new_application
               .order(Arel.sql("alert_count DESC, population_2021 DESC NULLS LAST, authorities.id"))
    },
    working: ->(resources) { resources.working },
    # TODO: #2168 This is only needed temporarily while we're filling out the data. Get rid of it when we can.
    empty_wikidata: ->(resources) { resources.active.where(wikidata_id: nil) }
  }.freeze, T::Hash[Symbol, T.untyped])

  # Overwrite this method to customize how authorities are displayed
  # across all pages of the admin dashboard.

  sig { params(authority: Authority).returns(String) }
  def display_resource(authority)
    authority.full_name
  end
end
