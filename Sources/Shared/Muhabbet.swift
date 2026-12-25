/// Oyunla ilgisi olmayan kıraathane sohbeti; iki masada da söylenir.
enum Muhabbet {
    typealias Line = TableTalk.Line

    /// Kendi kendine söylenmeler.
    static let solo = [
        Line("Bizim hanım aradı, beş dakikaya geliyorum dedim. O dün akşamdı.", by: "Kemal"),
        Line("Doktor çayı azalt dedi, ben de doktoru azalttım.", by: "Kemal"),
        Line("Televizyonda maç var, kimse izlemiyor, herkes hakem.", by: "Kemal"),
        Line("Bu sandalyenin ayağı hâlâ sallanıyor, üç senedir söylüyorum.", by: "Kemal"),
        Line("Dışarısı buz gibi, burası mis. Eve gidilir mi şimdi?", by: "Kemal"),
        Line("Çay mı içsem, oralet mi? Hayatın zor soruları.", by: "Kemal"),
        Line("Eskiden bu kahvede saz çalınırdı, şimdi telefon çalıyor.", by: "Murat"),
        Line("Çaycı beni görünce demliği tazeliyor, sağ olsun.", by: "Murat"),
        Line("Bu kahvenin çayı başka, evde aynısını yapamıyorum.", by: "Elif"),
        Line("Bırakın şu telefonları da iki laf edelim.", by: "Elif"),
        Line("Ulan bu çay da çay değil, bulaşık suyu.", by: "Kemal", argo: true),
        Line("Kapatın lan şu televizyonu, kafam şişti.", by: "Murat", argo: true),
    ]

    /// Rakiplerin karşılıklı konuşmaları.
    static let sohbet: [[Line]] = [
        [Line("Murat abi, dizin nasıl oldu?", by: "Kemal"),
         Line("Yağmur yağacak diyor, hava durumundan iyi çalışıyor.", by: "Murat"),
         Line("Aman, çamaşırları toplayayım o zaman!", by: "Elif")],
        [Line("Kemal, borcunu ne zaman ödüyorsun?", by: "Elif"),
         Line("Hangi borç? Ben onu hediye sanmıştım.", by: "Kemal"),
         Line("Yazboza yazdık onu, hediye değil.", by: "Murat")],
        [Line("Masada dört bardak vardı, biri nerede?", by: "Elif"),
         Line("Murat abi içti, ben görmedim.", by: "Kemal"),
         Line("Görmediysen nereden biliyorsun?", by: "Murat")],
        [Line("Kaybeden süpürür burayı, ona göre.", by: "Murat"),
         Line("O zaman süpürgeyi Elif'e verin.", by: "Kemal"),
         Line("Süpürge sana daha çok yakışır Kemal.", by: "Elif")],
        [Line("Dünkü maçı gördünüz mü?", by: "Kemal"),
         Line("Görmez olaydım, doksan dakika tansiyon ölçtüm.", by: "Murat")],
        [Line("Lan Kemal, çayımı sen mi içtin?", by: "Murat", argo: true),
         Line("Şerefsizim ben değilim abi!", by: "Kemal", argo: true),
         Line("Ağzında çay, bir de yemin ediyor.", by: "Elif", argo: true)],
        [Line("Böyle elin ben taa... neyse, masada hanım var.", by: "Kemal", argo: true),
         Line("Çekinme Kemal, ben senden beter söverim.", by: "Elif", argo: true)],
    ]

    /// Oyuncu masaya çay ısmarlayınca.
    static let treated = [
        Line("Eyvallah ustam, kesene bereket!", by: "Kemal"), Line("Çay ısmarlayanın eli bol olur, sağ ol.", by: "Kemal"),
        Line("Ay çok incesin, teşekkür ederim!", by: "Elif"), Line("Ömrüne bereket evladım, dilim damağım kurumuştu.", by: "Murat"),
    ]

    /// Oyuncu yalnızca kendine söyleyince.
    static let orderedAlone = [
        Line("Oo, tek başına mı? Bize yok mu?", by: "Kemal"), Line("Afiyet olsun, gözüm kaldı ama.", by: "Kemal"),
        Line("Kokusu buraya geldi, afiyet olsun.", by: "Elif"), Line("Ye iç, güç topla, daha çok terleyeceksin.", by: "Murat"),
    ]
}
