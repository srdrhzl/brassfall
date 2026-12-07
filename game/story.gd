extends RefCounted

const PORT := "I · Liman"
const RAIL := "II · Sanayi Hattı"
const CITY := "III · Kent Altyapısı"
const EVAC := "IV · Fener ve Tahliye"


static func chapters() -> Array:
	return [
		{
			"title": "Gece Vardiyası",
			"brief": "Limanın gece vardiyasından haber alınamıyor. Rıhtımı temizle ve kıyı rölesini aç.",
			"act": PORT,
			"objective": "Kıyı rölesini etkinleştir",
			"waves": 2, "quota": 5, "color": Color("77b0b4"), "layout": 0,
		},
		{
			"title": "Konteyner Koridoru",
			"brief": "Röle, yük sahasının kapısına enerji verdi. Demiryolu geçidini buradan açabilirsin.",
			"act": PORT,
			"objective": "Yük sahası kapısını aç",
			"waves": 2, "quota": 6, "color": Color("b4a16c"), "layout": 1,
		},
		{
			"title": "Soğuk Hava Deposu",
			"brief": "Sevk kayıtları depoda kaldı. Kayıt terminalinden gece yükünün nereye gittiğini öğren.",
			"act": PORT,
			"objective": "Gece sevk kaydını al",
			"waves": 2, "quota": 7, "color": Color("91b7d0"), "layout": 2,
		},
		{
			"title": "Gümrük İskelesi",
			"brief": "Kayıtlar bir yük trenini işaret ediyor. Tren hattının anahtarı gümrük panosunda.",
			"act": PORT,
			"objective": "Demiryolu geçidini aç",
			"waves": 3, "quota": 6, "color": Color("d6a368"), "layout": 3,
		},
		{
			"title": "Son Yük Treni",
			"brief": "Tren liman çıkışında kaldı. Sinyal panosundan sanayi hattına giden yolu aç.",
			"act": PORT,
			"objective": "Liman çıkış sinyalini etkinleştir",
			"waves": 3, "quota": 7, "color": Color("86bca6"), "layout": 4,
		},
		{
			"title": "Makas Sahası",
			"brief": "Hat ikiye ayrılıyor. Yük kayıtlarında belirtilen bakım hangarına giden makası çevir.",
			"act": RAIL,
			"objective": "Hangar makasını çevir",
			"waves": 2, "quota": 9, "color": Color("ca9b75"), "layout": 5,
		},
		{
			"title": "Bakım Hangarı",
			"brief": "Vagonlar boşaltılmış. Hangardaki iş emri yükü hangi tesise aktardıklarını gösterebilir.",
			"act": RAIL,
			"objective": "Yük aktarım emrini al",
			"waves": 3, "quota": 7, "color": Color("b1b88c"), "layout": 6,
		},
		{
			"title": "Dökümhane",
			"brief": "İş emri yükü eski dökümhaneye kadar izliyor. Tesis terminalinden son vardiya kaydını al.",
			"act": RAIL,
			"objective": "Dökümhane kaydını al",
			"waves": 3, "quota": 8, "color": Color("da9277"), "layout": 7,
		},
		{
			"title": "Servis Tüneli",
			"brief": "Son vardiya kaydında alarmdan önce kent hattının kesildiği yazıyor. Tünel aydınlatmasını aç.",
			"act": RAIL,
			"objective": "Tünel panosunu etkinleştir",
			"waves": 3, "quota": 9, "color": Color("aba4cc"), "layout": 8,
		},
		{
			"title": "Kentin Doğu Kapısı",
			"brief": "Kent girişinde telsiz zayıf da olsa çekiyor. Doğu kapısının kilidini açıp çağrıyı takip et.",
			"act": RAIL,
			"objective": "Doğu kapısının kilidini aç",
			"waves": 3, "quota": 10, "color": Color("d6b77f"), "layout": 9,
		},
		{
			"title": "Sessiz Kavşak",
			"brief": "Çağrı belediye bandından geliyor. Kavşaktaki aktarıcı sinyali çözmek için yeterli olabilir.",
			"act": CITY,
			"objective": "Telsiz aktarıcısını etkinleştir",
			"waves": 2, "quota": 11, "color": Color("81b6a2"), "layout": 10,
		},
		{
			"title": "Su Terfi İstasyonu",
			"brief": "Çağrıda alçak geçidin su altında kaldığı söyleniyor. Pompa panosuna enerji ver.",
			"act": CITY,
			"objective": "Tahliye pompasını çalıştır",
			"waves": 3, "quota": 9, "color": Color("7eb8cf"), "layout": 11,
		},
		{
			"title": "Yeraltı Geçidi",
			"brief": "Su çekildi. Eski yaya geçidinin kepengini açıp haberleşme merkezine çıkan yolu kullan.",
			"act": CITY,
			"objective": "Geçit kepengini aç",
			"waves": 3, "quota": 10, "color": Color("a7a9c9"), "layout": 12,
		},
		{
			"title": "Belediye Frekansı",
			"brief": "Sığınakta bekleyenler kıyıdan çıkış arıyor. Haberleşme merkezinden fener hattını aç.",
			"act": CITY,
			"objective": "Fener frekansını etkinleştir",
			"waves": 3, "quota": 11, "color": Color("a0bc89"), "layout": 13,
		},
		{
			"title": "Kıyı Trafo Merkezi",
			"brief": "Kurtarma teknesi çağrıyı aldı. Kıyıya yaklaşabilmesi için fener hattına güç ver.",
			"act": CITY,
			"objective": "Fener hattına enerji ver",
			"waves": 4, "quota": 9, "color": Color("d7bc78"), "layout": 14,
		},
		{
			"title": "Dalgakıran",
			"brief": "Fener hattında enerji var. Fener tepesine giden servis yolu dalgakıranın ucunda.",
			"act": EVAC,
			"objective": "Kıyı servis kapısını aç",
			"waves": 3, "quota": 11, "color": Color("7eafc9"), "layout": 15,
		},
		{
			"title": "Sis İstasyonu",
			"brief": "Yoğun sis kıyı hattını kapattı. Tekne yaklaşırken istasyonun uyarı sirenini aç.",
			"act": EVAC,
			"objective": "Sis sirenini çalıştır",
			"waves": 3, "quota": 12, "color": Color("a6b0c2"), "layout": 16,
		},
		{
			"title": "Fener Tepesi",
			"brief": "Tekne sireni duydu. Kaptanın iskeleyi bulabilmesi için feneri yak.",
			"act": EVAC,
			"objective": "Feneri yak",
			"waves": 4, "quota": 10, "color": Color("d3bf8a"), "layout": 17,
		},
		{
			"title": "Tahliye Koridoru",
			"brief": "Tekne yanaşıyor. Sığınaktakilerin iskeleye ulaşması için kıyı geçidini aç.",
			"act": EVAC,
			"objective": "İskele geçidini aç",
			"waves": 4, "quota": 11, "color": Color("83b6a6"), "layout": 18,
		},
		{
			"title": "Son İskele",
			"brief": "Kurtarma teknesi rıhtımda. Son dalgaları durdur ve kaptana kalkışa hazır olduğunu bildir.",
			"act": EVAC,
			"objective": "Kalkış onayını ver",
			"waves": 4, "quota": 12, "color": Color("e0a776"), "layout": 19,
		},
	]
