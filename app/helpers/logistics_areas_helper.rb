module LogisticsAreasHelper
  FLAG_STYLES = { checkin: [ "scan-line", :green ], finance: [ "wallet", :blue ], food: [ "utensils", :amber ],
                  nursing: [ "heart-pulse", :rose ] }.freeze

  def flag_style(flag)
    FLAG_STYLES.fetch(flag.to_sym)
  end

  def area_tile(area)
    flag = area.flags.first
    flag ? flag_style(flag) : [ "users", :neutral ]
  end
end
