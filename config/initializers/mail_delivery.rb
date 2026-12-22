require Rails.root.join("config/apps_script_mail")

ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :apps_script, AppsScriptDelivery, AppsScriptMail.settings
end
