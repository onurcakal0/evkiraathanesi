/// Pişti masasında rakiplerin lafları.
enum PistiLines {
    typealias Line = TableTalk.Line

    static let madePisti = [
        Line("Baaam! Pişti!", "Pişti!"), Line("Al sana pişti! Çayını da tazele, moralin düzelsin.", "Al sana!"),
        Line("Yaz ustam, on puan! Kalemin mürekkebi bitecek bu gidişle.", "Yaz!"),
        Line("Masa kırılacak masa! Boşuna mı otuz senedir oturuyoruz bu sandalyede?", "Hah hah!"),
        Line("Bekliyordum bunu, iki eldir gözüm o karttaydı.", "Pişti!"), Line("Pişti dediğin böyle vurulur, izle de öğren!", "Pişti!"),
        Line("Aha! Tam on ikiden vurdum, pişti!", by: "Kemal"),
        Line("Ver oradan on puanı, hesabı sonra görürüz!", by: "Kemal"),
        Line("Sen atmaya devam et, ben vurmaya devam edeyim!", by: "Kemal"),
        Line("Pişti! Kusura bakma canım, oyun bu.", by: "Elif"),
        Line("Yavaş yavaş geldim, pat diye vurdum!", by: "Murat"),
        Line("Al ulan, al da gününü gör!", by: "Kemal", argo: true),
        Line("Oh olsun, çatla şimdi!", by: "Elif", argo: true),
        Line("Nah alırsın o kartı, pişti!", by: "Murat", argo: true),
        Line("Al ulan piştiyi, sok cebine!", by: "Kemal", argo: true),
        Line("Nasıl koydum ama, sesi sokaktan duyuldu!", by: "Elif", argo: true),
        Line("Pişti ulan eşşoğlueşekler, pişti!", by: "Murat", kufur: true),
        Line("Ağzına sıçtım bu elin, pişti!", by: "Kemal", kufur: true),
    ]
    static let madeJackPisti = [
        Line("Vale vale üstüne! Yirmi puan, yaz oraya kocaman!", "Yirmi puan!"),
        Line("Böylesi bayramdan bayrama olur, bugün bayram demek ki!", "Hah hah!"),
        Line("Valeyi valeyle vurdum, gerisini kahve halkı anlatsın!", "Hah hah!"),
        Line("Vale dediğin böyle günler için saklanır!", by: "Kemal"),
    ]
    static let gotPisti = [
        Line("Tüh be!", "Tüh be!"), Line("Hay aksi! Elim kırılsaydı da atmasaydım.", "Hay aksi!"),
        Line("Of, nasıl attım onu ya? Göz göre göre verdim adama on puanı.", "Of!"),
        Line("Yaktın beni! Ocağıma incir ağacı diktin.", "Yaktın beni!"), Line("Olmaz böyle şey, bu desteyi kim kardı?", "Olmaz ya!"),
        Line("Tüh, elimle verdim! Bizim hanım duymasın.", "Tüh!"),
        Line("Yahu bu kâğıdı nereden buldun, yeninde mi saklıyordun?", by: "Kemal"),
        Line("Eyvah eyvah, tansiyonum çıktı!", by: "Kemal"),
        Line("Bir daha sana kâğıt atarsam iki olsun!", by: "Kemal"),
        Line("Aa, yok artık! Bunu da mı gördüm?", by: "Elif"),
        Line("Vay arkadaş, kırk yıllık emeğim gitti.", by: "Murat"),
        Line("Hay ben böyle kâğıdın... tövbe tövbe!", by: "Kemal", argo: true),
        Line("Ulan yine mi sen, ulan yine mi pişti!", by: "Kemal", argo: true),
        Line("Ay ağzımı bozdurma şimdi bana!", by: "Elif", argo: true),
        Line("Ulan bu yaşta küfrettirecek bana bu kâğıt.", by: "Murat", argo: true),
        Line("Ben bunu sana ödetirim, yaz bir kenara.", by: "Elif"),
        Line("Hassiktir ya, yine mi pişti!", by: "Kemal", kufur: true),
        Line("Siktir git, böyle kâğıt mı olur!", by: "Kemal", kufur: true),
        Line("Ağzıma sıçtı resmen, pes!", by: "Elif", kufur: true),
        Line("Böyle kâğıdın ağzına sıçayım.", by: "Murat", kufur: true),
    ]
    static let watchedPisti = [
        Line("Vay be, ne vurdu! Çaylar devrilecek yahu.", "Vay be!"), Line("Eline sağlık, masa yerinden oynadı.", "Vay be!"),
        Line("Eyvah, bu el gitti bizden.", "Eyvah!"),
    ]
    static let tookBigPile = [
        Line("Topladım hepsini, bereketli oldu!", "Oh be!"), Line("Sabreden derviş muradına ermiş, gel bakalım buraya.", "Oh!"),
        Line("Bunların hepsi bana lazımdı, kusura bakmayın.", "Oh be!"),
        Line("Gelin yavrularım, gelin babanıza!", by: "Kemal"),
        Line("Koca desteyi tek kartla götürdüm, gördün mü?", by: "Kemal"),
        Line("Hepsi benim, teşekkür ederim!", by: "Elif"),
        Line("Sabırla koruk helva olurmuş, bak oldu.", by: "Murat"),
    ]
    static let lostBigPile = [
        Line("Hepsini götürdü ya, bize bir as bile bırakmadı!", "Of!"), Line("Tüh, bir tur daha gelseydi benimdi onlar.", "Tüh!"),
        Line("Yavaş ye, boğazında kalacak!", "Of!"),
        Line("Al al, doymadın bir türlü!", by: "Kemal"),
        Line("O yığına iki eldir göz koymuştum ben.", by: "Kemal"),
        Line("Ay içim gitti, ne güzel birikmişti.", by: "Elif"),
        Line("Koca yığın gitti, içime oturdu.", by: "Murat"),
        Line("Ulan hepsini süpürdün be, doymaz mısın sen?", by: "Kemal", argo: true),
        Line("Lan bir tane de bana bıraksaydın, insafsız.", by: "Murat", argo: true),
        Line("Yuh, bir boku da bize bırak!", by: "Kemal", kufur: true),
        Line("Götürdü it oğlu it, hepsini götürdü.", by: "Murat", kufur: true),
    ]
    static let handStart = [
        Line("Hadi hayırlısı, kâğıdın iyisi bana gelsin."), Line("İyi kar, iyi! Geçen el bütün valeler aynı kişiye gitti."),
        Line("Kaybeden çayları ısmarlar, baştan söyleyeyim."),
        Line("Dağıt bakalım, bu el rüzgâr benden esiyor.", by: "Kemal"),
        Line("Şu kâğıtları iyi kar, geçen sefer hepsi sana gitti.", by: "Kemal"),
        Line("Bu el benim, şimdiden söyleyeyim.", by: "Elif"),
        Line("Rastgele arkadaşlar, kâğıt hepimize gülsün.", by: "Murat"),
    ]
    static let waiting = [
        Line("Hadi ustam, çay soğudu, biz de soğuduk.", "Hadi!"), Line("At birini gitsin, merkez bankası mı yönetiyorsun?", "Hadi ama!"),
        Line("Sıra sende ha! Akşam ezanına kadar beklemeyelim.", "Hadi ama!"),
        Line("Kardeşim, kâğıt seçiyorsun, kız istemiyorsun!", by: "Kemal"),
        Line("Sen düşünürken ben iki çay içtim.", by: "Kemal"),
        Line("Uyudun mu? Sıra sende, sıra sende!", by: "Elif"),
        Line("Acele etme evladım, ama sabah da oldu hani.", by: "Murat"),
        Line("At ulan artık şu kâğıdı, kök saldık burada!", by: "Kemal", argo: true),
        Line("At da gidelim evladım, sövdürme adamı.", by: "Murat", argo: true),
        Line("Kâğıtlarla bakışma, at birini.", by: "Elif"),
        Line("At lan artık, götümüz uyuştu!", by: "Kemal", kufur: true),
    ]
    static let wonHand = [
        Line("Bu el benim, afiyet olsun.", "Oh be!"), Line("Yavaş yavaş gidiyoruz, acele işe şeytan karışır.", "Oh be!"),
        Line("Gördünüz mü, tecrübe konuşuyor.", "Oh be!"),
        Line("Yaz yazboza, kalem dayanmaz bana!", by: "Kemal"),
        Line("Daha yeni ısındım, asıl şimdi başlıyoruz.", by: "Kemal"),
        Line("Nasıl oynadım ama, alkış yok mu?", by: "Elif"),
        Line("Eski toprak derler buna.", by: "Murat"),
        Line("Tecrübe parayla satılmıyor evladım.", by: "Murat"),
        Line("Kapak olsun hepinize!", by: "Kemal", argo: true),
    ]
    static let lostHand = [
        Line("Kâğıt gelmedi ki, gelmeyince ne yapsın adam?", "Of of!"), Line("Bir sonraki ele bakarız, daha gün akşam olmadı.", "Of!"),
        Line("Şans bugün izinli galiba.", "Of of!"),
        Line("Bu el hediyem olsun, sonrakinde görüşürüz.", by: "Kemal"),
        Line("Bana hep boş kâğıt geldi, vallahi bak.", by: "Kemal"),
        Line("Moralim bozuldu, bana bir çay söyleyin.", by: "Elif"),
        Line("Yaşlandık be, eskiden böyle miydi?", by: "Murat"),
        Line("Bok gibi kâğıt geldi, bok gibi!", by: "Kemal", kufur: true),
    ]
    static let wonGame = [
        Line("Oyun bitti, çaylar sizden! Yanına da birer simit alırız.", "Hah hah!"), Line("Usta buradaymış, hesabı da kaybedenler ödesin!", "Hah hah!"),
        Line("Bugün bana kimse dayanamaz, var mı bir el daha?", "Hah hah!"),
        Line("Kalk kalk, sandalyeyi şampiyona bırak!", by: "Kemal"),
        Line("Yendim ulan hepinizi, çay söyleyin bana!", by: "Kemal", argo: true),
        Line("Hepinizin canına okudum ulan!", by: "Kemal", argo: true),
    ]
    static let lostGame = [
        Line("Helal olsun, güzel oynadın, hakkını verelim.", "Helal olsun!"), Line("Rövanş isterim! Böyle kalkılmaz bu masadan.", "Tüh!"),
        Line("Tamam tamam, çaylar benden. Ama yarın görüşürüz.", "Tüh!"),
        Line("Helal sana, bugün kâğıt seni sevdi.", by: "Kemal"),
        Line("Masayı kapatmayın, hırs yaptım ben!", by: "Kemal"),
        Line("Böyle oyunun ben taa... neyse, çocuk var.", by: "Kemal", argo: true),
        Line("Sıçtık, çaylar yine bana kaldı!", by: "Kemal", kufur: true),
    ]

    /// Yerden az kart alınca.
    static let smallTake = [
        Line("Bunu da alalım, dursun kenarda.", by: "Kemal"),
        Line("Damlaya damlaya göl olur.", by: "Kemal"),
        Line("Ufak ufak topluyoruz.", by: "Elif"),
        Line("Az olsun, benim olsun.", by: "Murat"),
        Line("Cebe üç beş, fena değil.", by: "Kemal"),
    ]

    /// Valeyle toplayınca.
    static let jackTake = [
        Line("Vale geldi, meydan temizlendi!", by: "Kemal"),
        Line("Valeyi bozdurdum ama değdi.", by: "Kemal"),
        Line("Valem vardı, sürpriz!", by: "Elif"),
        Line("Şu valeyi iki turdur ısıtıyordum.", by: "Murat"),
        Line("Vale dediğin süpürge gibi olacak.", by: "Kemal"),
    ]

    /// Boş yere kart atınca; pişti yeme korkusu.
    static let openThrow = [
        Line("Atıyorum ama elim titriyor, sakın vurma.", by: "Kemal"),
        Line("Al sana sahipsiz kâğıt, insaf et.", by: "Kemal"),
        Line("Şimdi bunu atsam vurursun sen.", by: "Elif"),
        Line("Boş yere atmak, aslanın ağzına el sokmak.", by: "Murat"),
        Line("Buna vurursan küserim ulan!", by: "Kemal", argo: true),
    ]

    /// El başında öndeyken.
    static let ahead = [
        Line("Fark açılıyor, haberin olsun.", by: "Kemal"),
        Line("Arkada kalanlara selam olsun!", by: "Elif"),
        Line("Öndeyim ama belli etmiyorum.", by: "Murat"),
    ]

    /// El başında gerideyken.
    static let behind = [
        Line("Arkadan geliyorum, ayak sesimi duyuyor musun?", by: "Kemal"),
        Line("Bu oyun daha dönmedi, bekleyin.", by: "Elif"),
        Line("Yavaş giden yol alır, göreceksiniz.", by: "Murat"),
    ]

    /// Yalnızca kâğıt masasında dönen sohbet.
    static let sohbet: [[Line]] = [
        [Line("Gençken bir oturuşta altı pişti yapmıştım.", by: "Murat"),
         Line("Geçen hafta beşti o, her anlatışta artıyor.", by: "Kemal"),
         Line("Seneye ona varır, bekleyin.", by: "Elif")],
        [Line("Elif, benim kâğıtlara mı bakıyorsun sen?", by: "Kemal"),
         Line("Bakmama gerek yok, yüzünden okunuyor.", by: "Elif")],
    ]
}
