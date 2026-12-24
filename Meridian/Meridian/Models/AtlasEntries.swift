/// The built-in places, one to a line: code, name, city, country, latitude, longitude, time zone.
/// Airports go by their three letters. Cities go by a short name of our own, in lower case.
enum AtlasEntries {
    static let airports = """
    LHR|Heathrow|London|United Kingdom|51.470|-0.454|Europe/London
    LGW|Gatwick|London|United Kingdom|51.148|-0.190|Europe/London
    STN|Stansted|London|United Kingdom|51.885|0.235|Europe/London
    MAN|Manchester Airport|Manchester|United Kingdom|53.354|-2.275|Europe/London
    EDI|Edinburgh Airport|Edinburgh|United Kingdom|55.950|-3.373|Europe/London
    DUB|Dublin Airport|Dublin|Ireland|53.421|-6.270|Europe/Dublin
    CDG|Charles de Gaulle|Paris|France|49.010|2.548|Europe/Paris
    ORY|Orly|Paris|France|48.723|2.379|Europe/Paris
    NCE|Côte d’Azur|Nice|France|43.658|7.216|Europe/Paris
    LYS|Saint-Exupéry|Lyon|France|45.726|5.091|Europe/Paris
    AMS|Schiphol|Amsterdam|Netherlands|52.309|4.764|Europe/Amsterdam
    BRU|Brussels Airport|Brussels|Belgium|50.901|4.484|Europe/Brussels
    FRA|Frankfurt Airport|Frankfurt|Germany|50.033|8.571|Europe/Berlin
    MUC|Munich Airport|Munich|Germany|48.354|11.786|Europe/Berlin
    BER|Brandenburg|Berlin|Germany|52.362|13.501|Europe/Berlin
    HAM|Hamburg Airport|Hamburg|Germany|53.630|9.988|Europe/Berlin
    ZRH|Zurich Airport|Zurich|Switzerland|47.465|8.549|Europe/Zurich
    GVA|Geneva Airport|Geneva|Switzerland|46.238|6.109|Europe/Zurich
    VIE|Schwechat|Vienna|Austria|48.110|16.570|Europe/Vienna
    PRG|Václav Havel|Prague|Czechia|50.101|14.260|Europe/Prague
    BUD|Ferenc Liszt|Budapest|Hungary|47.437|19.256|Europe/Budapest
    WAW|Chopin|Warsaw|Poland|52.166|20.967|Europe/Warsaw
    CPH|Kastrup|Copenhagen|Denmark|55.618|12.656|Europe/Copenhagen
    ARN|Arlanda|Stockholm|Sweden|59.650|17.919|Europe/Stockholm
    OSL|Gardermoen|Oslo|Norway|60.194|11.100|Europe/Oslo
    BGO|Flesland|Bergen|Norway|60.293|5.218|Europe/Oslo
    HEL|Vantaa|Helsinki|Finland|60.317|24.963|Europe/Helsinki
    KEF|Keflavík|Reykjavík|Iceland|63.985|-22.606|Atlantic/Reykjavik
    MAD|Barajas|Madrid|Spain|40.472|-3.561|Europe/Madrid
    BCN|El Prat|Barcelona|Spain|41.297|2.083|Europe/Madrid
    AGP|Costa del Sol|Málaga|Spain|36.675|-4.499|Europe/Madrid
    PMI|Son Sant Joan|Palma|Spain|39.552|2.739|Europe/Madrid
    LIS|Humberto Delgado|Lisbon|Portugal|38.774|-9.134|Europe/Lisbon
    OPO|Francisco Sá Carneiro|Porto|Portugal|41.248|-8.681|Europe/Lisbon
    FNC|Madeira Airport|Funchal|Portugal|32.698|-16.774|Atlantic/Madeira
    FCO|Fiumicino|Rome|Italy|41.800|12.239|Europe/Rome
    MXP|Malpensa|Milan|Italy|45.630|8.723|Europe/Rome
    VCE|Marco Polo|Venice|Italy|45.505|12.352|Europe/Rome
    NAP|Capodichino|Naples|Italy|40.886|14.291|Europe/Rome
    PMO|Punta Raisi|Palermo|Italy|38.176|13.091|Europe/Rome
    ATH|Eleftherios Venizelos|Athens|Greece|37.936|23.945|Europe/Athens
    HER|Heraklion Airport|Heraklion|Greece|35.340|25.180|Europe/Athens
    IST|Istanbul Airport|Istanbul|Türkiye|41.262|28.728|Europe/Istanbul
    SOF|Sofia Airport|Sofia|Bulgaria|42.697|23.411|Europe/Sofia
    OTP|Henri Coandă|Bucharest|Romania|44.571|26.085|Europe/Bucharest
    DXB|Dubai International|Dubai|United Arab Emirates|25.253|55.365|Asia/Dubai
    AUH|Zayed International|Abu Dhabi|United Arab Emirates|24.433|54.651|Asia/Dubai
    DOH|Hamad|Doha|Qatar|25.273|51.608|Asia/Qatar
    AMM|Queen Alia|Amman|Jordan|31.723|35.993|Asia/Amman
    TBS|Shota Rustaveli|Tbilisi|Georgia|41.669|44.955|Asia/Tbilisi
    CAI|Cairo International|Cairo|Egypt|30.122|31.406|Africa/Cairo
    RAK|Menara|Marrakesh|Morocco|31.607|-8.036|Africa/Casablanca
    CMN|Mohammed V|Casablanca|Morocco|33.368|-7.590|Africa/Casablanca
    ADD|Bole|Addis Ababa|Ethiopia|8.978|38.799|Africa/Addis_Ababa
    NBO|Jomo Kenyatta|Nairobi|Kenya|-1.319|36.928|Africa/Nairobi
    ZNZ|Abeid Amani Karume|Zanzibar|Tanzania|-6.222|39.225|Africa/Dar_es_Salaam
    LOS|Murtala Muhammed|Lagos|Nigeria|6.577|3.321|Africa/Lagos
    ACC|Kotoka|Accra|Ghana|5.605|-0.167|Africa/Accra
    JNB|O. R. Tambo|Johannesburg|South Africa|-26.137|28.241|Africa/Johannesburg
    CPT|Cape Town International|Cape Town|South Africa|-33.965|18.602|Africa/Johannesburg
    MRU|Plaine Magnien|Mauritius|Mauritius|-20.430|57.684|Indian/Mauritius
    DEL|Indira Gandhi|Delhi|India|28.556|77.100|Asia/Kolkata
    BOM|Chhatrapati Shivaji|Mumbai|India|19.089|72.866|Asia/Kolkata
    BLR|Kempegowda|Bengaluru|India|13.199|77.706|Asia/Kolkata
    KTM|Tribhuvan|Kathmandu|Nepal|27.697|85.359|Asia/Kathmandu
    CMB|Bandaranaike|Colombo|Sri Lanka|7.181|79.884|Asia/Colombo
    MLE|Velana|Malé|Maldives|4.192|73.529|Indian/Maldives
    BKK|Suvarnabhumi|Bangkok|Thailand|13.690|100.750|Asia/Bangkok
    CNX|Chiang Mai Airport|Chiang Mai|Thailand|18.767|98.963|Asia/Bangkok
    HKT|Phuket Airport|Phuket|Thailand|8.113|98.317|Asia/Bangkok
    HAN|Nội Bài|Hanoi|Vietnam|21.221|105.807|Asia/Ho_Chi_Minh
    SGN|Tân Sơn Nhất|Ho Chi Minh City|Vietnam|10.819|106.652|Asia/Ho_Chi_Minh
    SIN|Changi|Singapore|Singapore|1.364|103.991|Asia/Singapore
    KUL|Kuala Lumpur International|Kuala Lumpur|Malaysia|2.746|101.710|Asia/Kuala_Lumpur
    DPS|Ngurah Rai|Bali|Indonesia|-8.748|115.167|Asia/Makassar
    CGK|Soekarno-Hatta|Jakarta|Indonesia|-6.126|106.656|Asia/Jakarta
    MNL|Ninoy Aquino|Manila|Philippines|14.509|121.020|Asia/Manila
    CEB|Mactan|Cebu|Philippines|10.307|123.979|Asia/Manila
    HKG|Hong Kong International|Hong Kong|Hong Kong|22.308|113.918|Asia/Hong_Kong
    TPE|Taoyuan|Taipei|Taiwan|25.080|121.234|Asia/Taipei
    PVG|Pudong|Shanghai|China|31.144|121.808|Asia/Shanghai
    PEK|Capital|Beijing|China|40.080|116.585|Asia/Shanghai
    ICN|Incheon|Seoul|South Korea|37.460|126.441|Asia/Seoul
    PUS|Gimhae|Busan|South Korea|35.180|128.938|Asia/Seoul
    HND|Haneda|Tokyo|Japan|35.549|139.780|Asia/Tokyo
    NRT|Narita|Tokyo|Japan|35.772|140.393|Asia/Tokyo
    KIX|Kansai|Osaka|Japan|34.435|135.244|Asia/Tokyo
    CTS|New Chitose|Sapporo|Japan|42.775|141.692|Asia/Tokyo
    FUK|Fukuoka Airport|Fukuoka|Japan|33.586|130.451|Asia/Tokyo
    OKA|Naha Airport|Okinawa|Japan|26.196|127.646|Asia/Tokyo
    SYD|Kingsford Smith|Sydney|Australia|-33.946|151.177|Australia/Sydney
    MEL|Tullamarine|Melbourne|Australia|-37.673|144.843|Australia/Melbourne
    BNE|Brisbane Airport|Brisbane|Australia|-27.384|153.118|Australia/Brisbane
    PER|Perth Airport|Perth|Australia|-31.940|115.967|Australia/Perth
    ADL|Adelaide Airport|Adelaide|Australia|-34.945|138.531|Australia/Adelaide
    HBA|Hobart Airport|Hobart|Australia|-42.836|147.510|Australia/Hobart
    AKL|Auckland Airport|Auckland|New Zealand|-37.008|174.792|Pacific/Auckland
    CHC|Christchurch Airport|Christchurch|New Zealand|-43.489|172.532|Pacific/Auckland
    ZQN|Queenstown Airport|Queenstown|New Zealand|-45.021|168.739|Pacific/Auckland
    NAN|Nadi International|Nadi|Fiji|-17.755|177.443|Pacific/Fiji
    PPT|Faa’a|Papeete|French Polynesia|-17.557|-149.611|Pacific/Tahiti
    APW|Faleolo|Apia|Samoa|-13.830|-172.008|Pacific/Apia
    HNL|Daniel K. Inouye|Honolulu|United States|21.319|-157.922|Pacific/Honolulu
    JFK|John F. Kennedy|New York|United States|40.640|-73.779|America/New_York
    EWR|Newark Liberty|New York|United States|40.690|-74.175|America/New_York
    BOS|Logan|Boston|United States|42.364|-71.005|America/New_York
    IAD|Dulles|Washington|United States|38.944|-77.456|America/New_York
    MIA|Miami International|Miami|United States|25.793|-80.291|America/New_York
    ATL|Hartsfield-Jackson|Atlanta|United States|33.637|-84.428|America/New_York
    ORD|O’Hare|Chicago|United States|41.979|-87.905|America/Chicago
    AUS|Bergstrom|Austin|United States|30.195|-97.670|America/Chicago
    MSY|Louis Armstrong|New Orleans|United States|29.993|-90.258|America/Chicago
    DEN|Denver International|Denver|United States|39.862|-104.673|America/Denver
    PHX|Sky Harbor|Phoenix|United States|33.434|-112.008|America/Phoenix
    LAS|Harry Reid|Las Vegas|United States|36.080|-115.152|America/Los_Angeles
    LAX|Los Angeles International|Los Angeles|United States|33.942|-118.408|America/Los_Angeles
    SFO|San Francisco International|San Francisco|United States|37.619|-122.375|America/Los_Angeles
    SEA|Tacoma|Seattle|United States|47.449|-122.309|America/Los_Angeles
    PDX|Portland International|Portland|United States|45.589|-122.597|America/Los_Angeles
    ANC|Ted Stevens|Anchorage|United States|61.174|-149.996|America/Anchorage
    YYZ|Pearson|Toronto|Canada|43.677|-79.631|America/Toronto
    YUL|Trudeau|Montreal|Canada|45.471|-73.741|America/Toronto
    YVR|Vancouver International|Vancouver|Canada|49.194|-123.184|America/Vancouver
    YYC|Calgary International|Calgary|Canada|51.114|-114.020|America/Edmonton
    YHZ|Stanfield|Halifax|Canada|44.881|-63.509|America/Halifax
    YYT|St. John’s International|St. John’s|Canada|47.619|-52.752|America/St_Johns
    MEX|Benito Juárez|Mexico City|Mexico|19.436|-99.072|America/Mexico_City
    CUN|Cancún International|Cancún|Mexico|21.037|-86.877|America/Cancun
    HAV|José Martí|Havana|Cuba|22.989|-82.409|America/Havana
    SJO|Juan Santamaría|San José|Costa Rica|9.994|-84.209|America/Costa_Rica
    PTY|Tocumen|Panama City|Panama|9.071|-79.383|America/Panama
    BOG|El Dorado|Bogotá|Colombia|4.702|-74.147|America/Bogota
    MDE|José María Córdova|Medellín|Colombia|6.165|-75.423|America/Bogota
    UIO|Mariscal Sucre|Quito|Ecuador|-0.129|-78.358|America/Guayaquil
    LIM|Jorge Chávez|Lima|Peru|-12.022|-77.114|America/Lima
    CUZ|Velasco Astete|Cusco|Peru|-13.536|-71.939|America/Lima
    SCL|Arturo Merino Benítez|Santiago|Chile|-33.393|-70.786|America/Santiago
    PUQ|Carlos Ibáñez|Punta Arenas|Chile|-53.003|-70.855|America/Punta_Arenas
    EZE|Ezeiza|Buenos Aires|Argentina|-34.822|-58.536|America/Argentina/Buenos_Aires
    FTE|Comandante Armando Tola|El Calafate|Argentina|-50.280|-72.053|America/Argentina/Rio_Gallegos
    USH|Malvinas Argentinas|Ushuaia|Argentina|-54.843|-68.296|America/Argentina/Ushuaia
    MVD|Carrasco|Montevideo|Uruguay|-34.838|-56.031|America/Montevideo
    GRU|Guarulhos|São Paulo|Brazil|-23.432|-46.469|America/Sao_Paulo
    GIG|Galeão|Rio de Janeiro|Brazil|-22.810|-43.251|America/Sao_Paulo
    """
}
