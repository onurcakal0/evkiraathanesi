"""Rakiplerin laflarını ElevenLabs ile seslendirip Resources/Voices klasörüne yazar.

Derleme için gerekmez; yalnızca laflar (PistiLines, OkeyLines, Muhabbet) veya sesler değişince çalıştırılır.

    python3 sesler.py --dene                       hiçbir şey göndermez, kaç karakter tutacağını yazar
    python3 sesler.py --liste                      hesaptaki sesleri listeler
    python3 sesler.py --uret Elif=ID Kemal=ID Murat=ID [--sinir N]

API anahtarı koda, dosyaya veya komuta yazılmaz; macOS Anahtar Zinciri'nden okunur:
    security add-generic-password -U -a "$USER" -s elevenlabs-evkiraathanesi -w
"""
import concurrent.futures
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Resources" / "Voices"
API = "https://api.elevenlabs.io"
MODEL = "eleven_v4"
KEYCHAIN = "elevenlabs-evkiraathanesi"
PEOPLE = ["Elif", "Kemal", "Murat"]

# Konuşma hızı; Kemal aceleci, Murat ağırkanlı.
SPEED = {"Elif": 1.02, "Kemal": 1.06, "Murat": 0.93}
# Sayı içeren "104 ile açtım!" gibi lafların yerine herkesin söyleyebildiği kısa sözler.
EXTRA = {"opened": ["Açtım!"]}
# Olayın duygusu: modele ses yönergesi olarak cümlenin başına eklenir.
MOOD = {
    "madePisti": "[excited]", "madeJackPisti": "[laughs]", "gotPisti": "[sighs]", "watchedPisti": "[surprised]",
    "tookBigPile": "[happy]", "lostBigPile": "[annoyed]", "waiting": "[impatient]", "wonHand": "[proud]", "lostHand": "[sighs]",
    "wonGame": "[laughs]", "lostGame": "[sighs]", "thinking": "[thoughtful]", "opened": "[happy]", "openedPairs": "[proud]",
    "othersOpened": "[surprised]", "youOpened": "[surprised]", "tookDiscard": "[happy]", "myDiscardTaken": "[annoyed]",
    "foul": "[sighs]", "youFouled": "[laughs]", "youReturned": "[sarcastic]", "won": "[excited]", "wonBig": "[laughs]",
    "lost": "[sighs]", "ranOut": "[sighs]", "jackTake": "[happy]", "openThrow": "[nervous]", "ahead": "[proud]",
    "treated": "[happy]", "orderedAlone": "[teasing]",
}


def jobs():
    """(kişi, laf, okunacak metin) üçlüleri. Her laf tek kişinindir; böylece herkesin kendi sözleri olur.

    Sahibi yazılmamış lafların kişisi sırasından çıkar. Bu yüzden yeni laf listenin sonuna, `by:` ile eklenir;
    araya eklenirse eskilerin sahibi değişir ve hepsi yeniden üretilir.
    """
    result = []
    for name in ["Pisti/PistiLines.swift", "Okey/OkeyLines.swift", "Shared/Muhabbet.swift"]:
        source = (ROOT / "Sources" / name).read_text()
        for number, block in enumerate(re.finditer(r"static let (\w+)(?:: \[\[Line\]\])? = \[(.*?)\n    \]", source, re.S)):
            event, body = block[1], block[2]
            mood = MOOD.get(event, "")
            for i, (line, owner) in enumerate(re.findall(r'Line\("([^"]+)"(?:, "[^"]*")?(?:, by: "(\w+)")?(?:, (?:argo|kufur): true)?\)', body)):
                result.append((owner or PEOPLE[(i + number) % 3], line, f"{mood} {line}".strip()))
            for line in EXTRA.get(event, []):
                result += [(person, line, f"{mood} {line}".strip()) for person in PEOPLE]
    return result


def request(path, body=None):
    key = subprocess.run(["security", "find-generic-password", "-s", KEYCHAIN, "-w"], capture_output=True, text=True)
    if key.returncode != 0:
        sys.exit(f"Anahtar Zinciri'nde '{KEYCHAIN}' kaydı yok.")
    call = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None,
                                  headers={"xi-api-key": key.stdout.strip(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(call, timeout=90) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        sys.exit(f"ElevenLabs {error.code}: {error.read().decode(errors='replace')[:400]}")


def list_voices():
    for voice in json.loads(request("/v2/voices?page_size=100"))["voices"]:
        labels = voice.get("labels") or {}
        languages = sorted({v.get("language") for v in voice.get("verified_languages") or [] if v.get("language")})
        print(voice["voice_id"], voice["name"], voice.get("category"), labels.get("gender"), labels.get("age"),
              labels.get("language"), ",".join(languages), sep=" | ")


def record(voice, person, text, target):
    """Tek bir lafı üretir, baş ve sondaki boşluğu keser, ses düzeyini eşitler."""
    audio = request(f"/v1/text-to-speech/{voice}?output_format=mp3_44100_128", {
        "text": text, "model_id": MODEL, "language_code": "tr",
        "voice_settings": {"stability": 0.4, "similarity_boost": 0.8, "speed": SPEED[person]}})
    with tempfile.TemporaryDirectory() as work:
        raw, done = pathlib.Path(work) / "raw.mp3", pathlib.Path(work) / "done.m4a"
        raw.write_bytes(audio)
        trim = "silenceremove=start_periods=1:start_threshold=-48dB"
        chain = f"{trim},areverse,{trim},areverse,loudnorm=I=-17:TP=-1.5:LRA=9,aresample=44100,apad=pad_dur=0.06"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(raw), "-af", chain, "-ac", "1",
                        "-c:a", "aac", "-b:a", "96k", str(done)], check=True)
        target.write_bytes(done.read_bytes())


def generate(voices, limit):
    OUT.mkdir(parents=True, exist_ok=True)
    index = {person: {} for person in PEOPLE}
    todo, spent = [], 0
    for person, line, text in jobs():
        # Dosya adı içeriğe bağlıdır: değişmeyen laf ikinci kez üretilmez, kredi harcamaz.
        digest = hashlib.sha256(f"{MODEL}|{voices[person]}|{SPEED[person]}|{text}".encode()).hexdigest()[:12]
        target = OUT / f"{person.lower()}-{digest}.m4a"
        if not target.exists():
            spent += len(text)
            todo.append((voices[person], person, text, target))
        index[person][line] = target.name
    if limit is not None and spent > limit:
        sys.exit(f"{spent} karakter gerekiyor, sınır {limit}. Hiçbir şey üretilmedi.")
    with concurrent.futures.ThreadPoolExecutor(3) as pool:
        list(pool.map(lambda job: record(*job), todo))
    used = {name for clips in index.values() for name in clips.values()}
    for old in OUT.glob("*.m4a"):
        if old.name not in used:
            old.unlink()
    (OUT / "sesler.json").write_text(json.dumps(index, ensure_ascii=False, indent=1))
    print(sum(map(len, index.values())), "kayıt,", spent, "karakter harcandı")


def main():
    args = sys.argv[1:]
    if args[:1] == ["--liste"]:
        list_voices()
    elif args[:1] == ["--uret"]:
        voices = dict(a.split("=", 1) for a in args[1:] if "=" in a)
        limit = int(args[args.index("--sinir") + 1]) if "--sinir" in args else None
        if set(voices) != set(PEOPLE):
            sys.exit("Her oyuncu için ses kimliği verin: Elif=ID Kemal=ID Murat=ID")
        generate(voices, limit)
    elif args[:1] == ["--dene"]:
        work = jobs()
        for person in PEOPLE:
            mine = [text for who, _, text in work if who == person]
            print(person, len(mine), "laf,", sum(map(len, mine)), "karakter")
        print("Toplam", sum(len(text) for _, _, text in work), "karakter")
        known = json.loads((OUT / "sesler.json").read_text()) if (OUT / "sesler.json").exists() else {}
        print("Kaydı olmayan", sum(len(text) for who, line, text in work if line not in known.get(who, {})), "karakter")
    else:
        sys.exit(__doc__)


main()
