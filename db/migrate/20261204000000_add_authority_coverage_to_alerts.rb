# frozen_string_literal: true

# Records which active authority covers each alert, so we can report the alerts
# that no active authority covers. See #2398.
class AddAuthorityCoverageToAlerts < ActiveRecord::Migration[7.2]
  def change
    add_reference :alerts, :authority, type: :integer, foreign_key: { on_delete: :nullify }, index: true
    add_column :alerts, :authority_checked_at, :datetime, precision: nil

    # Set when an authority starts or stops covering an area, so alerts checked
    # before then are checked again. Imports touch updated_at daily, so it can't be used.
    add_column :authorities, :coverage_changed_at, :datetime, precision: nil
    # So existing authorities are never null, which would hide them from the recheck comparison
    reversible do |direction|
      direction.up { execute "UPDATE authorities SET coverage_changed_at = COALESCE(created_at, NOW())" }
    end

    # Lets "which authority covers this point" use an index. geography is far too slow here.
    add_index :authorities, "(boundary::geometry)", using: :gist, name: "index_authorities_on_boundary_geometry"
  end
end
