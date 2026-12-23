if Rails.env.production?
  puts "Producción: no se cargan datos de demo. Crea el superadmin como dice docs/deploy_render.md."
else
  DemoSeed.new.run
end
