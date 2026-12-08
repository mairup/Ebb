# Ebb
Ebb je 2D preživetvena igra v Godotu. Zbudiš se ob taborni svetilki, kjer ti je Mara povezala rano. Žival ti je odnesla roko. Cilj pohoda je, da jo najdeš in do takrat ostaneš živ.

## Kako igrati

Svet nastaja po kosih, ko raziskuješ. Oranžne oznake kažejo staro geodetsko pot proti vzhodu. Lahko ji slediš, prečkaš reko po plitvini ali zaviješ v divjino po zaloge. Svetlejša voda s prodniki označuje prehod, temna globoka voda zapira pot. Ob bregu lahko poiščeš drug prehod. Na kopnem lahko tečeš.

Na razcepih zgornja tabla z znakom strehe kaže daljšo pot do zalog. Spodnja tabla s trikotnikom kaže bližnjico. Pri prehodu skozi trstičje te voda med hojo zanaša, ob označeni vrvi pa je tok šibkejši. Pri koči te čakajo obroki, na bližnjici pa lahko naletiš na tatu. Skozi kamnolom vodijo tirnice do zaloge zmajevih sadežev, ki jo straži skalni hrošč. Obe poti se združita na drugi strani. Pri novem semenu se spremenijo lega razcepov, stran zavetišča in pristop k peči.

Mara, zdravnik Ivo, terensko poročilo in radijski sprejemnik ti lahko povedo, kje je kdo nazadnje videl žival. **J** odpre dnevnik z opažanji. Obpotne kamne lahko prižgeš v poljubnem vrstnem redu, da jih boš lažje prepoznal ob vrnitvi. V zapuščenih zavetiščih lahko preiščeš omarico. Kar ne gre v torbo, ostane tam za pozneje.

Pri porušeni peči poišči razcefrano jeklenico in rokav na vitlu. Do tja lahko greš po zavetni poti ali počakaš, da skala pade, in prečkaš tire. Stopi do vitla in pritisni **E**, da dobiš roko nazaj. Pohod lahko končaš brez strela.

Začneš s 100 HP in kosom mesa. Vsako sekundo izgubiš 0,27 HP. Krvavi strel stane 1 HP, izmik pa 3 HP. Volku lahko uideš. Če želiš streljati, se ustavi in pomeri. Škratu lahko z zmago v boju vzameš nazaj ukraden predmet.

V torbi je pet mest. Med raziskovanjem lahko najdeš osem vrst zalog.

| Predmet | Učinek |
|---|---|
| Fresh Meat | Takoj povrne 25 HP. |
| Salted Jerky | Za 12 sekund ustavi naravno izgubo HP. |
| Wild Berries | Z enako verjetnostjo povrnejo 50 HP ali vzamejo 10 HP. |
| Soda Can | Za šest sekund lahko streljaš brez porabe HP. |
| Red Button | Odstrani bližnje sovražne izstrelke. |
| Carrot | Za 12 sekund razkadi močvirsko meglo. |
| Frozen Berry | Za 12 sekund povrne običajno hitrost izmika na snegu. |
| Dragon Fruit | V lavi prestreže en padajoč kamen. Zaščita preneha, ko zapustiš lavo. |

| Ukaz | Dejanje |
|---|---|
| WASD ali puščice | Premikanje |
| Shift med hojo | Tek na kopnem |
| Levi klik | Ko se ustaviš, streljaš proti kazalcu. Drži gumb za zaporedne strele. |
| Preslednica | Izmik |
| E | Pogovor, preiskovanje ali uporaba bližnjega predmeta |
| 1–5 in F | Izbira mesta v torbi in uporaba predmeta |
| G ali Q | Odloži predmet ali ga vrzi proti kazalcu |
| J ali Esc | Odpri dnevnik in ustavi igro, ali se vrni na pot |

### Zagon

Za to različico odpri `../Playtest/Ebb-Expedition.exe`. Za razvoj odpri
`project.godot` v Godotu 4.7 in pritisni **F6** v sceni `game.tscn`,
ali **F5** za zagon projekta. Igra uporablja izris GL Compatibility.
Seme je prikazano med premorom in ob koncu pohoda. Za ponovitev znanega
sveta zaženi `Ebb-Expedition.exe -- --seed=2026`.

Avtomatizirani preizkus prehodi vse regije in najde roko brez obveznih pogovorov. Preveri tudi neobvezna odkritja, premor, poraz in ponovni zagon.

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/room_geography.gd
godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026
godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026 --survey
```

Ta različica sledi dogovoru o manjšem obsegu. Izkušnje, kartice za
napredovanje in preostali predmeti iz ekipnega predloga so ideje za naprej.

## Licenca

- **Koda: GPL-3.0-or-later** — glej [`LICENSE`](LICENSE). Kdorkoli distribuira to igro
  ali njeno predelavo, mora pod isto licenco ponuditi ustrezno izvorno kodo; ta javni
  repozitorij že služi kot takšna ponudba.
- **Sredstva (grafika, glasba, zvočni učinki): CC BY-SA 4.0** — GPL pokriva samo kodo,
  zato so ustvarjalna sredstva licencirana ločeno (Creative Commons
  Attribution-ShareAlike 4.0: atribucija obvezna, izpeljana dela pod isto licenco).
- **Pogon:** Godot Engine je licenciran MIT in je združljiv z GPL; obvestilo o
  avtorskih pravicah je v [`CREDITS.md`](CREDITS.md).

> GPL proti AGPL: GPL velja, ko nekdo **distribuira** igro (jo proda, deli build ...);
> AGPL pa dodatno še, ko nekdo igro poganja na strežniku in z njo prek omrežja
> komunicirajo drugi uporabniki. Ebb se igra lokalno, zato je GPL-3.0 prava izbira.
> Če boš kdaj dodal omrežno strežniško komponento, preklopi na AGPL-3.0-or-later
> (zamenjaj besedilo v `LICENSE` in posodobi ta razdelek).

### Neobvezna glava izvorne datoteke

```gd
# <ime datoteke> — del igre Ebb
# Copyright (C) 2026 Ebb contributors
#
# Licencirano pod GNU GPL v3.0 ali poznejšo različico.
# Glej LICENSE: https://www.gnu.org/licenses/gpl-3.0.html
```
