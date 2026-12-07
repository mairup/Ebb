# Ebb
Ebb je 2D igra iz ptičje perspektive, kjer se igralec pomika skozi proceduralni teren,
medtem pa konstanto izgublja življenje. Življenje pridobi (ali izgubi) s pomočjo hrane in tako
imenovanih pickupov, na voljo ima tudi razne power-upe, ki ga naredijo močnejšega in mu
podarijo različne predmete (hitrost, počasnejše izčrpavanje življenja, obleke ...). Na terenu so
tudi sovražniki, ki igralca napadajo. Igralec lahko pred sovražniki beži ali pa se jim izogne z
dodge-rollom. V igri so tudi prisotni različni tipi terena (zimski, poletni itd.).

## Igralni preizkus · The Waystone Trail

Začneš s 100 HP in kosom mesa. Pri svetilki v Travinju z **E** ogovori Maro.
Pogreša dva člana odprave. Ob oranžnih oznakah poišči tehnikovo torbo in
odnesi medeninasto varovalko do radia z visoko anteno. Oglasi se posadka iz peči.
Kompas kaže naslednji cilj, **J** odpre terenski dnevnik z dosedanjimi namigi.
V Močvirju prižgi kamen Reed. V Ledu poišči zdravnika Iva, ki hrani ključ
za kamen Frost. V skalnem kamnolomu prižgi še Flint. Pri svetilniku nato
pokliči posadko in premagaj Lava Golema, da ji odpreš pot domov.
Če ti prej zmanjka življenja, lahko začneš nov pohod z drugim semenom sveta.

Življenje odteka s hitrostjo 0,27 HP na sekundo. Krvavi strel stane 1 HP,
izmik 3 HP. Volku lahko uideš, pri pajku se izogni izstrelkom, ledeni duh
te ob zadetku upočasni, skalni hrošč pa te z naletom odbije. Golem
izmenjuje pahljačo magme in udarec iz tal. Krog na tleh pokaže mesto udarca.
Na ledenem odseku je zdravnik z dodatno zalogo. Ob poti sta tudi dva zaboja
z zalogami. Škrat ti lahko ukrade predmet. Če ga premagaš, ga dobiš nazaj.

V torbi je pet mest. Zaloge pobiraš s hojo čeznje. Fresh Meat vrne 25 HP.
Salted Jerky za 12 sekund ustavi naravno izgubo HP. Wild Berries vrnejo 50 HP
ali vzamejo 10 HP z enako verjetnostjo. Soda Can omogoči šest sekund
brezplačnega streljanja. Frozen Berry za 12 sekund obnovi polno hitrost izmika
na snegu. Red Button počisti bližnje sovražne izstrelke.

| Ukaz | Dejanje |
|---|---|
| WASD ali puščice | Premikanje |
| Miška in levi klik | Merjenje in streljanje. Za zaporedne strele drži gumb. |
| Preslednica | Izmik v smeri gibanja ali proti kazalcu, kadar stojiš |
| E | Pogovor, odpiranje zaboja ali aktivacija kamna in svetilnika |
| 1–5 in F | Izbira mesta v torbi in uporaba predmeta |
| G ali Q | Odloži predmet ali ga vrzi proti kazalcu |
| J ali Esc | Odpri terenski dnevnik in ustavi igro, ali se vrni na pot |

### Zagon

Za lokalni Windows preizkus odpri `../Playtest/Ebb.exe`. Za razvoj odpri
`project.godot` v Godotu 4.7 in pritisni **F6** v sceni `game.tscn`,
ali **F5** za zagon projekta. Igra uporablja izris GL Compatibility.
Seme je prikazano med premorom in ob koncu pohoda. Za ponovitev znanega
sveta zaženi `Ebb.exe -- --seed=2026`.

Avtomatizirani preizkus prehodi vse regije, prižge kamne, premaga golema
in preveri premor, poraz ter ponovni zagon.

```sh
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026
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
