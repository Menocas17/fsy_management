module PreparationHelper
  def preparation_data
    { controller: "preparation", preparation_owner_value: Current.user.participant_id }
  end

  def preparation_owner_label
    TaskCheck.shared_company_id(Current.user.participant) ? "La comparten los dos consejeros" : "Solo tú la marcas"
  end
end
