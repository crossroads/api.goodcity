require "rails_helper"

RSpec.describe Api::V1::StocktakeRevisionsController, type: :controller do
  let(:entitled_user) { create(:user, :with_can_manage_stocktake_revisions_permission) }
  let(:other_user) { create(:user) }
  let(:location) { create(:location) }
  let(:stocktake) { create(:stocktake, location: location) }
  let(:parsed_body) { JSON.parse(response.body) }

  let(:package_1) { create(:package, received_quantity: 10) }
  let(:package_2) { create(:package, received_quantity: 10) }
  let(:package_3) { create(:package, received_quantity: 10) }
  let(:package_4) { create(:package, received_quantity: 10) }

  before do
    touch(stocktake)
    initialize_inventory(package_1, package_2, package_3, package_4, location: location)
    create(:stocktake_revision, package: package_1, stocktake: stocktake, quantity: 12)  # we counted more
    create(:stocktake_revision, package: package_2, stocktake: stocktake, quantity: 8)   # we counted less
    create(:stocktake_revision, package: package_3, stocktake: stocktake, quantity: 10)  # we counted the same amount
  end

  describe "POST /stocktake_revisions" do
    let(:payload) {
      { quantity: 3, package_id: package_4.id, state: 'pending', stocktake_id: stocktake.id }
    }

    context "as a user without the 'can_manage_stocktake_revisions' permission" do
      before { generate_and_set_token(other_user) }

      it "returns 403" do
        post :create, params: { stocktake_revision: payload }
        expect(response.status).to eq(403)
      end
    end

    context "as a user with correct permissions" do
      before { generate_and_set_token(entitled_user) }

      it "returns 201" do
        post :create, params: { stocktake_revision: payload }
        expect(response.status).to eq(201)
      end

      it "creates a new revision" do
        expect {
          post :create, params: { stocktake_revision: payload }
        }.to change(StocktakeRevision, :count).by(1)

        expect(parsed_body["stocktake_revision"]["quantity"]).to eq(payload[:quantity])
        expect(parsed_body["stocktake_revision"]["package_id"]).to eq(payload[:package_id])
        expect(parsed_body["stocktake_revision"]["state"]).to eq("pending")
        expect(parsed_body["stocktake_revision"]["stocktake_id"]).to eq(stocktake.id)
      end

      it "adds the user id in the counted_by_ids field" do
        expect {
          post :create, params: { stocktake_revision: payload }
        }.to change(StocktakeRevision, :count).by(1)

        rev = StocktakeRevision.last
        expect(rev.counted_by_ids).to be_an_instance_of(Array)
        expect(rev.counted_by_ids).to eq([entitled_user.id])
      end

      it "defaults to a 'pending' state if missing" do
        expect {
          post :create, params: { stocktake_revision: payload.except(:state) }
        }.to change(StocktakeRevision, :count).by(1)

        expect(parsed_body["stocktake_revision"]["quantity"]).to eq(payload[:quantity])
        expect(parsed_body["stocktake_revision"]["package_id"]).to eq(payload[:package_id])
        expect(parsed_body["stocktake_revision"]["state"]).to eq("pending")
        expect(parsed_body["stocktake_revision"]["stocktake_id"]).to eq(stocktake.id)
      end

      it "fails to create a revision if it already exists for that package" do
        expect {
          post :create, params:{ stocktake_revision: payload.merge({ package_id: package_3.id }) }
        }.to change(StocktakeRevision, :count).by(0)

        expect(response.status).to eq(409)
        expect(parsed_body['error']).to eq('A record already exists')
      end

      it "fails to create a revision if the stocktake isnt open" do
        stocktake.update(state: 'awaiting_process')

        expect {
          post :create, params:{ stocktake_revision: payload }
        }.to change(StocktakeRevision, :count).by(0)

        expect(response.status).to eq(422)
      end
    end
  end

  describe "DELETE /stocktake_revisions/:id" do
    let(:stocktake_revision) { stocktake.reload.revisions.first }

    context "as a user without the 'can_manage_stocktake_revisions' permission" do
      before { generate_and_set_token(other_user) }

      it "returns 403" do
        delete :destroy, params: { id: stocktake_revision.id }
        expect(response.status).to eq(403)
      end
    end

    context "as a user with correct permissions" do
      before { generate_and_set_token(entitled_user) }

      it "returns 200" do
        delete :destroy, params: { id: stocktake_revision.id }
        expect(response.status).to eq(200)
      end

      it "deletes the revision" do
        expect {
          delete :destroy, params: { id: stocktake_revision.id }
        }.to change(StocktakeRevision, :count).by(-1)
      end

      it "does not delete the stocktake" do
        expect {
          delete :destroy, params: { id: stocktake_revision.id }
        }.not_to change(Stocktake, :count)
      end
    end
  end

  describe 'PUT /stocktake/:id' do
    let(:stocktake_revision) { stocktake.reload.revisions.first }
    let!(:initial_quantity) { stocktake_revision.quantity }

    context "as a  user without the 'can_manage_stocktake_revisions' permission" do
      before { generate_and_set_token(other_user) }

      it "returns 403" do
        put :update, params: { id: stocktake_revision.id }
        expect(response.status).to eq(403)
      end
    end

    context "as a user with correct permissions" do
      before { generate_and_set_token(entitled_user) }

      it "returns 200" do
        put :update, params: { id: stocktake_revision.id, stocktake_revision: { quantity: 100 } }
        expect(response.status).to eq(200)
      end

      it "Updates the record" do
        expect {
          put :update, params: { id: stocktake_revision.id, stocktake_revision: { quantity: 100 } }
        }.to change {
          stocktake_revision.reload.quantity
        }.from(initial_quantity).to(100)
      end

      # The stock app (Ember Data) sends every belongsTo id on save. package_id and stocktake_id are attr_readonly,
      # so updates must keep tolerating them (config.active_record.raise_on_assign_to_attr_readonly = false).
      it "accepts the full record as the stock app sends it, ignoring the read-only ids" do
        put :update, params: { id: stocktake_revision.id, stocktake_revision: {
          quantity: 100, package_id: stocktake_revision.package_id, stocktake_id: stocktake_revision.stocktake_id
        } }
        expect(response.status).to eq(200)
        expect(stocktake_revision.reload.quantity).to eq(100)
      end

      it "does not move a revision to another package" do
        expect {
          put :update, params: { id: stocktake_revision.id, stocktake_revision: { quantity: 100, package_id: package_4.id } }
        }.not_to change { stocktake_revision.reload.package_id }
      end

      it "fails to update the quantity if the stocktake isnt open" do
        stocktake.update(state: 'awaiting_process')

        expect {
          put :update, params: { id: stocktake_revision.id, stocktake_revision: { quantity: 100 } }
        }.not_to change { stocktake_revision.reload.quantity }

        expect(response.status).to eq(422)
      end

      describe "Recording counts in counted_by_ids" do
        before do
          stocktake_revision.update(counted_by_ids: [other_user.id])
        end

        it "Adds the user id to counted_by_ids if the user modifies the quantity" do
          expect {
            put :update, params: { id: stocktake_revision.id, stocktake_revision: { quantity: 100 } }
          }.to change {
            stocktake_revision.reload.counted_by_ids
          }.from([other_user.id]).to([other_user.id, entitled_user.id])
        end

        it "Adds the user id to counted_by_ids if the user modifies the dirty flag" do
          stocktake_revision.update(dirty: true)

          expect {
            put :update, params: { id: stocktake_revision.id, stocktake_revision: { dirty: false } }
          }.to change {
            stocktake_revision.reload.counted_by_ids
          }.from([other_user.id]).to([other_user.id, entitled_user.id])
        end

        it "Doesnt add the user id to counted_by_ids if the user modifies the state" do
          expect {
            put :update, params: { id: stocktake_revision.id, stocktake_revision: { state: 'processed' } }
          }.not_to change {
            stocktake_revision.reload.counted_by_ids
          }
        end
      end
    end
  end
end
