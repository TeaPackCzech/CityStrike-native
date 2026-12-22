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
