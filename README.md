# Ebb · Fieldwork

[Prenesi Fieldwork za Windows (ZIP)](https://github.com/mairup/Ebb/raw/refs/heads/playable-expedition/playtest/Ebb-Fieldwork-Windows.zip). Razširi arhiv, zaženi `Ebb-Fieldwork.exe` in pritisni **Enter**.

[Prenesi prejšnjo različico Backcountry za Windows (ZIP)](https://github.com/mairup/Ebb/raw/refs/heads/playable-expedition/playtest/Ebb-Backcountry-Windows.zip).

Ebb je 2D preživetvena igra v Godotu 4.7. Mara ti je ustavila najhujšo krvavitev, roka pa je ostala nekje pri podrti peči. V kampu odpri zemljevid z **M**. Na začetku imaš štiri sledi. Za katero boš porabil kri in čas, odločaš sam.

Fieldwork uporablja isto shranjeno odpravo kot Backcountry. Z **Enter** jo nadaljuješ. Za preizkus drugega sveta brez shranjevanja dodaj argumenta `-- --ephemeral`.

## Kako igrati

Svet nastaja po kosih. Vsaka odprava dobi svoje podnebne pasove, naselja, reke in prehode. Ledeno pokrajino lahko srečaš večkrat. Roka je v eni sami oddaljeni peči. Pri Mari izveš približno smer. Radijski odmev in pričevanje v zavetišču skupaj določita območje. Če pravo peč najdeš sam, lahko rokav vzameš takoj, tudi brez boja.

Z **M** odpreš krajevni zemljevid, s **C** preklopiš na atlas. Označi smer in poišči plitvino ali suh prehod med jezeri. Če se odpraviš peš, je do roke vsaj pol ure poti. Vozovnico za poštni vlak dobiš za uslugo popotniku, jamski primerek ali tri kose jantarja. Ko potrdiš območje, z **R** v kampu ali ob oddajniku poglej vozni red. **Enter** potrdi vožnjo, **Esc** jo prekliče. V jami **M** prikaže rove in pot do izbrane točke. Časovne omejitve ni. Igra si zapomni obiskane kraje, zaloge in napredek.

Kri je skupna zaloga za preživetje, strele in izmike. Poškodbe ti zmanjšajo še razpoložljivo vzdržljivost za tek. Z raziskovanjem ali bojem nabiraš izkušnje. Ko želiš porabiti točko, pritisni **U** in izberi večjo zalogo krvi, močnejši strel, hitrejše streljanje ali hitrejše gibanje. V torbo gre pet predmetov.

Poišči omarice v zavetiščih, preglej mizo v škratovski vasi ali se z vrvjo spusti v brlog. Straža pripada kraju in si zapomni poškodbe ter ukradene predmete. Ko sprejmeš naslednjo nalogo, ostaneš v isti pokrajini z opremo, stopnjo in katalogom opažanj. Nove naloge so iskanje zdravil, popravilo radijskih postaj in reševanje pogrešanega izvidnika.

**WASD** premikanje, **Shift** tek, **preslednica** izmik, **levi klik** strel na mestu, **E** interakcija, **1–5** izbira žepa, **F** uporaba, **G / Q** odloži / vrzi, **M** zemljevid, **J** dnevnik, **U** nadgradnje.

### Zagon

Za Windows odpri `Ebb-Fieldwork.exe` v paketu za preizkus. Za razvoj odpri `project.godot` z Godotom 4.7 in pritisni **F5**. Igra sama shranjuje trenutno odpravo. Če že imaš odpravo, za preizkus drugega semena brez shranjevanja uporabi `Ebb-Fieldwork.exe -- --ephemeral --seed=2026`.

Podrobnosti o predmetih, jamah, nalogah in ekipnem preizkusu so v [terenskem priročniku](FIELD-GUIDE.md).

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/country_geography.gd
godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026 --ephemeral --survey --campaign
```

## Licenca

- **Koda: GPL-3.0-or-later** — glej [`LICENSE`](LICENSE). Kdorkoli distribuira to igro
  ali njeno predelavo, mora pod isto licenco ponuditi ustrezno izvorno kodo; ta javni
  repozitorij že služi kot takšna ponudba.
- **Sredstva (grafika, glasba, zvočni učinki): CC BY-SA 4.0** — GPL pokriva samo kodo,
  zato so ustvarjalna sredstva licencirana ločeno (Creative Commons
  Attribution-ShareAlike 4.0: atribucija obvezna, izpeljana dela pod isto licenco).
- Pisavi Radley in Spectral sta priloženi pod licenco SIL Open Font License 1.1.
  Avtorji in besedili licenc so navedeni v [zaslugah](CREDITS.md).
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
