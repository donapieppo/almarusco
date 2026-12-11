class MudController < ApplicationController
  def show
    authorize :mud
    @mud = Mud.new(current_organization, params[:y]&.to_i)
    @year = @mud.year
    @picked_kgs = @mud.picked_kgs
    @remainders_kgs = @mud.remainders_kgs
    @remainders = @mud.remainders
    @first_year = current_organization.disposals.where("approved_at IS NOT NULL").select(:approved_at).order(:approved_at).first&.approved_at&.year
  end

  def producers
    authorize :mud, :show?
    mud = Mud.new(current_organization, params[:y]&.to_i)
    @year = mud.year
    @producers, @disposal_types, @kgs = mud.producers_kgs
    response.headers["Content-Disposition"] = %(attachment; filename="mud_produttori_#{@year}.csv")
  end

  def labs
    authorize :mud, :show?
    mud = Mud.new(current_organization, params[:y]&.to_i)
    @year = mud.year
    @labs, @disposal_types, @kgs = mud.labs_kgs
    response.headers["Content-Disposition"] = %(attachment; filename="mud_laboratori_#{@year}.csv")
  end

  def disposals
    authorize :mud, :show?
    mud = Mud.new(current_organization, params[:y]&.to_i)
    @year = mud.year
    @disposals, @picking_documents = mud.disposals_list
    response.headers["Content-Disposition"] = %(attachment; filename="mud_rifiuti_#{@year}.csv")
  end
end
