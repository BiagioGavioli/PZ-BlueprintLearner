# BlueprintLearner (Build 41 & Build 42 — Singleplayer & Multiplayer)

[English](#english) | [Italiano](#italiano)

---

<a id="english"></a>

## English

**BlueprintLearner** is a complete mod for **Project Zomboid** (natively compatible with both **Build 41** and **Build 42**, in **Singleplayer**, **Co-op Host**, and **Dedicated Multiplayer Servers**) that lets players **inspect and study any wall, floor, fence, sign, or decoration in the game world** — including custom tilesets from modded maps — automatically deducing skill and material requirements in a 100% data-driven way so you can build them freely or transcribe them onto paper to trade with other survivors.

---

### Main Features

1. **Universal Data-Driven Sprite Analysis (`BlueprintLearner.analyzeSprite`):**
   - Zero hardcoded map lists: dynamically inspects `getSprite(spriteName)` and `PropertyContainer` (`sprite:getProperties()`), working seamlessly across all vanilla assets and any modded map or tileset.
   - **4 Automatic Categories:**
     - **Walls (`Walls`):** solid wood, drywall/plaster, brick, stone, concrete, metal sheet walls, and corner pillars.
     - **Floors (`Floors`):** hardwood, tiles, concrete, stone, and industrial/metal floors.
     - **Fences (`Fences`):** hoppable low fences (`Hoppable`), railings, guardrails, and high wood, wrought-iron, or chainlink fences.
     - **Signs & Decor (`SignsAndDecor`):** shop signs (including wall-mounted `AttachedAnimSprite` overlays), neon/illuminated signs, posters, paintings, rugs, statues, and decorative props.
2. **Automatic Orientation Pairing (`North` / `West`):**
   - Automatically inspects neighboring tilesheet indices (`idx - 1`, `idx + 1`, and `NW` corners) to pair `West` and `North` variants of the same object, enabling **free rotation with the `R` key** during placement with green/red ghost previews.
3. **Automatic Skill & Material Deduction (Build 41 + Build 42):**
   - **Wood / Drywall:** `Carpentry (Woodwork)` Lv. 3–5, `Base.Plank`, `Base.Nails` (+ `Base.PlasterPowder` if plastered/painted).
   - **Brick / Stone / Concrete:** `Masonry` Lv. 3–5 on **Build 42**, with automatic fallback to `Carpentry (Woodwork)` Lv. 7 on **Build 41**, using `Base.ClayBrick` / `Base.Brick` / `Base.Stone`, `Base.ConcretePowder`, and `Base.Plank`.
   - **Metal / Chainlink / Metal Signs:** `Metalworking (MetalWelding)` Lv. 3–5, `Base.SheetMetal` / `Base.SmallSheetMetal`, `Base.MetalPipe` / `Base.MetalBar`, `Base.Screws`, and `Base.BlowTorch` charge consumption.
   - **Illuminated / Electronic Signs:** adds `Electrical (Electricity)` Lv. 2–3 + `Base.ElectronicsScrap`, `Base.ElectricWire`, and `Base.LightBulb`.
4. **Full Multiplayer Synchronization & Server Persistence:**
   - Learned schemas are stored in `player:getModData().BlueprintLearner_Known` and synced via `player:transmitModData()`.
   - Structures are placed using `ISBuildingObject` (`ISLearnedStructure`) with `transmitCompleteItemToServer()` for instant visibility across all connected clients and permanent persistence in the server map across restarts.
   - **Blueprint Trading on Paper:** transcribe any learned schema onto `1x Sheet of Paper` (`Blueprint: [Structure Name]`) and give it to teammates on the server, who can right-click it in their inventory to learn it.
   - **Server-Side Anti-Cheat & Safehouse Protection:** validates allowed sprites, maximum build distance, Safehouse ownership, and player skill levels on the server, automatically rolling back tampered objects and writing admin audit logs to `Zomboid/Logs/`.

---

### Complete File Structure

```text
BlueprintLearner/
├── mod.info                                            # Mod manifest for Build 41
├── README.md                                           # SP & MP Documentation (EN / IT)
├── media/
│   ├── sandbox-options.txt                             # Configurable Sandbox Options (B41)
│   └── lua/
│       ├── shared/
│       │   ├── BlueprintLearner_Shared.lua             # Sprite analyzer, skills & materials engine
│       │   └── Translate/
│       │       ├── EN/ (Sandbox_EN.txt, UI_EN.txt)
│       │       └── IT/ (Sandbox_IT.txt, UI_IT.txt)
│       ├── client/
│       │   ├── BlueprintLearner_Client.lua             # World/inventory context menus & tooltips
│       │   ├── ISBlueprintCatalogWindow.lua            # Searchable full Admin/SP catalog window
│       │   ├── ISBlueprintStudyAction.lua              # TimedAction for study, read & transcribe
│       │   └── ISLearnedStructure.lua                  # SP/MP synchronized ISBuildingObject
│       └── server/
│           └── BlueprintLearner_Server.lua             # Server-side anti-cheat & audit logging
└── 42/
    ├── mod.info                                        # Native Build 42 manifest (versionMin=42.0.0)
    └── media/
        ├── sandbox-options.txt                         # Configurable Sandbox Options (B42)
        └── lua/
            ├── shared/
            │   ├── BlueprintLearner_Shared.lua
            │   └── Translate/
            │       ├── EN/ (Sandbox_EN.txt, UI_EN.txt)
            │       └── IT/ (Sandbox_IT.txt, UI_IT.txt)
            ├── client/
            │   ├── BlueprintLearner_Client.lua
            │   ├── ISBlueprintCatalogWindow.lua
            │   ├── ISBlueprintStudyAction.lua
            │   └── ISLearnedStructure.lua
            └── server/
                └── BlueprintLearner_Server.lua
```

---

### Singleplayer Installation (Build 41 & Build 42)

1. Open your Project Zomboid user mods folder:
   - **Windows:** press `Win + R`, type `%UserProfile%\Zomboid\mods\`, and press **Enter** (e.g., `C:\Users\<YourUsername>\Zomboid\mods\`).
   - **Linux / SteamOS / macOS:** `~/Zomboid/mods/`
2. Copy the **`BlueprintLearner`** folder into `Zomboid/mods/` so the path looks like:
   ```text
   Zomboid/mods/BlueprintLearner/mod.info
   Zomboid/mods/BlueprintLearner/42/mod.info
   Zomboid/mods/BlueprintLearner/media/lua/...
   Zomboid/mods/BlueprintLearner/42/media/lua/...
   ```
3. Launch Project Zomboid, open the **Mods** menu, and enable **Blueprint Learner** (`id=BlueprintLearner`).
   - To enable it on an existing save: *Load -> select your save -> More... -> Choose Mods -> enable Blueprint Learner*.

---

### Dedicated Multiplayer Server / Co-op Host Installation

#### 1. Co-op Host (Hosting from the Client)
1. Install the `BlueprintLearner` folder in `%UserProfile%\Zomboid\mods\BlueprintLearner`.
2. In **Host -> Manage Settings -> Mods**, add **`BlueprintLearner`** to the active mods list.
3. Under **Sandbox Options -> Blueprint Learner**, customize the server settings as desired.

#### 2. Dedicated Server (Linux / Windows)
1. Copy the `BlueprintLearner` folder into the dedicated server's `Zomboid/mods/` directory (or subscribe/publish via Workshop).
2. Open your server configuration file `Zomboid/Server/<ServerName>.ini` and add **`BlueprintLearner`** to the `Mods=` line:
   ```ini
   Mods=BlueprintLearner
   ```
   *(If other mods are already listed, separate them with a semicolon `;`, e.g. `Mods=ModA;ModB;BlueprintLearner`).*
3. *(Optional)* Configure Sandbox variables in `Zomboid/Server/<ServerName>_SandboxVars.lua`:
   ```lua
   BlueprintLearner = {
       RequirePaperAndPen = true,
       MaterialMultiplier = 1.0,
       AllowTradingBlueprints = true,
       AdminKnowAllRecipes = false,
       AdminNoMaterialsRequired = false,
       AdminIgnoreSkillRequirement = false,
   },
   ```
4. Restart the dedicated server. All study, trade, and construction events are logged with the `[BlueprintLearner]` prefix in the server console and in `Zomboid/Logs/*_BlueprintLearner.txt`.

---

### Configurable Sandbox Options

| Option | Type | Default | Description |
|--------|------|:-------:|-------------|
| `BlueprintLearner.RequirePaperAndPen` | Boolean | `true` | Requires at least one sheet of paper/notebook (`SheetPaper2`, `Notebook`, `Journal`) and a pen/pencil in inventory to study world structures. |
| `BlueprintLearner.MaterialMultiplier` | Double (`0.1` – `5.0`) | `1.0` | Global multiplier applied to material quantities required to build learned structures. |
| `BlueprintLearner.AllowTradingBlueprints` | Boolean | `true` | Allows transcribing learned blueprints onto `Base.SheetPaper2` to trade with other players. |
| `BlueprintLearner.AdminKnowAllRecipes` | Boolean | `false` | *(SP / MP Admins & Moderators only)* Unlocks the searchable catalog of all schemas (including unstudied ones) and adds **"Build Instant Copy"** to world right-click menus without altering `BlueprintLearner_Known`. |
| `BlueprintLearner.AdminNoMaterialsRequired` | Boolean | `false` | *(SP / MP Admins & Moderators only)* Bypasses all material checks and skips consuming items during placement (even with an empty inventory), while keeping `transmitCompleteItemToServer()` sync intact. |
| `BlueprintLearner.AdminIgnoreSkillRequirement` | Boolean | `false` | *(SP / MP Admins & Moderators only)* Ignores minimum Carpentry, Metalworking, Masonry, and Electrical levels on both client UI and server-side validation. |

---

### How to Use In-Game

1. **Study a structure:** keep paper/notebook and a pen/pencil in your inventory (or equipped backpack), **right-click** any wall, floor, fence, or sign in the world, and choose **`Study Blueprint: [Structure Name]`**.
2. **Build a learned structure:** **right-click** the ground, open **`Learned Blueprints`**, pick a category (*Walls*, *Floors*, *Fences*, *Signs & Decor*), and select your blueprint. Press **`R`** to rotate between North and West and click to build!
3. **Trade a blueprint in Multiplayer:** open **`Learned Blueprints -> Transcribe Blueprint to Paper`** (consumes `1x Sheet of Paper`). Hand the resulting `Blueprint: [Structure Name]` item to another player, who can right-click it in their inventory and choose **`Learn Blueprint from Paper`**!

---

<a id="italiano"></a>

## Italiano

**BlueprintLearner** è una mod completa per **Project Zomboid** (compatibile nativamente sia con **Build 41** sia con **Build 42**, in **Singleplayer**, **Co-op Host** e **Server Dedicati Multiplayer**) che permette ai giocatori di **esaminare e studiare qualsiasi muro, pavimento, recinzione, insegna o decorazione presente nel mondo di gioco** — inclusi tutti i tileset personalizzati delle mappe moddate — deducendone in modo 100% data-driven i requisiti di skill e materiali per poi costruirli liberamente o trascriverli su carta per scambiarli con altri sopravvissuti.

---

### Caratteristiche Principali

1. **Analisi Data-Driven Universale (`BlueprintLearner.analyzeSprite`):**
   - Zero hardcoding di singole mappe: ispeziona dinamicamente `getSprite(spriteName)` e `PropertyContainer` (`sprite:getProperties()`), funzionando automaticamente con tutti gli asset vanilla e con qualsiasi mappa o tileset moddato.
   - **4 Categorie Automatiche:**
     - **Muri (`Walls`):** muri pieni in legno, cartongesso/intonaco, mattoni, pietra, cemento, lamiera e colonne.
     - **Pavimenti (`Floors`):** parquet, piastrelle, cemento, pietra, pavimenti industriali/metallici.
     - **Recinzioni (`Fences`):** staccionate basse scavalcabili (`Hoppable`), ringhiere, parapetti e recinzioni alte in legno, ferro battuto o rete metallica.
     - **Insegne & Decorazioni (`SignsAndDecor`):** insegne di negozi (anche applicate ai muri come `AttachedAnimSprite`), insegne luminose/neon, poster, quadri, tappeti, statue e arredi decorativi.
2. **Rilevamento Automatico Coppia Orientamento (`Nord` / `Ovest`):**
   - Analizza automaticamente gli sprite adiacenti nel tilesheet (`idx - 1`, `idx + 1` e angoli `NW`) per accoppiare le varianti `West` e `North` dello stesso elemento, permettendo la **rotazione libera col tasto `R`** durante il piazzamento con anteprima fantasma verde/rossa.
3. **Deduzione Automatica Skill & Materiali (Build 41 + Build 42):**
   - **Legno / Cartongesso:** `Carpenteria (Woodwork)` liv. 3–5, `Base.Plank`, `Base.Nails` (+ `Base.PlasterPowder` se intonacato/dipinto).
   - **Mattoni / Pietra / Cemento:** `Muratura (Masonry)` liv. 3–5 su **Build 42**, con fallback automatico a `Carpenteria (Woodwork)` liv. 7 su **Build 41**, utilizzando `Base.ClayBrick` / `Base.Brick` / `Base.Stone`, `Base.ConcretePowder` e `Base.Plank`.
   - **Metallo / Reti / Insegne Metalliche:** `Lavorazione Metalli (MetalWelding)` liv. 3–5, `Base.SheetMetal` / `Base.SmallSheetMetal`, `Base.MetalPipe` / `Base.MetalBar`, `Base.Screws` e consumo cariche di `Base.BlowTorch`.
   - **Insegne Luminose / Elettroniche:** aggiunge `Elettricità (Electricity)` liv. 2–3 + `Base.ElectronicsScrap`, `Base.ElectricWire` e `Base.LightBulb`.
4. **Sincronizzazione Multiplayer Completa & Persistenza Server:**
   - Salvataggio degli schemi imparati in `player:getModData().BlueprintLearner_Known` sincronizzato tramite `player:transmitModData()`.
   - Piazzamento tramite `ISBuildingObject` (`ISLearnedStructure`) con `transmitCompleteItemToServer()` per visibilità istantanea a tutti i giocatori connessi e salvataggio permanente nella mappa del server anche dopo il riavvio.
   - **Scambio Progetti su Carta:** trascrivi qualsiasi schema imparato su `1x Foglio di carta` (`Progetto: [Nome Struttura]`) e passalo ai compagni di squadra sul server, che potranno impararlo cliccandoci sopra col tasto destro nell'inventario!
   - **Anti-Cheat & Protezione Safehouse Server-Side:** verifica lato server su sprite ammessi, distanza massima, protezione Safehouse altrui e livelli skill, con rollback automatico in caso di pacchetti manomessi e log amministrativi in `Zomboid/Logs/`.

---

### Struttura Completa dei File

```text
BlueprintLearner/
├── mod.info                                            # Manifesto mod per Build 41
├── README.md                                           # Documentazione SP & MP (EN / IT)
├── media/
│   ├── sandbox-options.txt                             # Opzioni Sandbox configurabili (B41)
│   └── lua/
│       ├── shared/
│       │   ├── BlueprintLearner_Shared.lua             # Motore analisi sprite, skill e materiali
│       │   └── Translate/
│       │       ├── EN/ (Sandbox_EN.txt, UI_EN.txt)
│       │       └── IT/ (Sandbox_IT.txt, UI_IT.txt)
│       ├── client/
│       │   ├── BlueprintLearner_Client.lua             # Menu contestuali mondo/inventario & tooltip
│       │   ├── ISBlueprintCatalogWindow.lua            # Catalogo completo ricercabile Admin/SP
│       │   ├── ISBlueprintStudyAction.lua              # TimedAction studio, lettura e trascrizione
│       │   └── ISLearnedStructure.lua                  # ISBuildingObject sincronizzato SP/MP
│       └── server/
│           └── BlueprintLearner_Server.lua             # Validazione anti-cheat & audit log server
└── 42/
    ├── mod.info                                        # Manifesto nativo Build 42 (versionMin=42.0.0)
    └── media/
        ├── sandbox-options.txt                         # Opzioni Sandbox configurabili (B42)
        └── lua/
            ├── shared/
            │   ├── BlueprintLearner_Shared.lua
            │   └── Translate/
            │       ├── EN/ (Sandbox_EN.txt, UI_EN.txt)
            │       └── IT/ (Sandbox_IT.txt, UI_IT.txt)
            ├── client/
            │   ├── BlueprintLearner_Client.lua
            │   ├── ISBlueprintCatalogWindow.lua
            │   ├── ISBlueprintStudyAction.lua
            │   └── ISLearnedStructure.lua
            └── server/
                └── BlueprintLearner_Server.lua
```

---

### Installazione in Singleplayer (Build 41 e Build 42)

1. Apri la cartella utente delle mod di Project Zomboid:
   - **Windows:** premi `Win + R`, digita `%UserProfile%\Zomboid\mods\` e premi **Invio** (es. `C:\Users\<TuoNomeUtente>\Zomboid\mods\`).
   - **Linux / SteamOS / macOS:** `~/Zomboid/mods/`
2. Copia la cartella **`BlueprintLearner`** dentro `Zomboid/mods/` in modo che il percorso risulti:
   ```text
   Zomboid/mods/BlueprintLearner/mod.info
   Zomboid/mods/BlueprintLearner/42/mod.info
   Zomboid/mods/BlueprintLearner/media/lua/...
   Zomboid/mods/BlueprintLearner/42/media/lua/...
   ```
3. Avvia Project Zomboid, entra nel menu **Mod** e attiva **Blueprint Learner** (`id=BlueprintLearner`).
   - Per attivarla su un salvataggio già esistente: *Carica -> seleziona il salvataggio -> Altro... -> Scegli Mod -> attiva Blueprint Learner*.

---

### Installazione su Server Dedicato Multiplayer / Co-op Host

#### 1. Co-op Host (Ospita Partita dal Client)
1. Installa la cartella `BlueprintLearner` in `%UserProfile%\Zomboid\mods\BlueprintLearner`.
2. Nel menu **Ospita -> Gestisci Impostazioni -> Mod**, aggiungi **`BlueprintLearner`** alla lista delle mod attive.
3. Nella scheda **Opzioni Sandbox -> Blueprint Learner**, personalizza a piacere i parametri del server.

#### 2. Server Dedicato (Linux / Windows)
1. Copia la cartella `BlueprintLearner` nella directory `Zomboid/mods/` del server dedicato (oppure pubblicala come pacchetto Workshop).
2. Apri il file di configurazione del server `Zomboid/Server/<NomeServer>.ini` e aggiungi **`BlueprintLearner`** alla direttiva `Mods=`:
   ```ini
   Mods=BlueprintLearner
   ```
   *(Se hai già altre mod elencate, separale con punto e virgola `;`, ad es. `Mods=ModA;ModB;BlueprintLearner`).*
3. *(Opzionale)* Configura le variabili Sandbox nel file `Zomboid/Server/<NomeServer>_SandboxVars.lua`:
   ```lua
   BlueprintLearner = {
       RequirePaperAndPen = true,
       MaterialMultiplier = 1.0,
       AllowTradingBlueprints = true,
       AdminKnowAllRecipes = false,
       AdminNoMaterialsRequired = false,
       AdminIgnoreSkillRequirement = false,
   },
   ```
4. Riavvia il server dedicato. Tutti i log di studio, scambio e costruzione verranno registrati con prefisso `[BlueprintLearner]` nella console server e in `Zomboid/Logs/*_BlueprintLearner.txt`.

---

### Opzioni Sandbox Configurabili

| Opzione | Tipo | Default | Descrizione |
|---------|------|:-------:|-------------|
| `BlueprintLearner.RequirePaperAndPen` | Booleano | `true` | Richiede almeno un foglio/quaderno (`SheetPaper2`, `Notebook`, `Journal`) e una penna/matita in inventario per studiare le strutture. |
| `BlueprintLearner.MaterialMultiplier` | Decimale (`0.1` – `5.0`) | `1.0` | Moltiplicatore globale applicato ai materiali richiesti per costruire gli schemi imparati. |
| `BlueprintLearner.AllowTradingBlueprints` | Booleano | `true` | Permette di trascrivere i progetti imparati su `Base.SheetPaper2` per scambiarli con altri giocatori. |
| `BlueprintLearner.AdminKnowAllRecipes` | Booleano | `false` | *(Solo SP / Admin & Moderatori MP)* Apre il catalogo completo di tutti gli schemi (inclusi non studiati) e aggiunge **"Costruisci copia immediata"** al click destro sugli oggetti del mondo senza alterare `BlueprintLearner_Known`. |
| `BlueprintLearner.AdminNoMaterialsRequired` | Booleano | `false` | *(Solo SP / Admin & Moderatori MP)* Ignora il controllo e il consumo dei materiali necessari durante la costruzione (anche con inventario vuoto), mantenendo la sincronizzazione `transmitCompleteItemToServer()`. |
| `BlueprintLearner.AdminIgnoreSkillRequirement` | Booleano | `false` | *(Solo SP / Admin & Moderatori MP)* Ignora il livello minimo di Carpenteria, Lavorazione Metalli, Muratura ed Elettricità sia sul client sia nella validazione lato server. |

---

### Come Usare la Mod in Gioco

1. **Studiare una struttura:** assicurati di avere carta/quaderno e penna/matita in inventario (o nello zaino equipaggiato), fai **click destro** su qualsiasi muro, pavimento, recinzione o insegna nel mondo e seleziona **`Studia progetto: [Nome Struttura]`**.
2. **Costruire una struttura imparata:** fai **click destro** sul terreno, apri **`Progetti Imparati`**, scegli la categoria (*Muri*, *Pavimenti*, *Recinzioni*, *Insegne & Decorazioni*) e clicca sul progetto desiderato. Premi **`R`** per ruotare tra Nord e Ovest e clicca per costruire!
3. **Scambiare un progetto in Multiplayer:** apri **`Progetti Imparati -> Trascrivi progetto su carta`** (consuma `1x Foglio di carta`). Consegna l'oggetto `Progetto: [Nome Struttura]` a un altro giocatore: gli basterà fare click destro sul foglio nell'inventario e selezionare **`Impara progetto da carta`**!
