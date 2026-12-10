# typed: strict
# frozen_string_literal: true

module Admin
  class AuthoritiesController < Admin::ApplicationController
    extend T::Sig
    # Overwrite any of the RESTful controller actions to implement custom behavior
    # For example, you may want to send an email after a foo is updated.
    #
    # def update
    #   super
    #   send_foo_updated_email(requested_resource)
    # end

    # Override this method to specify custom lookup behavior.
    # This will be used to set the resource for the `show`, `edit`, and `update`
    # actions.
    #
    # def find_resource(param)
    #   Foo.find_by!(slug: param)
    # end

    # The result of this lookup will be available as `requested_resource`

    # Override this if you have certain roles that require a subset
    # this will be used to set the records shown on the `index` action.
    #
    # def scoped_resource
    #   if current_user.super_admin?
    #     resource_class
    #   else
    #     resource_class.with_less_stuff
    #   end
    # end

    # Override `resource_params` if you want to transform the submitted
    # data before it's persisted. For example, the following would turn all
    # empty values into nil values. It uses other APIs such as `resource_class`
    # and `dashboard`:
    #
    # def resource_params
    #   params.require(resource_class.model_name.param_key).
    #     permit(dashboard.permitted_attributes).
    #     transform_values { |value| value == "" ? nil : value }
    # end

    # See https://administrate-prototype.herokuapp.com/customizing_controller_actions
    # for more information

    # The broken filter loads extra columns, so its list shows them
    sig { returns(AuthorityDashboard) }
    def dashboard
      @dashboard ||= T.let(AuthorityDashboard.new(broken: broken_filter?), T.nilable(AuthorityDashboard))
    end

    # The broken filter sorts by what affects the most people, which the
    # newest-first default would otherwise replace
    sig { returns(T.nilable(Symbol)) }
    def default_sorting_attribute
      broken_filter? ? nil : super
    end

    sig { returns(T::Boolean) }
    def broken_filter?
      params[:search].to_s.split.any? { |word| word.start_with?("broken:") }
    end

    sig { void }
    def import
      authority = Authority.find(T.cast(params[:id], String))
      authorize(authority, policy_class: Admin::AuthorityPolicy)
      ImportApplicationsJob.perform_async(authority.id)
      redirect_to({ action: :show }, notice: t(".success"))
    end
  end
end
