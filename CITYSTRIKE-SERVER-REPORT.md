# CityStrike – technický report a zadání pro vývoj herního serveru

**Předávací dokument pro vývoj na druhém PC**  
**Výchozí zdrojová verze 0.2.10 ve vývoji, předchozí 0.2.9, Godot 4.8**

## 1. Cíl a současný stav projektu

CityStrike je nativní týmová taktická 3D FPS hra s vlastními městskými mapami, zbraněmi, balistikou, herními pravidly a umělou inteligencí. Současná síťová hra umožňuje hráči založit LAN zápas, ke kterému se ostatní připojují prostřednictvím IP adresy. Hostitel zároveň simuluje celý zápas.

Cílem další etapy je vytvořit **samostatný dedikovaný autoritativní herní server pro 40 skutečných hráčů, 20 policistů proti 20 teroristům**. Server poběží bez grafického rozhraní, monitoru a hráče obsluhujícího hostitelskou instanci. Mac klient CityStrike se připojí k serveru na druhém PC přes síť. Prázdná hráčská místa budou podle konfigurace obsazovat boti.

První vydání má obsloužit jeden zápas v jednom procesu, podporovat existující mapy a režimy a zachovat jejich současné mechaniky. Po ověření lokální sítě má následovat příprava internetového provozu včetně řízení přístupu, odolnosti vůči nedůvěryhodným vstupům a provozního dohledu.

Dokument vychází z prohlídky zdrojů CityStrike a uložených výsledků testů. Při jeho tvorbě se projekt posunul z 0.2.9 na 0.2.10, která přidává týmový hlasový chat. Hlasová komunikace je zahrnuta podle aktuálního zdrojového kódu. Její funkční ověření v dedikovaném provozu zůstává k provedení. Hardwarové hodnoty, výkonnostní cíle a požadavky na dedikovaný server představují zadání k realizaci. Je nutné je ověřit na cílovém PC. Hotový dedikovaný produkční export dosud nebyl doložen.

## 2. Doporučený počítač a prostředí

### Kapacita pro jednu instanci zápasu 20 vs. 20

| Zdroj | Počáteční minimum pro vývoj | Doporučená rezervace pro první nasazení |
|---|---|---|
| CPU | 2 moderní výkonná jádra / vCPU | 4 výkonná jádra / vCPU, stabilní jednojádrový výkon |
| RAM | 4 GB | 8 GB, po měření těžkých map případně 16 GB |
| Disk | 20 GB volného prostoru na SSD | 40 GB volného prostoru na SSD/NVMe pro release, logy a návrat k předchozí verzi |
| Síť | 100 Mbps, stabilní upload a download | 1 Gbps rozhraní, dostatečná odchozí kapacita |
| GPU | Bez požadavku na výkonnou GPU po dokončení headless varianty | Bez požadavku na GPU |
| OS | 64bitový systém kompatibilní se serverovým exportem Godot | 64bitový Linux, například Ubuntu Server |
| Připojení | Kabelový Ethernet doporučen | Stabilní IP v LAN, pro vzdálené hraní veřejně dostupný UDP port |

Pro vývoj na PC, kde současně běží editor, kompilace a testovací klienti, je pohodlnější 16 GB RAM. Minimum je odhad, který závisí na skutečné spotřebě paměti městských map. U virtuálního serveru má význam stabilita přiděleného CPU a prodleva plánování, protože fyzika musí dokončit každý krok včas.

Současný macOS klient má archiv přibližně 434 MiB. Složky zdrojových map, zbraní a operátorů mají dohromady přibližně 988 MiB. Velikost souborů neudává spotřebu RAM procesu. Tu ovlivňují načtené kolize, navigace, animace, scény, dočasné struktury a stav serverového exportu. Před finálním výběrem hostitele požadujeme měření CPU a RAM s plnou kapacitou zápasu.

Pokud druhý počítač používá Windows, lze headless server vyvíjet a zkoušet i na Windows s odpovídajícím Godot binárním souborem. Pro dlouhodobý samostatný provoz je doporučen Linux. Cílová architektura procesoru a OS musí odpovídat vyrobenému exportu. [Dokumentace k dedikovaným serverům Godot](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_dedicated_servers.html)

## 3. Aktuální technologie hry

| Oblast | Nalezený stav |
|---|---|
| Aplikace | CityStrike 0.2.10 ve zdrojích, dosavadní macOS ARM64 archiv 0.2.9 |
| Engine | Godot 4.8, dle místních QA logů `4.8.stable.official.6b1d9928d` |
| Herní logika | GDScript, `native/scripts/` a `native/weapons/` |
| Klientské vykreslování | Forward+, Apple Metal na Macu |
| Síť | `ENetMultiplayerPeer`, vysokourovňové Godot RPC přes UDP |
| Herní port | **27832/UDP** |
| Týmy | Policie `2`, teroristé `3` |
| Kapacita | 1 vs. 1 až 20 vs. 20, nejvýše 40 postav celkem |
| Simulace | 60 fyzikálních kroků/s |
| Přenos stavu | Nominálně 20 aktualizací/s, interval 0,05 s |
| Hostování | LAN host je současně autoritou a hráčem |
| Připojení | Nabídka Hra po síti, ručně zadávaná IP adresa |
| Týmový hlasový chat | Vývojová verze 0.2.10, PCM 16 kHz, ENet kanál 1 |

V hlavním zdrojovém projektu je pouze exportní preset `macOS ARM64`. V `engine/rust48/` existuje samostatná větev klienta s vlastním sestavením Godotu a Rust optimalizacemi geometrie, viditelnosti a stínů. Tyto úpravy jsou zaměřené na vykreslování. Síť a hlavní pravidla zápasu jsou v GDScriptu. Pro server je potřeba ověřit build hlavní herní logiky na odpovídajícím Godotu pro cílovou platformu. U Rust klienta ověřit kompatibilní RPC a herní zdroje, pokud se právě tento klient použije pro připojení. Archiv macOS nelze přímo spustit jako server na Linuxu nebo Windows.

### Podporované mapy a režimy

| ID mapy v kódu | Název | Bomb | Domination | Rukojmí |
|---|---|:---:|:---:|:---:|
| `policka` | Polička, Palackého náměstí | Ano | Ano | Ano |
| `training` | District Lab, výcvik | Ano | — | Ano |
| `litomysl` | Litomyšl, Smetanovo náměstí | Ano | Ano | — |
| `kvetnice` | Květnice, Park Proutnice | Ano | Ano | — |

Server přijímá jen existující ID a podporovanou kombinaci mapy a režimu. Při připojení sdělí klientovi, kterou mapu a režim načíst. Mapové balíčky budou připravené předem na obou stranách. Stávající protokol přes síť předává ID mapy a herní stav, takže klient potřebuje vlastní herní prostředky.

## 4. Architektura serveru

```text
 CityStrike klient macOS                 Další herní klienti
  vstup, grafika, zvuk, HUD               vstup, grafika, zvuk, HUD
            |                                         |
            +------------- UDP 27832 / ENet ---------+
                                |
                     Dedikovaný Godot server
                  autoritativní simulace 60 Hz
                                |
           +--------------------+--------------------+
           |                    |                    |
      fyzika mapy          pravidla zápasu       boti a navigace
      pohyb a zásahy       skóre a ekonomika     plánování tras
      zbraně, granáty      cíle, inventář        týmové úkoly
           |                    |                    |
           +------ síťový stav, potvrzené události ---+
```

Server je jediným zdrojem pravdivého herního stavu. Klient odesílá požadované akce, směr míření a požadovaný pohyb. Server sám rozhoduje o přípustnosti, kolizích, skutečném pohybu, výstřelu, zásahu, odhození a sebrání výbavy, nákupu, smrti, respawnu a výsledku zápasu. Klienti podle výsledků vykreslí scénu, zvuk, zbraně, animace, HUD a efekty.

### 4.1 Zvolená implementační cesta

Použít stávající Godot projekt `native/` jako společný zdroj klientské a serverové herní logiky. Zachovat stávající `CityGame`, pravidla, balistiku, fyziku, síťové RPC a mapová data. Doplnit serverovou cestu startu a postupně oddělit volání klientské prezentace od simulace.

Godot umožňuje použít `--headless` a export s feature tagem `dedicated_server`. To dovoluje vyrobit samostatné spustitelné vydání bez okna. Aktuální skripty v CityStrike už některou práci s grafikou v headless režimu přeskakují, současně ale stále vytvářejí HUD a vyžadují některé vizuální prostředky. Pouhé spuštění existující aplikace s `--headless` tedy samo o sobě nezajistí skutečný autonomní server. [Dedikovaný export Godot](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_dedicated_servers.html)

### 4.2 Podmínky nové serverové cesty

1. Přidat konfigurovatelný serverový vstup, například režim detekovaný přes `OS.has_feature("dedicated_server")` nebo vlastní argument `--server`.
2. Načíst pravidla hry a arénu. Připravit kolize, navigační graf, startovní místa, zásahové zóny, výbavu a cíle režimu. Při chybě ukončit start s jasnou diagnostikou.
3. Vytvořit ENet server na zadaném portu a nastavit kapacitu vzdálených hráčů. Peer ID serveru zůstává `1`. Serverové ID nemá představovat hrající postavu.
4. V dedikovaném režimu vynechat vytvoření lokálního lidského aktéra. Funkce `local_actor()` může vracet `null` po celý běh. Simulace, síťové RPC a volání HUD musí tento stav správně snášet.
5. Naplnit oba týmy boty, pokud to konfigurace požaduje. Povolit připojení skutečných hráčů do volných míst a převzetí míst botů. V plném zápase obsloužit všech 40 vzdálených hráčů.
6. Vyřadit serverové vykreslování, vstup z klávesnice/myši, menu, místní mikrofon i zvukové přehrávače, odrazy, stíny a načítání čistě vizuálních dat. Zachovat herně podstatné části, například trajektorii granátu, oblast kouře, polohu zbraně, časování zbraní, zásahové zóny a přeposílání týmového hlasu.
7. Po startu vypsat adresu, port, verzi serveru, protokol, mapu, režim, limit hráčů a stav připravenosti. Klientům povolit vstup do zápasu po úspěšné inicializaci.
8. Umožnit administrátorovi změnit mapu/režim nebo ukončit a znovu založit zápas. Při změnách během hry definovat chování připojených klientů a načtení nové mapy. První verze může použít změnu konfiguračního souboru a restart instance.

### 4.3 Kritické závislosti mezi prezentací a simulací

`CityGame._ready()` nyní vytváří HUD, načítá zvuky, načítá nastavení hráče, registruje vstup a připojuje síťové signály. `load_arena()` a `begin_session()` volají HUD a připravují některé zbraňové či animační zdroje. `CityActor` vytváří model postavy, zbraňové uzly a volá objekt `handling`. `game.gd` používá začátek efektu výstřelu z `handling.muzzle()` a funkce `grenade_visual()` zároveň vytváří záznam kouře používaný AI.

Rozdělení musí proběhnout podle skutečných závislostí. Například fyzikální kolize některých map vznikají z částí připravené geometrie. Vymazání celé renderové scény nebo GLB může odstranit kolize či změnit balistiku. Časy mechanik, pohyb, hitboxy a výsledky zákroků musí po odpojení prezentace odpovídat původní hře.

## 5. Co musí server počítat a rozhodovat

### 5.1 Životní cyklus hráčů a týmů

- Přijmout připojení, přiřadit síťové ID, zkontrolovat verzi klienta a zařadit hráče až po potvrzení připravenosti mapy.
- Rozlišit čekající, hrající, mrtvé a odpojené hráče, boty a případné budoucí diváky.
- Vyvažovat týmy podle počtu lidí a respektovat zvolenou kapacitu na tým i celkem. Oba týmy se stejnou velikostí mají při plném zápase po 20 postavách.
- Při příchodu člověka uvolnit příslušného bota bezpečně včetně jeho navigace, příkazů a herních objektů. Zabránit duplicitě postav a koliznímu překryvu spawnů.
- Po odpojení hráče odstranit jeho příkazy a herní stav, zrušit probíhající akci, odhodit nesenou bombu a doplnit bota podle režimu. V současném Bomb/Rukojmí kódu se boti znovu doplňují při zahájení kola, v Domination mohou být doplněni bezprostředně po odpojení.
- Obsloužit příchod během hry. Bomb/Rukojmí nyní pozdně připojenou postavu v živém kole ihned vyřadí, aby čekala na další kolo. Domination má vlastní postup nasazení.
- Zpracovat plný server, dlouho načítajícího se klienta, přerušené připojení, duplicitní potvrzení, timeout a znovupřipojení. Obnovení původní identity, kreditů a skóre po přerušení vyžaduje samostatný mechanismus.

### 5.2 Pohyb a fyzika

- 60Hz fyzikální simulace, gravitační zrychlení 9,8 m/s², pohyb ve světových metrech.
- Výchozí základní rychlost 5,0 m/s, chůze 2,35 m/s, pohyb v podřepu 1,85 m/s. Výslednou rychlost mění vybavená zbraň a herní stav.
- Kolizní kapsle postavy, skrčení, skákání, schody, podloží, hranice mapy, pád a omezení pohybu. Výchozí výška kapsle se mění mezi přibližně 1,82 a 1,25 m.
- Serverová kontrola rychlosti a pohybu vůči statickému světu a ostatním postavám.
- Zásahové zóny pro hlavu, hruď, břicho a nohy, které odpovídají výšce a skrčení postavy.
- Přesná shoda herní kolizní geometrie klientské mapy a serveru. Zachovat rozvržení Godot kolizí, zejména vrstvy `1` svět, `2` postavy, `4` zem, `8` hráčská hranice a `16` zásahové zóny.

### 5.3 Střelba, výstroj a poškození

- Ověřit živou postavu, její aktuální zbraň, držení spouště, režim střelby, počet nábojů, povolenou kadenci a stav přebíjení.
- Počítat rozptyl, zpětný ráz, přesnost při pohybu a zastavení, časování dávek, tlumič, optiku a další mechaniky implementované ve zbraňových skriptech.
- Trasovat střely z polohy střelce a příslušného směru pomocí serverové fyziky. Vyhodnotit vzdálenost, překážky, průstřel, materiál, zásahovou oblast, vestu a přilbu. Model dovoluje omezený průstřel nejvýše dvěma překážkami podle průbojnosti.
- Zpracovávat nůž, výbušné granáty, oslepující granáty, kouř, odrazy granátů od prostředí, exploze, dosah a krytí obětí za překážkou.
- Přidělit poškození, vyřazení, skóre a ekonomické odměny. Zachovat pravidla přátelské palby a jednotlivých typů zbraní.
- Spravovat sloty, zásobníky, zásobu munice, nákup, změny zbraní, automatický a opakovaný nákup, odhození a sebrání předmětů. Kontrolovat kredity a nákupní zóny. Předměty, pozice a vlastnictví jsou součástí herní autority.
- Informovat klienty o výsledcích střelby, zabitích, munici a účincích granátů. Dořešit úplnou synchronizaci dynamických objektů především při příchodu do hry a po ztrátě paketů.

Přesné ceny, munice, identifikátory a parametry každé zbraně jsou v `native/data/equipment.json`. Pravidla a ekonomika jsou v `native/data/match.json`. Server musí tyto soubory skutečně použít jako zdroj, aby budoucí změna herního balancu změnila i autoritativní výsledek.

### 5.4 Bomb

Server řídí fáze čekání, přípravné fáze, boje, položené bomby, výsledku kola a výsledku zápasu. Logika je v `native/scripts/rules.gd` a `native/scripts/game.gd`.

| Parametr | Výchozí existující hodnota |
|---|---:|
| Příprava kola | 15 s |
| Boj před položením | 125 s |
| Nákup po začátku boje | 25 s |
| Počet výher pro vítězství v zápase | 7 |
| Čas do výbuchu od položení | 40 s, v UI lze nastavit 20–60 s |
| Položení | 3 s |
| Zneškodnění | 10 s, se sadou 5 s |
| Dosah pro zneškodnění | 2,4 m |
| Nákupní zóna | 13 m od týmových spawnů |
| Poloměr plantu A/B | 4,2 m |
| Počáteční / maximální kredity | 1 200 / 12 000 |
| Odměna za vyhrané kolo | 1 900 |
| Základ odměny za prohru | 1 350, s bonusem za opakované prohry |
| Odměna za zabití / splnění cíle | 250 / 450 |
| Výchozí přátelská palba | Vypnuto |
| Výsledková fáze kola / zápasu | 5 s / 10 s |

Server přiřadí jednu bombu útočníkovi, kontroluje držení, polohu, plant A/B, postup akce, dosah a relevantní podmínky pohybu a interakce. Bomba může ležet na zemi a být zvednuta. Po položení běží jeden serverový časovač a zůstává platný i po vyřazení celého útočného týmu. Vypršení času, zneškodnění a vyřazení týmů musí vyvolat právě jeden konzistentní výsledek. V případě souběhu času zneškodnění a výbuchu rozhodují pravidla serveru.

### 5.5 Domination

- Pět obsazovatelných stanovišť se specifickými pozicemi a poloměry z příslušné mapy.
- Každý živý člen týmu uvnitř stanoviště se počítá. Při rovnosti je postup zastavený. Při převaze jednoho hráče trvá neutralizace obsazené vlajky 6 sekund a obsazení neutrální 8 sekund. Rychlost se zvyšuje podle odmocniny početní převahy.
- Každá vlastněná vlajka získává 1 bod za celou sekundu. Výhru přinese 2 000 bodů nebo nepřetržité ovládání všech pěti vlajek po dobu 10 sekund.
- Respawn po smrti za 6 sekund, pouze do vlastní základny nebo vlastního platného stanoviště, se serverovou kontrolou vlastnictví, obsazenosti a bezpečného místa.
- Při nasazení přidělit týmovou výbavu, munici, vestu a zbraň. Domination má vlastní systém výbavy bez nákupní fáze.
- Synchronizovat vlastníky a průběh obsazování, počet hráčů, skóre, čas, vítěze a disponibilitu respawnu.

Zdroj pravidel tvoří `native/scripts/domination/control.gd`, `battle.gd` a mapové rozložení v příslušném `*_lanes.json`.

### 5.6 Záchrana rukojmích

- Server vytvoří dvě rukojmí na platných místech, spravuje jejich pozice, stav záchrany a ID doprovázející postavy.
- Obránce může zahájit doprovod v dosahu 2,2 m. Rukojmí sleduje doprovod pomocí navigační trasy a kontrol kolizí rychlostí až 3 m/s, s odstupem.
- Ztráta živého doprovodu uvolní rukojmí. Server určuje vstup do evakuační oblasti a připisuje odměnu. Záchrana všech přináší výhru obránců. Při vypršení bojového času rozhodnou pravidla ve prospěch útočníků.
- Klientům musí být průběžně synchronizovány polohy rukojmích, doprovod a výsledek záchrany.

### 5.7 Boti

Hra obsahuje tři úrovně obtížnosti, reakční dobu, přesnost, rychlost otáčení, skenování okolí, paměť pozice nebo zvuku, překážky, kouř, rozhodování o zbraních, přebíjení a navigaci. Boti mají úkoly specifické pro režim, včetně položení a zneškodnění bomby, doprovodu rukojmích a obsazování vlajek.

Server bude jediným místem, které tyto boty skutečně simuluje. Při startu zápasu bez lidí může podle nastavení vytvořit až 40 botů. Při příchodu klienta zredukuje počet botů a nikdy nesmí překročit 40 celkových aktérů v zápase 20 vs. 20. U každé mapy ověřit průchodnost navigace a funkčnost úkolů, protože plánování cest a fyzikální dotazy zatěžují CPU.

### 5.8 Týmová hlasová komunikace (nová ve zdrojích 0.2.10)

Implementace `native/scripts/voice_chat.gd` vytváří uzel `VoiceChat` jako potomka hlavního herního uzlu. Klient snímá mikrofon stiskem tlačítka pro týmový hlas, standardně V, a posílá 20ms zvukové bloky. Blok tvoří 320 vzorků se vzorkovací frekvencí 16 kHz a znaménkovým 16bitovým mono PCM, tedy 640 B na rámec a nominálně 50 rámců/s. Zvuk má vlastní nespolehlivý uspořádaný ENet kanál 1.

Server určí skutečného odesílatele z peer ID, zkontroluje délku a pořadí rámce a přepošle jej jen připojeným lidským členům stejného týmu. V existujícím kódu je omezení 55 rámců/s na odesílatele s krátkou špičkou 8 rámců. Při odpojení se odstraní přenosový stav daného hráče. Boti a protivníci hlas nedostávají.

**Nutná úprava při přechodu na dedikovaný server.** Dnešní `relay_frame()` používá `session_available()`, která vyžaduje místní lidskou postavu serveru. Po odstranění hostitelského hráče by proto hlasový relay odmítal rámce. Oddělit podmínku připravenosti serverového relaye od místní připravenosti mikrofonu a reproduktorů. Zachovat síťové RPC uzlu `VoiceChat`, jeho shodný NodePath a kontroly týmu. Server musí umožnit předávání zvukových dat i s Dummy audio ovladačem a bez audio zařízení. Audio záznamy se nemají ukládat bez samostatně stanoveného účelu a pravidel.

## 6. Síťový protokol a připojení

### 6.1 Stávající protokol

Godot používá vlastní síťový formát RPC. Server se musí vyvíjet společně s klientem a zachovat RPC deklarace, signatury, autoritu, stejné NodePath a kompatibilní serializaci hodnot Variant. Výchozí hlavní scéna má kořen `CityStrike` s připojeným skriptem `res://scripts/game.gd`. Server používající pouze obecné UDP nebo vlastní WebSocket protokol by se s existujícím klientem bez nové síťové implementace nedomluvil. [Godot multiplayer a RPC](https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html), [SceneMultiplayer API](https://docs.godotengine.org/en/stable/classes/class_scenemultiplayer.html)

Aktuální port je konstanta `PORT = 27832`. Host volá `ENetMultiplayerPeer.create_server(PORT, 2 * CityRules.MAX_TEAM - 1)`, tedy umožňuje 39 vzdálených klientů, protože sám obsadí čtyřicáté herní místo. Klient volá `create_client(adresa, PORT)`. Dedikovaná varianta bez lokální postavy musí tento limit upravit na 40 vzdálených klientů pro plný zápas. Pro menší počet hráčů je nutné vynucovat zvolenou velikost týmů i při plném obsazení lidmi.

**Dosavadní průběh připojení**

1. Klient vytvoří ENet spojení se serverem přes UDP 27832.
2. Server po připojení spustí `client_start(map_id, game_mode)`, případně klienta zařadí mezi čekající, pokud se mapa připravuje.
3. Klient načte vlastní arénu, ověří podporu režimu, připraví herní scénu a zavolá `client_ready(player_name)` na peer ID 1.
4. Host omezí název na 24 znaků, identitu odvodí z RPC odesílatele, přidělí tým a místo a odešle aktuální stav.
5. Herní klient odesílá vstupní příkazy v každém fyzikálním kroku. Server je zpracovává v simulaci a odesílá výsledky.

### 6.2 Existující RPC rozhraní

| RPC | Směr | Režim | Obsah |
|---|---|---|---|
| `client_start(id, mode)` | Server → klient | reliable | Aktivní mapa a režim |
| `client_ready(player_name)` | Klient → server | reliable | Klient načetl mapu |
| `deploy_remote(index)` | Klient → server | reliable | Žádost o nasazení v Domination |
| `send_input(command)` | Klient → server | unreliable_ordered | Průběžný pohyb, míření a ovládání |
| `remote_buy(id)` | Klient → server | reliable | Požadavek na nákup |
| `buy_result(message, snapshot)` | Server → konkrétní klient | reliable | Výsledek nákupu a aktuální stav hráče |
| `remote_killfeed(message)` | Server → klienti | reliable | Oznámení smrti |
| `remote_shot(id, origin, target, audible, visible_trace)` | Server → klienti | unreliable | Událost střelby |
| `knife_sound(origin, stab, hit)` | Server → klienti | unreliable | Událost útoku nožem |
| `remote_grenade(point, kind, duration)` | Server → klienti | unreliable | Efekt granátu |
| `remote_round_state(state)` | Server → klienti | unreliable_ordered | Fáze, čas, skóre, cíle, ID aktérů |
| `remote_actor_state(s)` | Server → klienti | unreliable_ordered | Stav konkrétního aktéra |
| `remote_equipment(id, inventory, ammunition)` | Server → klienti | unreliable_ordered | Inventář a munice konkrétního aktéra |
| `VoiceChat.submit_frame(sequence, packet)` | Klient → server | unreliable_ordered, kanál 1 | Hlasový PCM rámec (0.2.10) |
| `VoiceChat.deliver_frame(sender_id, sequence, packet)` | Server → spoluhráči | unreliable_ordered, kanál 1 | Hlasový PCM rámec potvrzeného odesílatele (0.2.10) |

Deklarace herních RPC jsou v `native/scripts/game.gd` a hlasových RPC v `native/scripts/voice_chat.gd`. Změny rozhraní musí být společné serveru i hernímu klientovi.

### 6.3 Význam přenášených dat

**Vstup hráče** obsahuje `yaw`, `pitch`, `move` typu `Vector2`, příznaky `jump`, `walk`, `crouch`, `fire`, `reload`, `use`, `drop`, `aim`, případně `sight`, `suppressor`, `fire_mode`, `inspect`, a požadavek `slot`. Server již kontroluje identitu odesílatele a živou postavu, konečnost vektoru pohybu a úhlů, normuje délku směru na nejvýše 1 a omezuje pitch na ±1,45 rad. Příkaz starší než 0,3 s se při simulaci nahradí prázdným vstupem.

**Stav aktéra** obsahuje jeho ID, tým, jméno, zda jde o bota, polohu, rychlost, úhly, živý stav, zdraví, brnění, kredity, zbraň, přebíjení, zabití, smrti, skrčení, sadu, přilbu, noční vidění, oslepení, stav zbraně a pózu operátora. Pro Domination se doplňuje doba do respawnu. Inventář a munice se synchronizují druhým RPC.

**Stav zápasu** obsahuje fázi, číslo kola, zbývající čas, skóre obou týmů, vítěze, důvod, stav nákupu, režim a příslušné cíle. Přenáší se seznam hráčských ID, údaje o bombě, postupu akce, sadách, rukojmích nebo vlajkách. Stávající implementace posílá klientům všechny aktéry v každém pravidelném snímku.

### 6.4 Další potřeby veřejného serveru

- Zavést explicitní identifikátor verze protokolu a kompatibility herních dat před přijetím hráče. Porovnat minimálně verzi hry, pravidla, výbavu, kolize map a příslušné RPC. Vysvětlit nekompatibilitu klientovi a bezpečně ukončit spojení.
- Udržovat čísla nebo časování simulačních kroků, správně řešit zpožděné a duplicitní vstupy a posloupnost stavů. Krátké akce, například výstřel, přepnutí zbraně, skok a nákup, musí fungovat i při občasné ztrátě dat.
- Připravit úplný výchozí stav zápasu pro nově připojeného hráče. Doplňovat a časově spravovat záznamy o odhozeném vybavení, granátech, aktivním kouři a dalších dynamických jevech. Současné periodické snímky řeší primárně hráče, výbavu a cíle. `remote_grenade` přenáší jednorázovou událost.
- Změřit chování stávajících 20Hz snímků při internetové latenci. Klient v aktuálním kódu nastavuje potvrzenou polohu přímo ze snapshotu. Pro plynulý vzdálený multiplayer navrhnout a ověřit interpolaci vzdálených hráčů, lokální predikci s korekcí autoritou a případnou omezenou kompenzaci latence při střelbě. Tyto mechanismy současný kontrolovaný kód nedokládá.
- Pravidelně přenášená soukromá data jiných hráčů a přesné pozice všech protivníků lze ze souvisejícího klientského síťového stavu získat. Pro veřejný kompetitivní provoz implementovat odesílání pouze potřebných dat, včetně viditelnosti protivníků a případných omezení diváků. Správnou prezentaci zvuku, radaru, střel, cílů a skóre ověřit společně s herními pravidly.
- Podle měření optimalizovat formát zpráv, oddělit provoz spolehlivých událostí od průběžného stavu a výbavu posílat při změně s možností úplné obnovy. Každá změna přenosu vyžaduje test souběhu, ztrát paketů a připojení do rozehrané hry.

## 7. Výkon a síťová kapacita

60 Hz znamená 16,67 ms na jeden simulační interval. V cílovém provozu musí server stíhat v reálném čase pravidla zápasu, vzdálené příkazy, fyziku, AI a síťové aktualizace. CPU náklady určují především počet aktivních aktérů, navigace botů, kolizní dotazy, střelba, granáty a serializace stavu. Zátěž různých map se může významně lišit.

| Metrika | Navržený cíl pro přijetí první verze |
|---|---|
| Simulační frekvence | 60 fyzikálních kroků/s při plné konfiguraci |
| Čas výpočtu kroku | p95 do 12 ms a p99 do 16,67 ms jako počáteční výkonnostní cíl |
| Přetížení | Bez dlouhodobého skluzu simulačního času proti reálnému času |
| Aktualizace sítě | 20Hz nominální snímky při běžné zátěži, skutečná frekvence se měří |
| CPU a RAM | Nejvýše přibližně 70–80 % rezervované kapacity v dlouhodobém běhu, jednotlivé vytížené jádro posoudit zvlášť |
| Latence pro blízké hráče | Preferovaná RTT 20–60 ms, ověřená funkce i při vyšší latenci |
| Stabilita | Bez pádu, chyb fyziky a trvalého růstu RAM v nejméně 8hodinovém testu |

Hodnoty výše jsou pracovní cíle, které se mají potvrdit na skutečném serveru a v reálných síťových podmínkách. Grafická FPS na Macu neměří serverový výkon.

### Síť a odchozí datový tok

Aktuální `send_snapshot()` posílá v každém intervalu přibližně jeden stav zápasu a dva RPC na každého aktéra všem připojeným klientům. Pro dedikovaný zápas s 20 aktéry, 20 vzdálenými klienty a frekvencí 20 Hz vychází 41 RPC na jednoho klienta v jednom snímku, celkem až **16 400 logických doručení RPC za sekundu**. ENet může doručení sdružovat do síťových datagramů. Samostatně vznikají další události a vstupní zprávy. Při 60Hz klientech může být vstupů přibližně 1 200/s.

Pracovní výpočet 20 klientů a 20 postav při 20 Hz (dřívější velikost zápasu). Pro 40 aktérů a 40 klientů je stejný model 81 RPC na klienta a snímek, až 64 800 doručení/s. Skutečné zatížení cílového PC je nutné změřit.

| Hypotetická souhrnná velikost stavu a výbavy jednoho aktéra | Hrubý odchozí tok pro stavy aktérů |
|---:|---:|
| 250 B | 16 Mbps |
| 500 B | 32 Mbps |
| 1 000 B | 64 Mbps |

Výpočet je `20 aktérů × 20 klientů × 20 snímků/s × velikost v B × 8`. Uvedené velikosti zpráv jsou pouze modelové scénáře. Skutečné velikosti v Godot Variant serializaci, úspory sdružování paketů, režie transportní vrstvy, další herní zprávy a špičky musí být změřeny. Proto je 1Gbps připojení vhodnou rezervou pro první plný test.

Hlasová komunikace aktuální verze 0.2.10 zvyšuje nároky. Jeden aktivní mluvčí odesílá při 640 B × 50 rámcích/s přibližně 0,256 Mbps čistého PCM. Server jej v plném týmu může přeposílat devíti spoluhráčům, tedy 2,304 Mbps odchozího PCM. Při jednom současném mluvčím v každém týmu vychází 4,608 Mbps směrem od serveru. Pokud současně mluví všech 20 lidí, teoretická nominální zátěž činí 5,12 Mbps příchozího a 46,08 Mbps odchozího PCM, až 9 000 logických hlasových doručení/s. Výpočty nezahrnují režii ENet/RPC ani případné krátké špičky. Hlas musí být součástí reálného plného zátěžového testu. Při kombinaci s hypotetickým herním tokem 64 Mbps může celkový užitečný odchozí tok překročit 100 Mbps.

U vzdáleného hostingu měřit reálně využívaný upload i celkový měsíční datový objem. Při více procesech provoz roste podle počtu instancí, hráčů, síťových aktualizací a struktury replikace. Počet zápasů na jednom stroji stanovíme až podle samostatného a souběžného benchmarku.

## 8. Zabezpečení a provoz přes internet

Aktuální LAN implementace už používá některé kontroly autority a mezí pohybu. V prohlédnutém kódu zatím nejsou doložené explicitní ověřování přístupu, verze protokolu, důsledné limity všech RPC, šifrovaná autentizace hráče, perzistentní identita nebo veřejná administrace serveru. Následující požadavky jsou součástí přípravy otevřeného internetového provozu. První vývojový zápas lze zkoušet v důvěryhodné lokální síti.

### Přístup a síť hostitele

- Každá instance má vlastní UDP port, první instance 27832/UDP. TCP na tomto portu není pro stávající ENet spojení potřeba. Na routeru při hostování za NAT přesměrovat příslušný UDP port na interní adresu serveru a povolit jej v hostitelském firewallu. Ověřit dostupnost i z jiné sítě. Pokud poskytovatel neposkytuje dosažitelnou veřejnou adresu, je pro veřejné připojení nutné vyřešit dostupnou autorizovanou síťovou cestu. [ENetMultiplayerPeer](https://docs.godotengine.org/en/stable/classes/class_enetmultiplayerpeer.html), [Godot multiplayer a UDP](https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html)
- Omezit správu serveru na důvěryhodné rozhraní nebo autentizovaný administrátorský kanál. Herní port nemá automaticky udělovat administrátorská oprávnění.
- Pro soukromý internetový server navrhnout kontrolu přístupu například podle pozvánky nebo bezpečně ověřeného přihlašovacího mechanismu. Tokeny, hesla a klíče držet mimo hráčské logy a veřejné konfigurace. Návrh ochrany komunikace a volbu autentizace ověřit před zveřejněním serveru.
- Spouštět hru pod vlastním neprivilegovaným systémovým účtem, omezit zapisovatelné adresáře, řídit práva a aktualizace hostitelského OS.

### Validace a odolnost herního procesu

- U všech RPC ověřovat odesílatele, fázi připojení, oprávnění, přesný typ a velikost vstupů, povolené hodnoty, číselné rozsahy, frekvenci a pořadí příkazů. Neplatný příkaz zamítnout bez pádu procesu nebo částečné změny herního stavu.
- Omezit rychlost požadavků na připojení, nákup, respawn a vstupní zprávy. Omezit délku front, dobu čekání na načtení, počet čekajících peerů a životnost nepotřebných záznamů.
- Testovat neplatné vstupy, například nečíselné a nekonečné hodnoty, neznámou zbraň, nepovolený slot, opakované nákupní příkazy a pokusy nasadit se na nepřátelské vlajce. Ověřit odolnost proti úpravě klienta, který se pokouší zasahovat mimo pravidla hry.
- Server sám musí zaručit konzistenci času, zbraní, munice, ekonomiky, poškození, skóre, fyziky a týmové příslušnosti. Tuto autoritu testovat proti upraveným klientům. Ochrana proti síťovému zahlcení na hranici poskytovatele a omezení informací přístupných klientovi vyžadují vlastní ověření.
- Nastavit restart procesu po pádu, rotaci logů a sledování zdraví procesu. Veřejný server otevírat až po ověření omezení vstupů, správy, kapacity, autentizace a chování při výpadku. [Bezpečnostní poznámky Godot multiplayer](https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html)

## 9. Serverová konfigurace, správa a nasazení

### 9.1 Navržený konfigurační soubor

Následující JSON je návrh rozhraní k implementaci. V CityStrike dosud není parser tohoto souboru. Existující `match.json` a `equipment.json` se nadále použijí pro herní pravidla a výbavu. Povolené změny z konfigurace musí být přesně vymezené a ověřené.

```json
{
  "server_name": "CityStrike CZ 01",
  "bind_ip": "0.0.0.0",
  "port": 27832,
  "map": "policka",
  "mode": "bomb",
  "team_size": 20,
  "fill_with_bots": true,
  "bot_difficulty": 1,
  "bomb_time_seconds": 40,
  "physics_hz": 60,
  "snapshot_hz": 20,
  "access_mode": "private",
  "log_level": "info"
}
```

`team_size` určuje kapacitu každého týmu, maximálně 20. `bot_difficulty` odpovídá hodnotám 0 lehká, 1 normální, 2 těžká. `access_mode` je návrh budoucího řízení přístupu, který musí mít skutečnou implementaci. Změnu `physics_hz` oproti 60 Hz lze umožnit až po ověření balistiky, kadence a všech časovačů. Ve výchozí verzi držet současnou hodnotu.

### 9.2 Spuštění a balíček pro druhé PC

1. Zkopírovat úplný odpovídající zdrojový projekt `native/` a potřebné mapové prostředky. Ověřit identifikaci zdrojové verze podle části 12. Připravit Godot a nástroje pro cílovou platformu. Na současném Macu jsou build skripty vázané na `/Volumes/CityStrikeBuild`, macOS a externí sandbox. Druhé PC potřebuje vlastní ověřené cesty.
2. Doplnit skutečný vstup dedikovaného serveru a exportní preset pro cílový OS. Serverový preset musí zachovat data, kolize, navigaci a všechny zdroje, které používá simulace. Odebírání materiálů, textur a zvukových souborů provádět podle závislostí a ověřit regresními testy.
3. Exportovat verzi serveru a odpovídající klientské sestavení. Uchovat binární soubor, PCK, konfiguraci, verzi protokolu, seznam map a kontrolní součty. Ověřit export na cílovém počítači bez editoru.
4. Po implementaci startovacího rozhraní bude možné použít například příkazy níže. Argumenty `--server` a `--config` musí nový kód nejprve skutečně obsloužit. Samotný dnešní projekt je neinterpretuje jako spuštění dedikovaného zápasu.

```sh
# Vývojová ukázka po implementaci serverového vstupu
godot --headless --path /cesta/CityStrike/native -- --server --config /cesta/server.json

# Ukázka spuštění budoucího linuxového exportu
./citystrike-server --headless -- --server --config ./server.json
```

Godot CLI podporuje spuštění v headless režimu a export pro zadaný preset. Přesná cesta ke spustitelnému souboru a označení presetu se musí přizpůsobit vytvořenému buildu. [Godot příkazová řádka](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html)

5. Na Linuxu připravit správu služby například prostřednictvím systemd, nastavit pracovní adresář, neprivilegovaného uživatele, automatický start, restart při neočekávaném konci a korektní ukončení. Na Windows připravit odpovídající spouštění a dohled procesu. Oddělit herní vydání, konfigurace, logy, dočasná data a předchozí vydání.
6. Na druhém PC otevřít potřebný UDP port a nejprve ověřit provoz v místní síti. V klientu CityStrike na Macu otevřít Hra po síti, vložit IP adresu druhého PC a použít Připojit. Pro jiný port než 27832 bude třeba rozšířit klientský vstup a volání `create_client()`.

### 9.3 Monitoring a administrace

Minimální provozní informace musí zahrnovat verzi a čas startu, mapu a režim, fázi zápasu, počet připojených/čekajících hráčů, počet botů, skóre, obsazenost týmů, počet odmítnutých spojení a validací, RTT, ztrátovost a datový tok, skutečný tickrate a dobu kroku, zatížení CPU a RAM a důvody neplánovaných restartů.

Administrátor potřebuje vidět stav serveru, bezpečně ukončit zápas či proces, restartovat zápas, vybrat mapu/režim a případně odpojit hráče. Tyto příkazy lze v první fázi řešit lokální konzolí nebo řízenou službou. Přístup z internetu musí mít samostatnou autentizaci a oprávnění.

Strukturovaný log má zachycovat start, stav připravenosti, připojení/odpojení, odmítnutí, zahájení a výsledky zápasů, výkonnostní statistiky, chyby a administrativní zásahy. Logy mají mít omezenou velikost a rotaci. Nemají obsahovat tajné přístupové údaje ani zbytečně podrobné osobní informace.

### 9.4 Data a případné další služby

Dosavadní herní skóre, kredity, inventář a příznaky zápasu jsou v paměti instance. Samotný zápas lze provozovat bez databáze. Pro budoucí uživatelské účty, trvalé statistiky, žebříčky, ban list, seznam serverů, matchmaking nebo správu více instancí bude třeba přidat specifikované služby a datové úložiště. Tyto funkce jsou další etapou veřejné infrastruktury, protože současný klient umožňuje přímé spojení zadáním adresy. Základní dedikovaný server musí především správně odehrát zápas.

## 10. Implementační plán pro vývojáře na druhém PC

| Etapa | Výsledek | Podmínka dokončení |
|---|---|---|
| 1 | Import stejného zdrojového projektu na druhé PC | Načtou se zdroje, mapy, pravidla a výbava se shodnými verzemi |
| 2 | Headless vstup serveru bez hostitelského hráče | Autonomní start, UDP port, stav připravenosti, bez GUI, monitoru či lokálního hráče |
| 3 | Dedikovaný server se současným klientem přes LAN | Připojení Mac klienta k druhému PC, kompatibilní RPC, správné přiřazení týmu |
| 4 | Plná funkční simulace všech režimů | 20 míst, boti, spolehlivé připojování a všechny cíle, pohyb i střelba |
| 5 | Serverový export a izolace prezentace | Ověřený samostatný balíček na cílovém OS, zachované kolize a pravidla |
| 6 | Internetový protokol a ochrana | Kompatibilita verzí, omezení vstupu, přístup, konzistence a připojení z jiné sítě |
| 7 | Zátěžové testy, síťová kvalita | Splnění výkonových cílů, měření špiček, testy latence/ztrát, případná optimalizace |
| 8 | Nasazení a převzetí | Automatický dohled procesu, logy, postup aktualizace a provozní dokumentace |

Při etapách 3–7 používat skutečný Mac klient CityStrike se stejnou verzí. Pro změnu RPC, kompatibility nebo herních dat udržovat synchronizované sestavení obou stran. Pokud bude nutná další úprava Mac klienta, předat odpovídající změny zdrojů zpět do hlavního projektu.

## 11. Testy a kritéria pro předání funkčního serveru

### 11.1 Existující důkazy a jejich rozsah

| Ověření | Uložený výsledek v projektu |
|---|---|
| LAN nákup a autoritativní kredity | `qa/native-final-024/pack/network-summary.log` zaznamenává úspěch hostitele i klienta, návratové kódy 0 |
| Bomb přes LAN | `qa/main-027/logs/lan-bomb-host.log` a `lan-bomb-client.log` potvrzují položení na serveru, časovač, postup zneškodnění a konečný výsledek |
| Domination přes LAN | `qa/main-027/logs/lan-domination-host.log` a `lan-domination-client.log` potvrzují tým, obsazení vlajky, skóre, odmítnutí neplatného nasazení a respawn |
| 20 oddělených aktérů, boti a spawnování na podporovaných kombinacích | `qa/loading-028/logs/check-ten_per_team.stdout` končí `TEN PER TEAM failures=0` |
| Balistika, nákup, výbava a síťový zásah | `qa/gunplay/README.md` eviduje headless testy a spojení dvou procesů na jednom Macu, včetně shody poškození a munice |

Tyto protokoly pocházejí z postupných starších nebo souvisejících vývojových sestavení. Dokládají existenci funkčních částí a regresních testů. Aktuální dedikovaný export 0.2.10 na druhém PC, plných 40 skutečných vzdálených klientů, hlasová komunikace bez hostitelského hráče, internetová latence, špičkový datový tok, RAM a dlouhodobý provoz zůstávají k ověření.

### 11.2 Již existující testovací skripty

Při přenosu projektu zachovat `native/tests/` a záznamy QA. Následující testy využít jako regresní základ.

| Skript pod `native/tests/` | Oblast |
|---|---|
| `smoke.gd`, `all_maps.gd`, `ten_per_team.gd`, `actor_clearance.gd` | Načtení arény, herní stav, počty aktérů, spawn a kolize |
| `gunplay.gd`, `shot_timing.gd`, `gunplay_lan.gd` | Střelba, kadence, poškození, síťový zásah a munice |
| `network.gd` | Připojení a nákup, autoritativní ekonomika |
| `bomb.gd`, `bomb_bots.gd`, `bomb_network.gd` | Pravidla bomby, boti a síť |
| `domination_rules.gd`, `domination_geometry.gd`, `domination_match.gd`, `domination_network.gd` | Pravidla vlajek, nasazení, geometrie a síť |
| `bot_perception.gd`, `bot_rescue.gd`, `bot_lan.gd` | Vnímání, cíle, doprovod rukojmích a síťoví boti |
| `navigation_debug.gd`, `litomysl_paths.gd`, `kvetnice_paths.gd` | Fyzika a průchodnost map |

Stávající síťové testy jsou psané pro lokálního hostitele a klienta, zpravidla s adresou `127.0.0.1`. Pro dedikovanou variantu doplnit testovací klienty, které se připojí k serveru na druhém PC. Musí skutečně používat stejný protokol a síťové příkazy jako běžný klient, například skriptované pohybové vstupy, nákupy, střelbu a respawn.

### 11.3 Povinné akceptační scénáře

| ID | Scénář | Požadovaný ověřený výsledek |
|---|---|---|
| A01 | Spuštění na cílovém PC bez monitoru a GPU renderingu | Proces se sám inicializuje, načte arénu, má funkční port a dokáže pokračovat i bez klientů |
| A02 | Připojení skutečného Mac klienta po LAN | Mapová scéna, tým, stav a ovládání jsou funkční a komunikují s dedikovaným hostem |
| A03 | Všech devět podporovaných kombinací map/režimů | Na každé se odehraje úplný zápas či reprezentativní průchod celým herním cyklem, včetně výsledku a dalšího kola/zápasu |
| A04 | 40 botů | Po fyzikálním startu 20 + 20 postav, bez kolizí ve spawn pozicích, s aktivní AI |
| A05 | 20 lidí + 20 botů | Boti uvolňují místa, klienti jsou vyváženě rozděleni, celkem nejvýše 40 aktérů |
| A06 | 40 současných vzdálených klientů | 20 + 20 skutečných lidí nebo testovacích klientů, žádná lokální hostitelská postava. Další hráč je korektně odmítnut |
| A07 | Základní pohyb a střelba | Shoda zásahů, HP, vesty, munice, pohybu, odměn a skóre na serveru i klientovi |
| A08 | Kola a cíle | Bomb A/B, odhození, výbuch, defuse, respawn a vlastnictví vlajek, záchrana rukojmích |
| A09 | Pozdní příchod a opětovné připojení | Konzistentní stav ostatních aktérů, výbavy a rozpracovaných cílů, žádné zablokované sloty či zdvojení |
| A10 | Odpojení hráče při položení/defuse, respawnu nebo eskortě | Korektní úklid, zachování platného stavu zápasu, správná náhrada botem podle pravidel |
| A11 | Rozdílná verze klienta | Odmítnutí před zařazením do zápasu, čitelný důvod, žádná částečně založená postava |
| A12 | Neplatné a přetěžující požadavky | Žádný pád, neplatný nákup, neoprávněný respawn, teleport, záporná munice nebo ovlivnění cizí postavy |
| A13 | Síť 40–100 ms RTT, jitter a řízená ztráta 1–3 % paketů | Přijatelná plynulost, ovládání a potvrzená herní autorita, bez trvalé desynchronizace. Změřit i chování při vyšších ztrátách |
| A14 | Přístup z jiné než lokální sítě | Skutečný klient se spojí s veřejně dosažitelným serverem přes potřebný UDP port a odehraje zápas |
| A15 | 8 h provozu s opakovanými zápasy | Bez neočekávaného pádu, průběžných chyb a trvalého růstu paměti, stabilní CPU a tickrate |
| A16 | Nucený pád při provozním testu a následný restart | Služba obnoví dostupnost, verzi a platnou konfiguraci. Stav nového zápasu je konzistentní |
| A17 | Dvě současné instance, pokud mají být nabízené | Oddělené porty, konfigurace a herní stavy, změřená společná kapacita |
| A18 | Týmový hlas v headless instanci | Funguje mezi lidmi stejného týmu i bez lokálního hostitelského hráče. Protivník ani bot data nedostane. Změřit latenci, úklid při odpojení, odmítnutí neplatných rámců, omezení frekvence a výkon při souběžném hovoru |

Plný výkonový test provést zvlášť s 20 boty kvůli zatížení AI a 20 síťovými klienty kvůli datovému toku. Boty samotnými nelze prokázat požadavky na síť dvaceti klientů. Test výpadku, latence, ztrátovosti a nedůvěryhodných požadavků provádět v izolovaném testovacím prostředí.

### 11.4 Podmínky převzetí výsledku

- Spustitelný serverový export pro konkrétní cílový počítač, konfigurační soubor a postup startu včetně požadovaného UDP portu.
- Zdrojové úpravy klienta a serveru včetně exportního presetu a verze protokolu, aby bylo možné server znovu sestavit a aktualizovat.
- Odpovídající funkční klient CityStrike na Macu se skutečně ověřeným připojením.
- Záznam úspěšného průchodu herních scénářů, výsledky testů plné kapacity a síťového chování, logy skutečného cílového procesu.
- Výkonový report s typem CPU, architekturou, OS, RAM, verzí buildu, mapou, režimem, počtem botů/klientů, CPU, RSS, reálnou dobou běhu, p50/p95/p99 simulačního kroku, tickrate, RTT, přenesenými daty a počtem chyb.
- Pro internetové vydání také ověřená konfigurace přístupu, firewallu, automatického dohledu procesu, aktualizací, logování a správy.

## 12. Zdrojové soubory a podklady k předání

Pro vývoj použít úplnou složku `CityStrike/native/` z odpovídající verze. Obsahuje editovatelný Godot projekt i potřebné herní zdroje. Při kontrole byl v `native/dist/release.json` a v Info.plist archivu `native/dist/CityStrike-macOS-ARM64.zip` uveden vydaný Mac klient 0.2.9. Pro server s novou hlasovou komunikací 0.2.10 je potřeba odpovídající klient z nových zdrojů. Původní mapová data, generátory a renderové nástroje jsou užitečné při tvorbě dalších verzí, runtime serveru musí mít především konzistentní připravené herní prostředky.

| Cesta relativně ke kořeni CityStrike | Význam |
|---|---|
| `native/project.godot` | Identita projektu, hlavní scéna, fyzika a engine |
| `native/scenes/main.tscn` | Kořen aplikace, NodePath RPC |
| `native/export_presets.cfg` | Dosavadní macOS export, k doplnění serverový preset |
| `native/scripts/game.gd` | Hlavní autorita, ENet, RPC, připojení, ekonomika, střelba a cíle |
| `native/scripts/actor.gd` | Pohyb, zásobníky, zdravotní stav a snapshot postavy |
| `native/scripts/rules.gd` | Stavy kola, skóre, vítězství a časování |
| `native/scripts/arena.gd`, `native/scripts/map_assets.gd` | Stavba arény, kolize, navigace a načítání prostředků |
| `native/scripts/bot_brain.gd` | AI botů |
| `native/scripts/voice_chat.gd` | Přenos týmového hlasu, kontrola odesílatele, příslušnosti k týmu a frekvence rámců |
| `native/scripts/domination/` | Pravidla, rozmístění, spawn a logika Domination |
| `native/weapons/` | Balistika, ovládání, zásahové zóny, zbraňové prostředky a animace |
| `native/operators/` | Definice a zdroje operátorů, pohyb a animace |
| `native/data/match.json`, `native/data/equipment.json` | Autoritativní parametry zápasu a vybavení |
| `native/data/policka_lanes.json`, `litomysl_lanes.json`, `kvetnice_lanes.json` (stejný adresář) | Navigace, pozice a herní data městských map |
| `native/maps/policka_collision.glb`, `native/maps/policka_visual.gd`, `native/maps/prepared/` | Městská geometrie, připravené scény a části nutné pro kolize |
| `native/maps/litomysl/`, `native/maps/kvetnice/` | Mapové prostředky včetně kolizí |
| `native/assets/`, `native/scripts/hud.gd`, `settings.gd`, `settings_menu.gd` (stejný adresář skriptů) | Stávající klientská prezentace a nastavení, vazby k oddělení |
| `native/tools/` | Dosavadní importní, bake a macOS build nástroje |
| `native/tests/`, `qa/` | Regresní testy a existující důkazy |
| `engine/rust48/` | Samostatná klientská větev optimalizací Rust/Metal, nutná při reprodukci příslušného Mac klienta |
| `native/README.md` | Popis hry, herních režimů, ovládání a dosavadních testů |

### Identifikace kontrolovaných zdrojů

Kontrolní součty SHA-256 pomáhají ověřit, zda druhé PC dostalo stejný výchozí kód. Jde o součty vybraných zdrojových souborů během přípravy dokumentu. Úplný serverový a klientský release by měl mít vlastní manifest všech relevantních souborů a identifikátor verze protokolu.

```text
ca6e7fdc9bccc92b7d4633abcef0e6a337146b25182600c40777681479c0f55b  native/project.godot
c3ed996c669b7bb6495f60ce112b0465d48fc950a45a26904a01e9ef7909ebfd  native/scripts/game.gd
2ff675d41266767506aa6d3b08413fc78d564f8ffa7a5124e570f6f90a29a5bf  native/scripts/actor.gd
aff64edb39f109f20c3b46e0b0f2af3d856b0273ea9cd8356cfd37af22d37e05  native/data/match.json
4e80892b584f40b072e9d0303aba26fab30df8806d67082f21262b74c2c73ba5  native/data/equipment.json
ce437cca4c35d5e834531c043580e9d721ee38ca90aca8490a4d0d4a0f05a7ea  native/scripts/rules.gd
6f5b8305dbd6fab8df369e8ebeaf323cddeea57eaff17ded4404443fc3a389cd  native/scripts/domination/control.gd
545e6fc98ad21af5e0cc699d985e84e8979eead2abfdf86f636344382295581e  native/scripts/voice_chat.gd
```

## 13. První úkol pro druhý počítač

Převzít aktuální zdrojový projekt CityStrike 0.2.11, připravit Godot pro operační systém druhého PC a vytvořit v témže projektu dedikovaný headless server. První milník je jeden funkční zápas 20 vs. 20 v District Lab nebo na Poličce, přímé spojení z kompatibilního Mac klienta na adresu druhého PC přes UDP 27832 a autoritativní pohyb, střelba, nákup, pravidla kola a boti. Současně připravit plných 40 vzdálených míst bez hostitelské postavy, včetně týmového hlasového relaye. Po tomto milníku pokračovat podle implementačního plánu a akceptačních scénářů, aby výsledný server mohl obsloužit všechny mapy a režimy a následně bezpečně fungovat přes internet.
