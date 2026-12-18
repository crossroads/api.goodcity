class StocktakeRevision < ApplicationRecord
  include Watcher
  include PushUpdatesMinimal

  belongs_to :stocktake
  belongs_to :package
  belongs_to :created_by, class_name: "User"

  before_save :unset_dirty_and_warning

  validate :validate_open_stocktake, on: [:create, :update]

  # ---------------------
  # Live updates
  # ---------------------

  after_commit :push_changes
  push_targets [ Channel::STOCK_MANAGEMENT_CHANNEL ]

  # ---------------------
  # Validations
  # ---------------------

  attr_readonly :package_id
  attr_readonly :stocktake_id

  validates :quantity, numericality: { greater_than_or_equal_to: 0 }

  # ---------------------
  # Computed properties
  # ---------------------

  watch [PackagesInventory] do |packages_inventory|
    #
    # The stocktake count is invalidated if someone performs a quantity action on the package
    #
    location = packages_inventory.location
    StocktakeRevision
      .joins(:stocktake)
      .where('stocktakes.location_id = (?)', location.id)
      .where(
        state: 'pending',
        package_id: packages_inventory.package_id
      )
      .update_all(dirty: true)
  end

  watch [OrdersPackage], on: [:update, :destroy] do |orders_package, event|
    #
    # A revision's warning is the error recorded by the last failed stocktake commit (e.g. "please undesignate
    # first"). Nothing re-evaluates it afterwards, so once the package's designations change the warning is stale.
    # Clear it; the next commit re-validates every revision and records a fresh warning if the problem remains.
    #
    next unless event == :destroy || orders_package.saved_change_to_state? || orders_package.saved_change_to_quantity?

    StocktakeRevision.clear_warnings_for_package(orders_package.package_id)
  end

  def self.clear_warnings_for_package(package_id)
    revisions = StocktakeRevision
      .joins(:stocktake)
      .where(stocktakes: { state: 'open' })
      .where(state: 'pending', package_id: package_id)
      .where.not(warning: [nil, ''])
      .to_a

    revisions.each do |revision|
      # update_columns, not update: the before_save hook would otherwise reset the dirty flag and silently
      # drop a pending re-count
      revision.update_columns(warning: '')
      revision.push_changes
    end

    revisions.map(&:stocktake).uniq.each(&:compute_counters!)
  end

  # ---------------------
  # Hook methods
  # ---------------------

  def validate_open_stocktake
    return if self.stocktake&.open?

    if self.new_record? || self.quantity_changed?
      errors.add(:base, Goodcity::InvalidStateError.new(I18n.t('stocktakes.cannot_edit_revision')))
    end
  end

  def unset_dirty_and_warning
    self.dirty    = false unless self.dirty_changed?
    self.warning  = '' if self.quantity_changed? && !self.warning_changed?
    true
  end

  # ---------------------
  # States
  # ---------------------

  state_machine :state, initial: :pending do
    state :pending, :processed, :cancelled

    event :process do
      transition pending: :processed
    end

    event :cancel do
      transition pending: :cancelled
    end
  end

  # ---------------------
  # Helpers
  # ---------------------

  def expected_quantity
    PackagesInventory::Computer.package_quantity(
      package,
      location: stocktake.location_id
    )
  end

  def computed_diff
    return 0                if cancelled?
    return processed_delta  if processed?

    quantity - expected_quantity
  end

  def loss?
    computed_diff < 0
  end

  def gain?
    computed_diff > 0
  end

  def has_variance?
    computed_diff != 0
  end
end
