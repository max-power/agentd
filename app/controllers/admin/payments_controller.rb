class Admin::PaymentsController < Admin::ApplicationController
  def index
    @payments = PaymentAuthorization.includes(:agent).recent

    @payments = @payments.where(network: params[:network])   if params[:network].present?
    @payments = @payments.where(status:  params[:status])    if params[:status].present?
    if params[:direction].present?
      @payments = @payments.where("metadata->>'direction' = ?", params[:direction])
    end

    @total_usdc = (@payments.where(status: "settled").sum("CAST(amount AS numeric)") / 1_000_000.0).round(4)
    @payments   = @payments.limit(200)
  end
end
