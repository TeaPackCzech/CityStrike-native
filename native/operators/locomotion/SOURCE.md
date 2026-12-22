# Animace operátorů

Quaternius, Universal Animation Library, Standard 1.0. Zdrojové klipy jsou pod licencí CC0 1.0. [Stránka autora](https://quaternius.com/packs/universalanimationlibrary.html) · [Stažení vydání Standard](https://store.godotengine.org/asset/quaternius/universal-animation-library/) · [Licence z archivu](LICENSE.txt)

Soubor `universal.res` obsahuje chůzi, klus a sprint převedené na kostru operátora. Z klipu `Fixing_Kneeling` používá začátek pro sestup na koleno a závěrečné vstávání pro návrat do stoje. Skok používá klipy `Jump_Start`, `Jump_Loop` a `Jump_Land`. Pohyb pánve, hrudníku a chodidel i směr kolen vycházejí ze zdrojových animací. Herní úchop zbraně se dopočítává v živé póze.

Převod používá soubor `AnimationLibrary_Godot_Standard.glb` s SHA-256 `1b7bf67866360665426bb99e4c71bd619f19b408453c24e30f0c3071601eee5c`. Z kořene projektu jej lze zopakovat příkazem:

```sh
native/tools/run_godot.sh --headless --script "$PWD/characters/source/import_locomotion.gd" -- "/path/to/AnimationLibrary_Godot_Standard.glb"
```
