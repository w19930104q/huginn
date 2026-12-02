class ScenarioSharesController < ApplicationController
  include ScenarioShareConcern

  before_action :find_scenario
  before_action :require_owner!, only: [:create, :destroy]

  def create
    user = User.find_by(id: params[:user_id])
    unless user
      return render json: { error: 'User not found' }, status: :not_found
    end

    role = params[:role] || 'viewer'
    @share = @scenario.scenario_shares.build(user: user, role: role)

    if @share.save
      respond_to do |format|
        format.html { redirect_back "Scenario shared with #{user.username} as #{role}." }
        format.json { render json: @share, status: :created }
      end
    else
      respond_to do |format|
        format.html { redirect_back @share.errors.full_messages.to_sentence }
        format.json { render json: @share.errors, status: :unprocessable_entity }
      end
    end
  end

  def destroy
    @share = @scenario.scenario_shares.find(params[:id])
    @share.destroy

    respond_to do |format|
      format.html { redirect_back "Share removed." }
      format.json { head :no_content }
    end
  end

  private

  def find_scenario
    @scenario = current_user.scenarios.find(params[:scenario_id])
  end

  def require_owner!
    raise ActiveRecord::RecordNotFound unless @scenario.user_id == current_user.id
  end
end
