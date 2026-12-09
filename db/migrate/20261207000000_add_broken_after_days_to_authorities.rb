# frozen_string_literal: true

class AddBrokenAfterDaysToAuthorities < ActiveRecord::Migration[7.1]
  def change
    add_column :authorities, :broken_after_days, :integer,
               comment: "Days without a new application before the authority counts as broken. NULL means the application default"
  end
end
