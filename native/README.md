# CityStrike · nativní macOS ARM64

Taktická týmová hra vytvořená v Godot 4.8. Hra má vlastní implementaci mechanik taktických FPS a využívá původní městskou geometrii Poličky vytvořenou v tomto projektu. Glock 18, USP Tactical, Desert Eagle, AK-47, M4A1 a AWP mají vlastní animované modely. [Přehled, samostatné GLB, video a samostatný export pro Mac](../weapons/README.md) jsou v adresáři `weapons` o úroveň výše.

## Spuštění na Macu

Otevři [**Spustit-CityStrike.command**](../Spustit-CityStrike.command) v kořeni projektu a zvol **Nová hra**. Vyber mapu, režim a **Založit zápas**. Přes **Esc → Ukončit zápas** se vrátíš do nabídky a můžeš změnit mapu bez restartu.

| Mapa | Herní režimy |
| --- | --- |
| [Polička · Palackého náměstí](../POLICKA.md) | Bomb, Záchrana rukojmích, Domination |
| [Litomyšl · Smetanovo náměstí](../LITOMYSL.md) | Bomb, Domination |
| [Květnice · Park Proutnice](../KVETNICE.md) | Bomb, Domination |
| District Lab · výcvik | Bomb, Záchrana rukojmích |

Ve verzi 0.2.11 mají Polička, Květnice i Litomyšl předem připravené binární 3D scény a kolizní sítě. Importované herní textury mají nejvýše 1920 × 1080 při zachování poměru stran. [Měření načítání a porovnání grafiky 0.2.11](../qa/loading-0211/README.md) zahrnují všechny mapy. Kořenový spouštěč vybírá registrované sestavení enginu 2902.

Ve verzi 0.2.9 má Polička předem připravené materiály i kolizi terénu. Při vstupu do mapy se načítá pouze rozdělená geometrie korun stromů. [Měření verze 0.2.9 a kontrola grafiky](../qa/loading-029/README.md) obsahují také výsledky pro mezipaměť Metal.

Od verze 0.2.8 se hlavní nabídka otevře bez stavby výchozí arény. Hra připravuje data během volby mapy a uchovává už navštívené mapy pro další zápasy. [Časy načítání a porovnání grafiky před úpravou a po ní](../qa/loading-028/README.md) zahrnují obě pořadí map i první spuštění po aktualizaci.

[Průchod všemi mapami ve verzi 0.2.7](../qa/main-027/README.md) · [Galerie Litomyšle](../Rendery/Litomysl-Metal/Galerie.html) · [Galerie Květnice](../Rendery/Kvetnice-Metal-FHD/Galerie.html)

`Spustit-CityStrike.command` připojí externí diskový obraz CityStrikeBuild, pokud je potřeba, a spustí nativní aplikaci. Hra i nastavení zůstávají na externím disku. Spustitelná aplikace se sestavuje do `/Volumes/CityStrikeBuild/CityStrike.app`. Archiv `dist/CityStrike-macOS-ARM64.zip` obsahuje Mac aplikaci po exportu. Nástroje Godot i jeho šablona jsou uložené v externím obrazu `/Volumes/Filip iPad/CityStrikeBuild.sparsebundle`.

`tools/run_godot.sh --editor` otevře editovatelný projekt v oficiálním Godot editoru ARM64. `tools/build_macos.sh` provede import, přípravu map pomocí `tools/bake_maps.gd` a `tools/bake_policka.gd`, export macOS ARM64 a kontrolu podepsaného `.app` balíčku. Žádné Windows nebo Linux exporty v této fázi nevytváříme.

### Samostatná vývojová sestavení

Aktuální ovládání mířidel, optiky AWP, tlumiče a režimu střelby otevře [Spustit-CityStrike-Mireni.command](../Spustit-CityStrike-Mireni.command) v Metal sestavení.

Pro novou [střelbu a přesnost](#střelba-a-přesnost) použij [Spustit-CityStrike-Strelba.command](../Spustit-CityStrike-Strelba.command). Spouští verzi 0.2.6 z adresáře `build/CityStrike-Strelba` se sdíleným profilem hráče na CityStrikeBuild. Pro rychlé porovnání rozptylu zvol **District Lab**, střílej do zdi a porovnej jednotlivé rány ve stoje, v běhu a v podřepu. Ostatní spouštěče používají vlastní sestavení.

## Hraní a sledování zápasů až 20 na 20

V **Nová hra** zvol mapu a režim. U **Počet hráčů** nastav šipkami velikost od **1 na 1** do **20 na 20**. Na Poličce můžeš hrát Bomb, Záchranu rukojmích i Domination. Litomyšl a Květnice podporují Bomb a Domination, District Lab podporuje Bomb a rukojmí.

- **Hrát** — zvol **Policie** nebo **Teroristé** a stiskni **Založit zápas**. Při velikosti 20 na 20 tě doplní devatenáct spoluhráčů a druhá strana má dvacet botů. V Domination se na začátku nasaď přes mapu.
- **Sledovat** — zvol **Divák** a stiskni **Založit zápas**. Oba týmy se naplní boty a zápas se spustí automaticky. Šipky **← / →** přepínají živé postavy obou týmů. Po vyřazení sledované postavy kamera přejde na další. **Tab** zobrazí skóre a **Esc** otevře pauzu.

Při zakládání LAN lze také zvolit až dvacet hráčů na stranu. Příchozí hráči mohou převzít místa botů. Volba diváka patří místnímu zápasu.

## Boti ve verzi 0.2.5

V **Nová hra** nebo při založení LAN zápasu zvol **Obtížnost botů → Lehká, Normální nebo Těžká**. Výchozí je Normální. Volba mění dobu reakce, rychlost otáčení a přesnost míření. Boti mají na všech úrovních stejné zorné pole, pravidla viditelnosti a výbavu podle pravidel režimu.

Bot se za blízkým výstřelem otočí. Když soupeř zmizí, krátce sleduje místo, kde ho naposledy viděl. Kouř, překážka a spoluhráč v přímé dráze zablokují další stisk spouště. Bot s prázdnou hlavní zbraní může při kontaktu přejít na nabitou pistoli a v klidu hlavní zbraň přebít.

V **Bomb** si tým vybírá jednoho bota pro zvednutí ztracené bomby nebo zneškodnění. Rozběhnutou interakci spoluhráče respektuje. V **Domination** se boti dělí mezi vlajky podle jejich vlastnictví, obsazování a cílů ostatních spoluhráčů. V **Záchraně rukojmích** dovede obránce pomalejší doprovod až do zóny a pak se může vrátit pro další postavu. Na LAN rozhoduje o chování botů hostitel.

## Výkon společné verze 0.2.4

Měření v této části pocházejí z verze 0.2.4. Aktuální společnou verzi s novou AI pro všechny tři režimy otevírá `Spustit-CityStrike.command`. Samostatný spouštěč pro Domination otevírá starší oddělené sestavení.

Spouštěč hry i `tools/run_godot.sh` vyhradí pro proces Godotu adresář `/Volumes/CityStrikeBuild/user-root` na externím disku. Zde zůstává mezipaměť shaderů Godotu. Původní přímý spouštěč `native/Spustit-CityStrike.command` od 0.2.9 povoluje navíc zápis ovladače Metal pouze do složky `cz.citystrike.game/com.apple.metal` v systémové mezipaměti aktuálního uživatele. Jestliže nelze ověřit bezpečnou cestu k této složce, vypíše upozornění a ponechá původní omezení zápisu. Aktuální kořenový spouštěč s enginem 2902 a editor používají omezení zápisu na externí disky. Profil hráče zůstává v `/Volumes/CityStrikeBuild/settings`.

[Protokol s výsledky, záběry a časy jednotlivých snímků](../qa/native_final_release_verification_024.md) rozlišuje nativní Full HD a FSR 1 na 90 %. Hra ve zkoušených úsecích nedosáhla stabilních 120 FPS. Profil výstupu ponechává stíny, odrazy, detaily vegetace, MSAA 4×, FXAA, SSAO i záři.

## Nastavení

Hlavní menu nabízí založení zápasu, LAN, nastavení, přehled hry a ukončení. Nastavení lze otevřít i z pauzy. Nový profil používá Full HD, MSAA 4×, FXAA, stíny, 100 % interní rozlišení, vypnutý VSync a limit 120 FPS. Video zahrnuje režim okna, rozlišení, VSync, limit FPS, měřítko 3D obrazu, MSAA, FXAA, stíny, jas a FOV. Audio obsahuje nezávislé hlasitosti, myš citlivost a invertování, zaměřovač velikost i barvu. Klávesy a tlačítka myši lze přemapovat, duplicitní vazby se vymění a Escape zůstává pro menu. Použité volby se ukládají do `CityStrikeBuild/settings/settings.cfg` na externím disku.

### Video na Macu

Pro současnou instalaci na externím disku je připravený profil **Vlastní · AMD FSR 1 · 90 %**. Ve Full HD počítá scénu v 1728 × 972 a rozhraní v 1920 × 1080. Na čisté instalaci z archivu zůstává výchozí nativní obraz. Stejný profil FSR lze zvolit přes **Zvětšení 3D obrazu → AMD FSR 1**, posuvník **Rozlišení 3D vykreslení → 90 %** a **Použít**. Tlačítko pro 120 Hz vrací nativní rozlišení. Chceš-li zároveň FSR, nastav ho po výběru monitoru.

V **Nastavení → Video** otevři **Rozlišení 3D · profil**. Před potvrzením uvidíš rozlišení 3D obrazu, výstupu a přehled vypnutých efektů. Stávající uložený profil se změní až tlačítkem **Použít**. Vlastní úpravy efektů i měřítka jsou možné. Při zvětšení obrazu lze vybrat Apple MetalFX Spatial nebo AMD FSR 1. Rozhraní, radar a zaměřovač zůstávají v rozlišení výstupu.

| Profil | Měřítko 3D | MSAA | Stíny a zrcadlení města ve vodě | SSAO a záře |
|---|---:|---:|---|---|
| Nativní | 100 % | 4× | ano | ano |
| Kvalita | 77 % | 4× | ano | ano |
| Vyvážený | 67 % | 4× | ano | ano |
| Výkon | 50 % | 4× | ano | ano |

**Připravit pro 120 Hz** vybere nejrychlejší připojený monitor s alespoň 120 Hz, výhradní celou obrazovku, nativních 1920 × 1080, MSAA 4×, FXAA, stíny, SSAO, záři a zrcadlení města, vypnutou VSync a limit 120 FPS. Tlačítko vždy vypne zvětšení obrazu a nastaví plnou kvalitu. Obnovovací frekvence monitoru a limit neznamenají, že GPU dosáhne 120 FPS.

Zmenšení rozlišení 3D scény vyžaduje ruční volbu. Profily zvětšení zachovávají nastavení efektů. Tabulka počítá s výchozími hodnotami. Tlačítko **Použít** změny potvrdí.

Výhradní celá obrazovka využívá vybrané rozlišení výstupu i na kombinaci Retina a externího panelu. Běžná celá obrazovka využívá velikost systémové plochy. Při testu výkonu použij **Bez limitu** a vypnutou VSync. Pro kontrolu zapni **Zobrazovat FPS**.

## Ovládání

- WASD a myš — pohyb a míření, Shift — pomalá chůze, Ctrl — skrčení, mezerník — skok.
- **3** vytáhne nůž. **Levé tlačítko** provede rychlý sek, **pravé tlačítko** silnější bodnutí na kratší vzdálenost. Držením tlačítka se útok opakuje. Bodnutí do zad vyřadí soupeře i ve vestě.
- **Q** přepíná mezi aktuální a poslední použitou zbraní. Po přechodu z pušky na nůž vrátí první Q pušku a další Q nůž. Odhozené a spotřebované předměty se přeskočí. Zkratku lze přemapovat v nastavení jako **Poslední zbraň**.
- Levé tlačítko myši střílí nebo odhazuje granát. R přebíjí a F spouští prohlídku šesti nových zbraní.
- Držením pravého tlačítka myši (nebo C) se u střelných zbraní srovnají mechanická mířidla. U AWP pravé tlačítko postupně přepíná dva stupně zoomu a běžný pohled. T nasazuje a snímá tlumič u USP a M4A1, X přepíná režim střelby u Glocku 18 a FAMAS.
- B — nakupování ve vyhrazeném nákupním čase a zóně. 1–7 — sloty zbraní, G — odhození zbraně, E — interakce, bomba, sběr výbavy a rukojmí. Tab — skóre, Escape — menu. F3 automatický nákup, F4 opakovaný nákup, N noční vidění. V obchodě lze koupit jednotlivý zásobník nebo doplnit dostupnou zásobu munice.
- Režim záchrany rukojmích umožňuje obráncům odvést rukojmí do evakuační zóny.
- V hlavním menu je hra proti botům nebo LAN host/join přes UDP port 27832. Server rozhoduje o poškození, inventáři, kreditech a výsledcích kol.

## Týmový hlas na LAN

Od verze 0.2.10 v zápase po síti podrž **V**, mluv a po domluvení klávesu pusť. Hlas slyší spoluhráči z tvého týmu. Funguje i při čekání na nasazení nebo po vyřazení. Herní HUD ukazuje vysílání a jména mluvících spoluhráčů.

V **Nastavení → Audio** uprav hlasitost spoluhráčů, citlivost mikrofonu nebo hlasovou komunikaci vypni. Klávesu lze změnit v **Ovládání → Týmový hlas (držet)**. CityStrike používá vstupní zařízení vybrané v nastavení zvuku macOS. Když systém požádá o přístup k mikrofonu, povol ho. Přístup lze spravovat v **Nastavení systému → Soukromí a zabezpečení → Mikrofon**.

Záznam mikrofonu běží jen při držení Push-to-Talk v síťovém zápase a skončí i při otevření pauzy, ztrátě fokusu nebo odpojení. Pro týmový hlas používej na všech počítačích stejnou verzi hry.

## Střelba a přesnost

Mezera mezi rameny zaměřovače ukazuje rozptyl další rány. Při běhu se zvětší, při zastavení a skrčení se stáhne. Po dopadu chvíli počkej, než se přesnost vrátí. Při souvislé palbě mířidla stoupají a vychylují se do stran. Pohyb myši může tenhle pohyb kompenzovat. Pauza mezi dávkami umožní zbrani se uklidnit.

- **Glock 18 a FAMAS** přepneš klávesou X na tři rány. Stačí krátký stisk levého tlačítka. Další dávku spustí nový stisk. Režim ukazuje panel s municí.
- **M3 a XM1014** doplňují náboje jednotlivě. Jakmile je v zásobníku aspoň jeden náboj, výstřel přeruší přebíjení.
- **AWP** se zpřesňuje během přiblížení optiky. Po výstřelu závěr dokončí cyklus a obnoví zvolené přiblížení.
- **Výstroj** chrání jednotlivé části těla. Vesta kryje hrudník a břicho, přilba hlavu. Poškození klesá se vzdáleností a při průstřelu překážky. Zásah krátce zpomalí pohyb.

Na LAN používej na obou stranách sestavení se stejnou verzí střelby. O zásahu rozhoduje hostitel. [Měření a omezení modelu](../qa/gunplay/README.md) uvádějí podrobnosti.

## Domination na Poličce

V **Nová hra** nebo **Hra po síti → Vytvořit LAN server** vyber **Polička → Domination**. Výchozí velikost je **10 na 10**. Místní hru doplní boti. Na LAN při velikosti 2–20 začínáš s boty a příchozí hráči postupně přebírají jejich místa. Velikost 1 na LAN vytvoří server bez botů. Server přiřazuje příchozí do týmu s menším počtem lidí, nejvýš 20 na straně. Pro LAN musí všichni používat sestavení s Domination.

Před prvním nasazením klikni na vlastní základnu a **Nasadit**. Po smrti máš šest sekund na výběr. Klikni na základnu nebo na vlastní vlajku přímo na mapě či v seznamu a potvrď **Nasadit**. Výběr můžeš měnit i během odpočtu. Když tým bod ztratí před potvrzením, musíš vybrat jiný. Základny zůstávají dostupné po celý zápas. Policie má modrou u Šaffovy a Václavské, teroristé oranžovou v severovýchodní části Palackého náměstí. V hlavním menu **Profil hráče** nastav přezdívku, skin a tři loadouty. Při nasazení vyber jeden přímo u mapy. Primární zbraň, pistole nebo brokovnice ve druhém slotu a nůž jsou zdarma. Granáty (nejvýše dva) a kevlar se při nasazení kupují za klasické ceny. Zápas začíná s 5 000 cr a kredity se uchovávají mezi životy. Obchod B zůstává dostupný 12 sekund po nasazení. Nad viditelnými vzdálenými postavami jsou malé modré nebo červené kruhy.

| Vlajka | Místo | Poloměr | Využití |
|---|---|---:|---|
| A | Václavská | 7 m | Západní přístup od kostela |
| B | Nám. B. Martinů | 8 m | Otevřený prostor u Riegrovy |
| C | Kostelní | 5,5 m | Úzká křižovatka u Masných krámů |
| D | Hradební | 7,5 m | Jižní cesta parkem u rybníka |
| E | Palackého náměstí | 8 m | Východní vstup do centra |

**Obsazování** probíhá automaticky uvnitř vyznačeného kruhu. Počítají se živí hráči obou týmů včetně botů. Za shodného počtu se postup zastaví. Při převaze jednoho trvá stažení nepřátelské vlajky 6 sekund a vytažení vlastní dalších 8 sekund. Rychlost roste s odmocninou početní převahy. Čtyři proti nule nebo pět proti jednomu zvládnou obě fáze za 3 a 4 sekundy. Odchod všech zachová rozpracovaný postup. Vlastní tým může vybojovanou pozici ubránit a vlajku vytáhnout zpět.

**Skóre** roste o jeden bod za každou celou sekundu vlastnictví každé vlajky. Body běží do neutralizace, neutrální stanoviště neboduje. Rozhoduje dosažení **2 000 bodů** nebo **10 sekund nepřetržitého držení všech pěti vlajek**. Ztráta kterékoliv z nich vynuluje odpočet. Při současné shodě na limitu rozhodne první náskok. Po výsledku začíná další zápas s neutrálními body. Tab ukáže statistiky, Escape otevře nabídku zápasu.

Pravidla a rozložení jsou v `scripts/domination/control.gd`, nasazení a boti v `battle.gd` ve stejné složce. Podklad mapy nasazení přegeneruje `python3 tools/export_tactical_map.py` z místních geodat ČÚZK.

## Bomb na Poličce

V nabídce **Nová hra** nebo **Hra po síti → Vytvořit LAN server** vyber **Polička · Palackého náměstí** a režim **Bomb**. Odpočet nastavíš před startem od 20 do 60 sekund po pěti sekundách. Výchozí hodnota je 40 sekund. O časech, položení a výsledku rozhoduje hostitel.

**Útočníci** dostanou na začátku kola jednu bombu. V místní hře ji jako útočník dostaneš ty. Radar i značky v ulicích tě dovedou do oranžového kruhu A nebo modrého kruhu B. Zastav se a drž **E po dobu 3 sekund**. Můžeš také vybrat bombu klávesou **5** a držet **levé tlačítko myši**. Pak braň položenou bombu. Před výbuchem se stáhni do bezpečí.

- Vybranou bombu odhodíš klávesou **G**. Po smrti nosiče zůstane ležet na zemi. Spoluhráči ji převezmou přiblížením. Pokud ji chceš hned zpět, počkej necelou sekundu a podrž **E** nebo od ní odejdi a vrať se.
- **Obránci** hlídají obě místa. Když bomba začne pípat, najdi ji v červeném kruhu, zastav se do 2,4 m od ní a drž **E**. Zneškodnění trvá **10 sekund**, se sadou **5 sekund**. Sada stojí **200 kreditů** v nabídce **B → Vybavení**. Po smrti spoluhráče ji můžeš sebrat.
- Pohyb, puštění tlačítka, změna zbraně nebo smrt přeruší akci. Další pokus začíná od nuly. Při shodě času rozhoduje výbuch. Za úspěšné položení i zneškodnění získáš 450 kreditů.
- Před položením vyhraje tým, který vyřadí soupeře. Vypršení času bez položení znamená výhru obránců. Po položení bomba běží i po vyřazení celého útočného týmu. Útočníci vyhrávají výbuchem nebo vyřazením všech obránců. Zápas se hraje do sedmi výher.

## Úpravy

| Obsah | Soubor |
|---|---|
| Nabídka obchodu, cena, typ munice, poškození, rychlost střelby | `data/equipment.json` |
| Ekonomika a časy kol, rychlost pohybu, nákupní zóna | `data/match.json` |
| Pravidla kol | `scripts/rules.gd` |
| Odpočet, zvuky, výbuch a navádění na A a B | `scripts/bomb_feedback.gd`, `scripts/bomb_plume.gdshader`, `scripts/bomb_markers.gd`, `scripts/radar.gd` |
| Přesnost, zpětný ráz, zásahové zóny a průstřely | `weapons/fire_control.gd`, `weapons/hit_zones.gd`, `weapons/ballistics.gd` |
| Server, multiplayer, cíle mapy, nákup a střelba | `scripts/game.gd` |
| Vnímání a ovládání botů, volba herních cílů | `scripts/bot_brain.gd`, `scripts/game.gd`, `scripts/domination/battle.gd` |
| Pohyb, zbraně, inventář a zdraví postavy | `scripts/actor.gd` |
| Nákupní panel, menu a HUD | `scripts/hud.gd` |
| Výběr modelů | `scripts/weapon_models.gd` |
| Zbraně, ruce, klipy a zvuky | `weapons/*.glb`, `weapons/handling.gd`, `weapons/scope.gd`, `weapons/audio/` |
| Polička, kolizní geometrie a navigace | `scripts/arena.gd`, `maps/render/policka_render.glb`, `maps/policka_collision.glb`, `data/policka_lanes.json` |
| Menu, nastavení a ovládání | `scripts/hud.gd`, `scripts/settings.gd`, `scripts/settings_menu.gd` |
| Nastavení projektu a Apple Metal | `project.godot` |

Od verze 0.2.1 používá nativní mapa přímo rozvinutou 3D scénu `build/Policka.html`, ze které vznikly referenční obrázky v `Rendery/Policka-4K`. Nástroj `tools/export_policka_render.cjs` ověřuje SHA-256 zdroje proti `qa/rendery-4k.json` a exportuje původní geometrii, mapy materiálů, barvy a transformace instancí. Výsledkem je `maps/render/policka_render.glb` a `data/policka_render.json`; `tools/pack_policka_instances.py` seskupuje instance pro nativní vykreslení. `maps/policka_visual.gd` nastavuje materiály, HDR oblohu, detailní terén, Metal Forward+ osvětlení, kontaktní stínování a zrcadlení města v rybníku. Zdrojová data kolizí ze `build/policka_css.vmf` převádí `tools/extract_policka_collision.py` do `maps/policka_collision.glb`. Vlastní povrch krajiny má kolize přímo z detailní renderové geometrie. `tools/generate_city_lanes.py` připravuje geodetické uliční podklady v `data/policka_lanes_survey.json`. `tools/repair_policka_navigation.py` doplňuje a propojuje průchozí okolí podle skutečné výšky terénu a kolizní kapsle. Voda za promenádou je samostatná hráčská hranice (kolizní vrstva 8). `tests/navigation_debug.gd` fyzicky ověřuje body a spoje, hranici, vodu a průchody k oběma plantům. Další městské mapy lze přidávat jako Godot scény nebo GLB s vlastními kolizemi, spawn pointy a cíli.

Geodata: © ČÚZK, CC BY 4.0, ortofoto 2024, DMR 5G, DMP OK, KN a RÚIAN. Zdrojová městská mapa je postupně rozpracovaný vlastní projekt. Finální zvuky, animace, modely a vizuály zbraní a postav budou postupně doplňovány.

## Ověření

Testy režimu Bomb se spouštějí v adresáři `native`. Síťový test používá dvě instance hry na stejném Macu. Spusť příkaz pro klienta po hlášení `BOMB LAN READY` hostitele.

```sh
tools/run_godot.sh --headless --fixed-fps 60 --script res://tests/bomb.gd
tools/run_godot.sh --headless --fixed-fps 60 --script res://tests/bomb_bots.gd
tools/run_godot.sh --audio-driver Dummy --fixed-fps 60 --script res://tests/bomb_visual.gd
tools/run_godot.sh --headless --script res://tests/bomb_network.gd -- --host
tools/run_godot.sh --headless --script res://tests/bomb_network.gd
```

Kontrolu šesti GLB a jejich chování spouští `tools/run_godot.sh --headless --script res://tests/arsenal.gd`.

Nativní headless kontrola pravidel a fyzické herní scény: `tools/run_godot.sh --headless --script res://tests/smoke.gd`. Test lokálního síťového hostitele a klienta je v `tests/network.gd`. Grafická zkouška v Metal rendereru je v `tests/visual.gd`, `tests/map_views.gd` a `tests/match_render_perf.gd`. Záznamy ověření jsou v hlavním `qa/` adresáři projektu.

Tento zdrojový základ je vývojový prototyp. Otevřené jsou zejména kompletní finalizace vlastních modelů, ladění zbraní a pohybu, mapové detaily, audio a rozsáhlé testování multiplayeru. Kód a herní data jsou přímo editovatelné.
