# CityStrike – nativní Godot projekt

Zdrojový projekt CityStrike pro vývoj herního serveru na druhém PC. Obsahuje projekt Godot 4.8, herní logiku, mapy, kolize, navigaci, zbraně, operátory a testy.

## Převzetí projektu

Na druhém PC mít Git a Git LFS a spustit následující příkazy. Repozitář je veřejný.

```sh
git lfs install
git clone https://github.com/TeaPackCzech/CityStrike-native.git
cd CityStrike-native
git lfs pull
```

Pak otevřít `native/project.godot` v odpovídajícím Godotu. Technické zadání serveru je v [CITYSTRIKE-SERVER-REPORT.md](CITYSTRIKE-SERVER-REPORT.md). Nativní zdroje jsou ve verzi 0.2.11. Technický report vychází z předchozí verze 0.2.10. První sestavení pro dedikovaný server je součástí vývojového zadání.

Tři velké GLB modely jsou v Git LFS. Pro práci s kompletním projektem používat klon s Git LFS. Generovaná `.godot/` a archivní macOS exporty `dist/` se do repozitáře neukládají. Příprava a export hry na druhém PC mají používat prostředí odpovídající jeho operačnímu systému. Stávající skripty v `native/tools/` pro macOS využívají specifické lokální cesty. Odkazy reportu na `qa/` se vztahují k původnímu pracovnímu projektu.

## Aktualizace pro server — 20 vs. 20

Aktuální klient i hostitel používají nejvýše 20 hráčů na tým (CityRules.MAX_TEAM), tedy 40 aktérů celkem. Společný LAN host umožňuje 39 vzdálených klientů a jednu lokální postavu. Dedikovaný server bez lokálního hráče musí při vytvoření ENet peeru použít kapacitu 40 a konfiguraci team_size 20.

Domination používá tři loadouty, 5 000 výchozích kreditů, klasické ceny granátů a kevlaru a maximum dvou granátů. Nové zdrojové soubory player_profile.gd, player_markers.gd, tactical_audio.gd a zvukové WAV soubory v native/weapons/audio/tactical/ jsou součástí tohoto vydání. Po stažení změn přes git pull a git lfs pull spusť před startem nebo exportem serveru import prostředků v Godotu 4.8 (godot --headless --path native --editor --import --quit), aby se na cílovém PC připravily i nové zvukové soubory.

Server má převzít aktuální CityGame, CityActor a domination/battle.gd včetně autoritativního nákupu a respawnu. remote_shot má pět argumentů, remote_actor_audio přenáší taktické zvukové události a profil se přenáší přes stávající spolehlivý remote_buy s prefixem profile:. Snapshot serveru oznamuje tactical_audio a profile_loadouts. Po aktualizaci serveru použít shodnou verzi herní logiky na hostu i klientech.

## Aktualizace 26. 12. 2026 — CityStrike 0.2.11

Zdrojový projekt odpovídá aktuálnímu hratelnému vydání pro Mac. Zahrnuje nové taktické zvuky, dynamiku a výzbroj botů, opravu životnosti dýmu, směrovou signalizaci zásahu, pád a killcam, upravený respawn Domination a výběr týmu a operátora při připojení.

Na serveru je nutné převzít společné skripty včetně `scripts/game.gd`, `scripts/actor.gd`, `scripts/death_replay.gd`, `scripts/bot_utility.gd`, `scripts/domination/` a zvukové banky. Při výběru identity používá klient `client_ready` s prefixem `citystrike_join_identity_v1:` a hostitel odpovídá přes `buy_result` zprávami `join_options_v1` a `join_accepted_v1`. Hostitel předává záznam smrti přes `death_replay_v1` a v pravidelném stavu oznamuje `death_replay`, `tactical_audio` a `profile_loadouts`. Zachovej aktuální RPC a validační logiku.

Po `git pull` a `git lfs pull` proveď nový import Godotu 4.8 (`godot --headless --path native --editor --import --quit`). Dedikovaný server na cílovém PC je samostatný výstup jeho vývojového projektu; tento update poskytuje synchronizované společné zdroje pro jeho sestavení.

Operátoři V3 používají 54kostrovou kostru, detailní FPS ruce `operators/fp_hands.glb`, aktualizované čtyři světové modely a M4A1. Při aktualizaci serveru přebírej společné skripty `operators/motion.gd`, `operators/operator.gd`, `scripts/map_assets.gd` a `scripts/game.gd` společně s modely a importními metadaty. Nové zdroje jsou součástí tohoto repozitáře.

## MetalFX Temporal a optimalizace V3

Klient nyní nabízí MetalFX Temporal, zachovává uloženou volbu MSAA pro ostatní metody a při Temporal automaticky používá efektivní MSAA vypnuté. Mac spouštěč dovoluje pouze kompilátorové dočasné adresáře MPSGraph a ANE `NSIRD_CityStrike_*` v systémovém temp adresáři účtu. Vzdálené operátory mimo kameru aktualizuje vizuální řešení kostry periodicky. Herní fyzika, AI, aktuální lokální pohled, síťové zprávy a vynucené pózy při výstřelu jsou zachované. Funkčnost Temporal byla ověřena na Macu v zápase Polička 20v20. Stabilních 60 FPS v tomto profilu dosud naměřeno nebylo.
