# Modello Unico di Dichiarazione Ambientale
class Mud
  attr_reader :organization, :year, :picked_kgs, :remainders_kgs, :remainders

  # @picked_kgs[cer][supplier] = 100
  # @picked_kgs[cer][supplier2] = 23
  # @remainders_kgs[cer] = 12
  # MUD refers to the closed year: during the first 6 months of the year
  # the default is the previous year.
  def initialize(organization, year = nil)
    @organization = organization
    @year = year || (Date.today - 6.months).year
    # picked_kgs[cer][supplier] = 0.0.
    @picked_kgs = Hash.new { |hash, key| hash[key] = Hash.new { |hash, key| hash[key] = 0.0 } }
    @remainders_kgs = Hash.new { |hash, key| hash[key] = 0.0 }
    @remainders = Hash.new { |hash, key| hash[key] = [] }

    # @picked_kgs is the weight from the supplier in pickings in @year
    # RITIRI NELL'ANNO
    organization.pickings
      .where("YEAR(pickings.delivered_at) = ?", @year)
      .includes(:supplier, picking_documents: :disposal_type).each do |picking|
      supplier = picking.supplier
      picking.picking_documents.each do |picking_document|
        cer_code = picking_document.disposal_type.cer_code
        # FIXME
        if picking_document.kgs
          @picked_kgs[cer_code][supplier] += picking_document.kgs
        end
      end
    end

    # remainders is the weight of disposals non delivered in @year
    # FIXME think about picking.date != disposal.delivered_at
    organization.disposals
      .where("YEAR(disposals.approved_at) <= ? AND (disposals.delivered_at IS NULL OR YEAR(disposals.delivered_at) > ?)", @year, @year)
      .includes(disposal_type: :cer_code).each do |disposal|
      cer_code = disposal.disposal_type.cer_code
      @remainders_kgs[cer_code] += disposal.kgs
      @remainders[cer_code] << disposal
    end

    # organization.disposals.where("YEAR(disposals.approved_at) = ?", @year).includes(disposal_type: :cer_code).each do |disposal|
    #   cer_code = disposal.disposal_type.cer_code
    #   if disposal.delivered_at && disposal.delivered_at.year == @year
    #     @picked_kgs[cer_code][:disposals] ||= []
    #     @picked_kgs[cer_code][:disposals] << disposal
    #     @picked_kgs[cer_code][:kgs] ||= 0.0
    #     @picked_kgs[cer_code][:kgs] += disposal.kgs
    #   elsif disposal.approved?
    #     @remainders_kgs[cer_code][:disposals] ||= []
    #     @remainders_kgs[cer_code][:disposals] << disposal
    #     @remainders_kgs[cer_code][:kgs] ||= 0.0
    #     @remainders_kgs[cer_code][:kgs] += disposal.kgs
    #   end
    # end
  end

  # Kgs of disposals delivered in @year, grouped by producer and disposal type.
  # Returns [producers, disposal_types, kgs] where kgs[producer][disposal_type] = 12.0
  def producers_kgs
    producers, disposal_types, kgs = grouped_kgs([:user, :producer]) { |disposal| disposal.producer || disposal.user }
    [producers.sort_by { |u| [u.surname.to_s, u.name.to_s, u.id] }, disposal_types, kgs]
  end

  # Kgs of disposals delivered in @year, grouped by lab and disposal type.
  # Returns [labs, disposal_types, kgs] where kgs[lab][disposal_type] = 12.0
  def labs_kgs
    labs, disposal_types, kgs = grouped_kgs(lab: :building, &:lab)
    [labs.sort_by { |lab| [lab.to_s, lab.id] }, disposal_types, kgs]
  end

  def all_cers
    (@picked_kgs.keys + @remainders_kgs.keys).sort.uniq
  end

  # Disposals delivered in @year ordered by id.
  # Returns [disposals, picking_documents] where
  # picking_documents[[picking_id, disposal_type_id]] = PickingDocument (FIR) with its legal_download preloaded
  def disposals_list
    disposals = organization.disposals
      .where("YEAR(disposals.delivered_at) = ?", @year)
      .includes(:user, :producer, :legal_upload, {lab: :building}, {disposal_type: :cer_code}, picking: :supplier)
      .order(:id).to_a
    picking_documents = PickingDocument
      .where(picking_id: disposals.map(&:picking_id).compact.uniq)
      .includes(:legal_download)
      .index_by { |picking_document| [picking_document.picking_id, picking_document.disposal_type_id] }
    [disposals, picking_documents]
  end

  private

  # Groups disposals delivered in @year by the block result and by disposal type.
  # Only disposal types with some kgs in @year are returned.
  def grouped_kgs(includes)
    kgs = Hash.new { |h, k| h[k] = Hash.new(0.0) }
    organization.disposals
      .where("YEAR(disposals.delivered_at) = ?", @year)
      .includes(includes, disposal_type: [:cer_code, :un_code, :compliance, :hp_codes]).each do |disposal|
      kgs[yield(disposal)][disposal.disposal_type] += disposal.kgs
    end
    disposal_types = kgs.values.flat_map(&:keys).uniq
      .select { |dt| kgs.values.sum { |by_dt| by_dt.fetch(dt, 0.0) } > 0 }
      .sort_by { |dt| [dt.cer_code.to_s, dt.un_code.to_s, dt.id] }
    [kgs.keys, disposal_types, kgs]
  end
end
