/// 101 masasında rakiplerin lafları.
enum OkeyLines {
    typealias Line = TableTalk.Line

    static let handStart = [
        Line("Hadi hayırlısı, taşlar güzel gelsin."), Line("Bir çay daha söyleyin, bu el uzun sürecek."),
        Line("Okey bana gelsin de gerisi mühim değil."),
    ]
    static let thinking = [
        Line("Hmm... Dur bakayım...", "Hımm"), Line("Ne atsam, ne atsam? Atsam olmuyor, tutsam olmuyor.", "Hımm"),
        Line("Bir taş, bir taş gelse açacağım, inan ki.", "Hımm"), Line("Acele yok, taş kaçmıyor ya.", "Hımm"),
        Line("Bu taşı atarsam arkamdan konuşursunuz siz.", "Hımm"), Line("Allah'ım bir okey, başka bir şey istemem.", "Hımm"),
        Line("Bunu atsam biri alır, atmasam ben yanarım.", by: "Kemal"),
        Line("Ne boktan taşlar bunlar, hiçbiri birbirini tanımıyor.", by: "Kemal", kufur: true),
    ]
    static let opened = [
        Line("Açtım, buyurun! Taşınız varsa işleyin.", "Açtım!"), Line("Oh be, açtık sonunda, içime oturmuştu.", "Oh be!"),
        Line("Serdim önüme, bakın bakın, gözünüz gönlünüz açılsın.", "Açtım!"),
        Line("Çekilin yoldan, açtım geliyorum!", by: "Kemal"),
        Line("Aç kapıyı bezirgân başı, açtım!", by: "Elif"),
    ]
    static let openedPairs = [
        Line("Çiftten açtım! Herkes seri peşinde, ben çift.", "Çift!"), Line("Çifte gittim, cesaret ister bu işler.", "Çift!"),
        Line("Beş çift, on taş, buyurun sayın!", "Çift!"),
    ]
    static let othersOpened = [
        Line("Eyvah, elimde koca koca taşlar kaldı.", "Eyvah!"), Line("Vay anasını, ne ara topladın onu sen?", "Vay be!"),
        Line("Açtı yine bu, taşları okuyor mu ne?", "Vay!"),
        Line("Ulan ne ara açtın, hile mi var bunda?", by: "Kemal", argo: true),
        Line("Siktir, ne ara topladın onca taşı!", by: "Kemal", kufur: true),
    ]
    static let youOpened = [
        Line("Ooo, usta açtı! Eline sağlık.", "Ooo!"), Line("Nihayet açtın, biz de uyuyakaldın sandık.", "Helal!"),
        Line("Helal olsun, güzel taşlar gelmiş sana.", "Helal!"),
    ]
    static let tookDiscard = [
        Line("Tam aradığım taş! Eyvallah komşu, çayın benden.", "Eyvallah!"), Line("Bunu bana attın ya, sana bir ömür dua ederim.", "Eyvallah!"),
        Line("Sağ olasın, iki saattir bunu bekliyordum.", "Eyvallah!"),
        Line("Ulan gökte ararken yerde buldum!", by: "Kemal", argo: true),
    ]
    static let myDiscardTaken = [
        Line("Tüh, vermeseydim keşke!", "Tüh!"), Line("Vay, onu mu bekliyordun? Bilsem yutardım o taşı.", "Tüh!"),
        Line("Hay ben bu elin... Göz göre göre verdim.", "Hay aksi!"),
        Line("Hassiktir, elimle verdim taşı!", by: "Kemal", kufur: true),
    ]
    static let foul = [
        Line("Tüh, işlekmiş! Gözlük takma zamanı gelmiş.", "Tüh!"), Line("Mecburen attım, elimde başka taş mı vardı?", "Of!"),
        Line("Yaz yüz biri yaz, zaten batmışız.", "Of of!"),
        Line("Hay ben böyle taşın... tövbe estağfurullah!", by: "Kemal", argo: true),
        Line("Ulan gözüm de kör olmuş, işlek attım.", by: "Murat", argo: true),
        Line("Hassiktir, işlekmiş lan!", by: "Kemal", kufur: true),
        Line("Sıçtım batırdım, yaz yüz biri.", by: "Murat", kufur: true),
    ]
    static let youFouled = [
        Line("İşlek attın ustam, yaz oraya yüz biri!", "Hah hah!"), Line("Hop hop, masaya bak masaya! Cezayı yedin.", "Hop!"),
        Line("Bu ikramını unutmam, sağ olasın.", "Hah hah!"),
        Line("İşlek attın lan, yaz yüz biri, yaz!", by: "Kemal", argo: true),
        Line("Kör müsün canım, koca per orada duruyor!", by: "Elif", argo: true),
        Line("Gözlüğünü tak evladım, işlekti o.", by: "Murat"),
        Line("Bok yedin, yaz yüz biri!", by: "Kemal", kufur: true),
    ]
    static let youReturned = [
        Line("Aldın, geri koydun. Bakkal mı burası? Yüz bir!", "Yaz!"), Line("Olmaz öyle deneme yanılma, ceza var ceza.", "Hop!"),
        Line("Taş dediğin alınınca kullanılır ustam, yaz yüz biri.", "Yaz!"),
    ]
    static let won = [
        Line("Bitti! Geçmiş olsun arkadaşlar.", "Bitti!"), Line("Hadi yazın bakalım, elinizde ne kaldıysa sayın.", "Bitti!"),
        Line("El benim, çaylar sizden! Benimki açık olsun.", "Hah hah!"),
        Line("Bitti ulan! Kalkın, herkes evine!", by: "Kemal", argo: true),
        Line("Bitti lan, hepinizi fena benzettim!", by: "Kemal", argo: true),
    ]
    static let wonBig = [
        Line("Vurdum mu böyle vururum! Yazboza sığmaz bu ceza!", "Al sana!"), Line("Böyle bitişi kahvenin duvarına asarlar!", "Hah hah!"),
        Line("Size acıyorum ama kural kural, yazın çift çift!", "Hah hah!"),
    ]
    static let lost = [
        Line("Tüh, bir taş kalmıştı, bir taş!", "Tüh!"), Line("Hay aksi, elimde patladı koca koca taşlar.", "Hay aksi!"),
        Line("Of of, açamadan bitti ya, bu nasıl kader?", "Of of!"), Line("Bu el sayılmaz desem, sayarsınız siz.", "Of!"),
        Line("Taşlar bana küs, başka açıklaması yok.", "Of!"), Line("Olsun, son gülen iyi güler.", "Of!"),
        Line("Ulan bir taş, bir taş kalmıştı be!", by: "Kemal", argo: true),
        Line("Küfrettirecek bu taşlar beni sonunda.", by: "Elif", argo: true),
        Line("Böyle talihin içine tüküreyim.", by: "Murat", argo: true),
        Line("Böyle şansın ağzına sıçayım!", by: "Kemal", kufur: true),
        Line("Boktan bir eldi, geçelim.", by: "Elif", kufur: true),
    ]
    static let ranOut = [
        Line("Taş da bitti, iyi mi? Sayın bakalım elinizi.", "Of!"), Line("Ortada taş kalmadı, herkes hesabını versin.", "Of!"),
        Line("Kimse bitemedi, hepimize geçmiş olsun.", "Of!"),
        Line("Taş bitti, hep beraber sıçtık!", by: "Kemal", kufur: true),
    ]
    static let fewTiles = [
        Line("Taş azaldı, elini açan açsın, sonra ağlamak yok."), Line("Açamadım gitti, bu el bana yaramadı.", "Of!"),
        Line("Beş taş kaldı kalmadı, kalbim dayanmıyor.", "Of!"),
        Line("Taş bitiyor lan, açsın biri elini!", by: "Kemal", argo: true),
    ]
    static let waiting = [
        Line("Hadi ustam, çay soğudu, ikinciyi söyledik.", "Hadi!"), Line("Sıra sende ha! Taşlar çiçek açtı beklemekten.", "Hadi ama!"),
        Line("Bu kadar düşünsem üniversiteyi bitirirdim.", "Hadi!"),
        Line("At ulan şu taşı, ağaç olduk burada!", by: "Kemal", argo: true),
        Line("At evladım şu taşı, götüm sandalyeye yapıştı.", by: "Murat", kufur: true),
    ]
}
