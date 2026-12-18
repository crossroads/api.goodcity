require 'rails_helper'

RSpec.describe StocktakeRevision, type: :model do
  let(:location) { create(:location) }
  let(:location_2) { create(:location) }
  let(:package) { create(:package) }
  let(:stocktake) { create(:stocktake, location: location) }
  let(:stocktake_revision) { create(:stocktake_revision, stocktake: stocktake, package: package) }

  before { initialize_inventory(package, location: location) }

  describe 'Associations' do
    it { is_expected.to belong_to :package }
    it { is_expected.to belong_to :stocktake }
  end

  describe 'Columns' do
    it { is_expected.to have_db_column(:stocktake_id).of_type(:integer) }
    it { is_expected.to have_db_column(:package_id).of_type(:integer) }
    it { is_expected.to have_db_column(:warning).of_type(:string) }
    it { is_expected.to have_db_column(:state).of_type(:string) }
    it { is_expected.to have_db_column(:quantity).of_type(:integer) }
    it { is_expected.to have_db_column(:dirty).of_type(:boolean) }
    it { is_expected.to have_db_column(:processed_delta).of_type(:integer) }
    it { is_expected.to have_db_column(:counted_by_ids).of_type(:jsonb) }
  end

  describe "Validations" do
    it { is_expected.to_not allow_value(-1).for(:quantity) }
  end

  describe 'Lifecycle' do
    it "sets the revision as dirty when a package quantity is modified at the stocktakes's location" do
      expect {
        Package::Operations::register_gain(package, quantity: 10, location: location)
      }.to change {
        stocktake_revision.reload.dirty
      }.from(false).to(true)
    end

    it "doesn't set the revision as dirty when a package quantity is modified at a different location" do
      expect {
        Package::Operations::register_gain(package, quantity: 10, location: location_2)
      }.not_to change {
        stocktake_revision.reload.dirty
      }
    end

    it "unsets the dirty flag on save" do
      stocktake_revision.update(dirty: true)

      expect {
        stocktake_revision.update(quantity: 888)
      }.to change {
        stocktake_revision.reload.dirty
      }.from(true).to(false)
    end
  end

  describe 'Clearing stale warnings when a designation changes' do
    let(:warning) { 'Will break the quantity required for orders (GC-00001), please undesignate first' }
    let!(:orders_package) { create(:orders_package, :with_state_designated, package: package, quantity: 1) }

    before { stocktake_revision.update_columns(warning: warning) }

    it 'clears the warning when the orders_package is cancelled' do
      expect {
        orders_package.cancel
      }.to change {
        stocktake_revision.reload.warning
      }.from(warning).to('')
    end

    it 'clears the warning when the designated quantity changes' do
      expect {
        orders_package.update!(quantity: 0)
      }.to change {
        stocktake_revision.reload.warning
      }.from(warning).to('')
    end

    it 'clears the warning when the orders_package is destroyed' do
      expect {
        orders_package.destroy!
      }.to change {
        stocktake_revision.reload.warning
      }.from(warning).to('')
    end

    it 'does not clear the warning when an unrelated orders_package attribute changes' do
      expect {
        orders_package.update!(updated_at: 1.minute.from_now)
      }.not_to change {
        stocktake_revision.reload.warning
      }
    end

    it "does not clear the warning of a revision for a different package" do
      other_package = create(:package)
      initialize_inventory(other_package, location: location)
      other_revision = create(:stocktake_revision, stocktake: stocktake, package: other_package)
      other_revision.update_columns(warning: warning)

      expect {
        orders_package.cancel
      }.not_to change {
        other_revision.reload.warning
      }
    end

    it 'does not touch revisions of a stocktake that is not open' do
      stocktake.update_columns(state: 'closed')

      expect {
        orders_package.cancel
      }.not_to change {
        stocktake_revision.reload.warning
      }
    end

    it 'does not touch revisions that are not pending' do
      stocktake_revision.update_columns(state: 'processed')

      expect {
        orders_package.cancel
      }.not_to change {
        stocktake_revision.reload.warning
      }
    end

    it 'preserves the dirty flag of a revision that needs a re-count' do
      stocktake_revision.update_columns(dirty: true)

      expect {
        orders_package.cancel
      }.not_to change {
        stocktake_revision.reload.dirty
      }.from(true)
    end

    it "recomputes the stocktake's warning counter" do
      stocktake.compute_counters!

      expect {
        orders_package.cancel
      }.to change {
        stocktake.reload.warnings
      }.from(1).to(0)
    end
  end
end
