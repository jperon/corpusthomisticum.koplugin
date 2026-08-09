# CorpusThomisticum : titres imbriqués et TdM fine — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Faire correspondre les `<hN>` produits dans l'EPUB à la profondeur réelle de `heading_path`, et exposer les marqueurs de sous-structure internes aux pages (`DIV CLASS="B|C|D|E|G"` : Liber/Caput/Quaestio-Lectio/Articulus/Prooemium) comme titres ancrés et entrées de table des matières imbriquées, sans changer le nombre de fichiers xhtml par EPUB.

**Architecture:** `parser.moon` gagne une fonction pure `parser.parseStructure(body)` qui construit un arbre de marqueurs internes (même patron de pile par rang que `parser.parseCatalog`). `catalog.moon` l'attache à chaque chapitre construit par `buildWork`. `epub.moon` réécrit `buildChapterXhtml` pour émettre un `<hN>` par segment de `heading_path` (dédupliqué par rapport au chapitre précédent) puis le titre propre, transforme les marqueurs internes en `<hN id="...">` ancrés dans le corps du chapitre, et étend `buildNavList`/`buildNav` pour ajouter des `<li>` imbriqués vers ces ancres.

**Tech Stack:** MoonScript (compilé par le `moonscript/` vendored du plugin), `busted` pour les tests unitaires hors-ligne, `luajit` (via `moonc.lua`) pour la vérification syntaxique, `adb` (via `nix develop` du dépôt) pour le déploiement sur l'appareil.

## Global Constraints

- Aucun fichier xhtml supplémentaire par EPUB : la granularité de récupération/cache par page (`catalog.getPage`) ne change pas.
- `parser.moon` reste pur (pas de réseau, pas d'I/O) et testable hors-ligne — toute nouvelle logique de parsing pur y va, pas dans `epub.moon`/`catalog.moon`.
- Les niveaux `<hN>` sont plafonnés à `<h6>` (limite XHTML).
- Style de commentaires existant : uniquement quand le POURQUOI n'est pas évident (le code actuel du plugin suit déjà cette règle — ne pas la casser).
- Chaque tâche se termine par `busted spec/unit/*_spec.lua` vert avant de passer à la suivante.
- Custom plugins vivent hors de `plugins/` (`custom_plugins/corpusthomisticum.koplugin/`) — ne jamais les déplacer, cf. mémoire projet.

---

## Fichiers concernés

| Fichier | Rôle dans ce plan |
| --- | --- |
| `custom_plugins/corpusthomisticum.koplugin/parser.moon` | Ajoute `parser.parseStructure` |
| `custom_plugins/corpusthomisticum.koplugin/catalog.moon` | Attache `structure` à chaque chapitre |
| `custom_plugins/corpusthomisticum.koplugin/epub.moon` | Titres imbriqués + rendu des ancres + TdM imbriquée |
| `custom_plugins/corpusthomisticum.koplugin/spec/unit/parser_spec.lua` | Tests de `parseStructure` |
| `custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua` | **Nouveau** — tests des fonctions pures de rendu (absentes de couverture aujourd'hui) |
| `custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_capita.html` | **Nouveau** — fixture Liber/Caput |
| `custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_quaestio.html` | **Nouveau** — fixture Quaestio/Prooemium/Articulus |
| `custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_lectio.html` | **Nouveau** — fixture Liber/Lectio (rangs non contigus, sans C ni E) |
| `custom_plugins/corpusthomisticum.koplugin/README.md` | Section tests : mentionner `epub_spec.lua` |

---

### Task 1: `parser.parseStructure`

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/parser.moon`
- Create: `custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_capita.html`
- Create: `custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_quaestio.html`
- Create: `custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_lectio.html`
- Test: `custom_plugins/corpusthomisticum.koplugin/spec/unit/parser_spec.lua`

**Interfaces:**
- Produces: `parser.parseStructure = (body) -> {}` — liste ordonnée de nœuds top-level `{ label: string, class: "B"|"C"|"D"|"E"|"G", raw: string, children: {} }` (même forme récursive que `parser.parseCatalog`, sans `url`/`anchor`). `raw` est la sous-chaîne exacte `<DIV CLASS="X">texte-original</DIV>` telle qu'elle apparaît dans `body`, pour permettre une substitution ultérieure par recherche de sous-chaîne exacte. `label` est passé par `parser.textOf` (texte affichable). Retourne `{}` si `body` est nil ou ne contient aucun marqueur.

- [ ] **Step 1: Créer la fixture Liber/Caput**

Créer `spec/unit/fixtures/document_sample_structured_capita.html` :

```html
<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.0 Transitional//EN" "http://www.w3.org/TR/REC-html40/loose.dtd">
<HTML LANG="LA">
<HEAD>
<TITLE>Thomas de Aquino, Summa contra Gentiles, lib. 1 capita 1-3</TITLE>
</HEAD>
<BODY>
<DIV CLASS="uno">Sancti Thomae de Aquino</DIV>
<DIV CLASS="uno">Summa contra Gentiles</DIV>
<DIV CLASS="dos">liber I a capite I ad caput III</DIV>
<BR>
<DIV CLASS="centro">
<BR><HR><BR>
</DIV>
<DIV CLASS="B">Liber 1</DIV>
<DIV CLASS="C">Caput 1</DIV>
<P TITLE="lib. 1 cap. 1"><A NAME="1"><SPAN CLASS="ref">[1] </SPAN></A>Text of chapter one.</P>
<BR>
<DIV CLASS="C">Caput 2</DIV>
<P TITLE="lib. 1 cap. 2"><A NAME="2"><SPAN CLASS="ref">[2] </SPAN></A>Text of chapter two.</P>
<BR>
<DIV CLASS="C">Caput 3</DIV>
<P TITLE="lib. 1 cap. 3"><A NAME="3"><SPAN CLASS="ref">[3] </SPAN></A>Text of chapter three.</P>
<DIV CLASS="centro">
<BR><HR><BR>
</DIV>
</BODY>
</HTML>
```

- [ ] **Step 2: Créer la fixture Quaestio/Prooemium/Articulus**

Créer `spec/unit/fixtures/document_sample_structured_quaestio.html` :

```html
<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.0 Transitional//EN" "http://www.w3.org/TR/REC-html40/loose.dtd">
<HTML LANG="LA">
<HEAD>
<TITLE>Thomas de Aquino, Summa Theologiae, I&ordf; q. 1</TITLE>
</HEAD>
<BODY>
<DIV CLASS="uno">Sancti Thomae de Aquino</DIV>
<DIV CLASS="uno">Summa Theologiae</DIV>
<DIV CLASS="dos">prima pars quaestio I</DIV>
<BR>
<DIV CLASS="centro">
<BR><HR><BR>
</DIV>
<DIV CLASS="B">Prima pars</DIV>
<DIV CLASS="D">Quaestio 1</DIV>
<DIV CLASS="G">Prooemium</DIV>
<P TITLE="I q. 1 pr."><A NAME="1"><SPAN CLASS="ref">[1] </SPAN></A>Proemium text.</P>
<BR>
<DIV CLASS="E">Articulus 1</DIV>
<P TITLE="I q. 1 a. 1 arg. 1"><A NAME="2"><SPAN CLASS="ref">[2] </SPAN></A>Article one text.</P>
<BR>
<DIV CLASS="E">Articulus 2</DIV>
<P TITLE="I q. 1 a. 2 arg. 1"><A NAME="3"><SPAN CLASS="ref">[3] </SPAN></A>Article two text.</P>
<DIV CLASS="centro">
<BR><HR><BR>
</DIV>
</BODY>
</HTML>
```

- [ ] **Step 3: Créer la fixture Liber/Lectio (rangs non contigus)**

Créer `spec/unit/fixtures/document_sample_structured_lectio.html` :

```html
<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.0 Transitional//EN" "http://www.w3.org/TR/REC-html40/loose.dtd">
<HTML LANG="LA">
<HEAD>
<TITLE>Thomas de Aquino, Sentencia libri De anima, lib. 1</TITLE>
</HEAD>
<BODY>
<DIV CLASS="uno">Sancti Thomae de Aquino</DIV>
<DIV CLASS="uno">Sentencia libri De anima</DIV>
<DIV CLASS="dos">liber I</DIV>
<BR>
<DIV CLASS="centro">
<BR><HR><BR>
</DIV>
<DIV CLASS="B">Liber 1</DIV>
<DIV CLASS="D">Lectio 1</DIV>
<P TITLE="lib. 1 l. 1"><A NAME="1"><SPAN CLASS="ref">[1] </SPAN></A>Lectio one text.</P>
<BR>
<DIV CLASS="D">Lectio 2</DIV>
<P TITLE="lib. 1 l. 2"><A NAME="2"><SPAN CLASS="ref">[2] </SPAN></A>Lectio two text.</P>
<DIV CLASS="centro">
<BR><HR><BR>
</DIV>
</BODY>
</HTML>
```

- [ ] **Step 4: Écrire les tests (doivent échouer, `parser.parseStructure` n'existe pas encore)**

Ajouter dans `spec/unit/parser_spec.lua`, à la fin du bloc `describe("corpusthomisticum parser", ...)`, avant la ligne finale `end)` :

```lua
    describe("parseStructure", function()
        it("returns an empty list for a page with no internal markers", function()
            local html = readFile(fixtures_dir .. "document_sample.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/snp0000.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(0, #structure)
        end)

        it("nests Caput under Liber", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_capita.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/scg1001.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(1, #structure)
            assert.are.equal("Liber 1", structure[1].label)
            assert.are.equal("B", structure[1].class)
            assert.are.equal(3, #structure[1].children)
            assert.are.equal("Caput 1", structure[1].children[1].label)
            assert.are.equal("C", structure[1].children[1].class)
            assert.are.equal("Caput 3", structure[1].children[3].label)
        end)

        it("nests Prooemium and Articulus as siblings under Quaestio", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_quaestio.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/sth1001.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(1, #structure)
            assert.are.equal("Prima pars", structure[1].label)
            local quaestio = structure[1].children[1]
            assert.are.equal("Quaestio 1", quaestio.label)
            assert.are.equal(3, #quaestio.children)
            assert.are.equal("Prooemium", quaestio.children[1].label)
            assert.are.equal("G", quaestio.children[1].class)
            assert.are.equal(0, #quaestio.children[1].children)
            assert.are.equal("Articulus 1", quaestio.children[2].label)
            assert.are.equal("Articulus 2", quaestio.children[3].label)
        end)

        it("nests Lectio directly under Liber when Caput/Articulus are absent", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_lectio.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/can1.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(1, #structure)
            assert.are.equal("Liber 1", structure[1].label)
            assert.are.equal(2, #structure[1].children)
            assert.are.equal("Lectio 1", structure[1].children[1].label)
            assert.are.equal("D", structure[1].children[1].class)
            assert.are.equal("Lectio 2", structure[1].children[2].label)
        end)

        it("keeps the raw DIV markup for later substitution", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_capita.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/scg1001.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal('<DIV CLASS="B">Liber 1</DIV>', structure[1].raw)
            assert.are.equal('<DIV CLASS="C">Caput 1</DIV>', structure[1].children[1].raw)
        end)
    end)
```

- [ ] **Step 5: Lancer les tests et vérifier l'échec**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/parser_spec.lua`
Expected: FAIL — `attempt to call a nil value (field 'parseStructure')`

- [ ] **Step 6: Implémenter `parser.parseStructure`**

Dans `parser.moon`, ajouter après le bloc `-- ------------------------------------------------------------ document page --` et sa fonction `parser.parseDocument` (donc juste avant la ligne finale `parser`) :

```moonscript
-- ------------------------------------------------------------ body structure --

-- Beyond a page's own title (already consumed by parseDocument when it
-- leads the body), corpusthomisticum.org marks internal editorial units
-- with unanchored DIVs: "B" (Liber/Pars), "C" (Caput), "D" (Quaestio or
-- Lectio, depending on the work), "E" (Articulus), and "G" (Prooemium,
-- reappearing in depth as the proem of a Quaestio/Articulus, not just at
-- the top of the page). Not every work uses every letter — a commentary
-- goes straight from "B" to "D" with no "C" — so nesting is driven by a
-- fixed rank per letter and a stack, exactly like parser.parseCatalog
-- nests "uno"/"cuatro"/"cinco": a marker closes every open level whose
-- rank is >= its own. "G" and "E" share a rank so a Prooemium and the
-- Articulus that follows it end up as siblings under the same Quaestio,
-- rather than the Articulus nesting under the Prooemium.
BODY_RANK = { B: 1, C: 2, D: 3, E: 4, G: 4 }

parser.parseStructure = (body) ->
    return {} unless body
    positioned = {}
    for pos, class_name, label in body\gmatch '()<DIV CLASS="([BCDEG])">(.-)</DIV>'
        table.insert positioned, { pos: pos, class: class_name, rank: BODY_RANK[class_name],
            label: parser.textOf(label), raw: '<DIV CLASS="' .. class_name .. '">' .. label .. '</DIV>' }
    return {} if #positioned == 0

    root = { children: {} }
    stack = { root }
    stack_rank = { 0 }
    for event in *positioned
        node = { label: event.label, class: event.class, raw: event.raw, children: {} }
        while #stack > 1 and stack_rank[#stack] >= event.rank
            table.remove stack
            table.remove stack_rank
        table.insert stack[#stack].children, node
        table.insert stack, node
        table.insert stack_rank, event.rank
    root.children
```

- [ ] **Step 7: Lancer les tests et vérifier le succès**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/parser_spec.lua`
Expected: PASS — toutes les suites, y compris les 5 nouveaux tests `parseStructure`.

- [ ] **Step 8: Vérification syntaxique et commit**

Run: `cd custom_plugins/corpusthomisticum.koplugin && luajit moonc.lua parser.moon`
Expected: `parser.moon: OK`

```bash
git add custom_plugins/corpusthomisticum.koplugin/parser.moon \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/parser_spec.lua \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_capita.html \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_quaestio.html \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/fixtures/document_sample_structured_lectio.html
git commit -m "corpusthomisticum: parse internal Liber/Caput/Quaestio/Articulus structure"
```

---

### Task 2: Attacher la structure à chaque chapitre (`catalog.moon`)

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/catalog.moon:140-141`

**Interfaces:**
- Consumes: `parser.parseStructure(body) -> {}` (Task 1).
- Produces: chaque élément de la liste retournée par `catalog.buildWork` gagne un champ `structure` (même forme que `parser.parseStructure`).

- [ ] **Step 1: Modifier `catalog.buildWork`**

Dans `catalog.moon`, remplacer (lignes 140-141) :

```moonscript
                table.insert chapters, { heading_path: path, title: child.label,
                    body: doc.body, url: child.url }
```

par :

```moonscript
                table.insert chapters, { heading_path: path, title: child.label,
                    body: doc.body, url: child.url, structure: parser.parseStructure(doc.body) }
```

- [ ] **Step 2: Vérification syntaxique et suite de tests (non-régression)**

Run: `cd custom_plugins/corpusthomisticum.koplugin && luajit moonc.lua catalog.moon && busted spec/unit/parser_spec.lua`
Expected: `catalog.moon: OK`, puis toutes les suites vertes (catalog.moon n'a pas de spec dédiée — cf. README — donc pas de nouveau test ici, juste la non-régression du parser).

- [ ] **Step 3: Commit**

```bash
git add custom_plugins/corpusthomisticum.koplugin/catalog.moon
git commit -m "corpusthomisticum: attach parsed internal structure to each chapter"
```

---

### Task 3: `epub.commonPrefixLen` + `epub.pathHeadings` (extraction + nouveaux tests)

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/epub.moon:94-110`
- Create: `custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua`

**Interfaces:**
- Produces:
  - `epub.commonPrefixLen = (a, b) -> integer` — longueur du préfixe commun entre deux listes de chaînes.
  - `epub.pathHeadings = (path, prev_path) -> { { level: integer, text: string } }` — segments de `path` (1-indexés) qui diffèrent de `prev_path` au même rang.

- [ ] **Step 1: Créer `spec/unit/epub_spec.lua` avec les tests (doivent échouer)**

```lua
local loadmoonfile = require("moonscript").loadfile

local plugin_dir = (debug.getinfo(1, "S").source:match("@(.*/)") or "./") .. "../../"
local epub = loadmoonfile(plugin_dir .. "epub.moon")()

describe("corpusthomisticum epub", function()
    describe("commonPrefixLen", function()
        it("is 0 for disjoint lists", function()
            assert.are.equal(0, epub.commonPrefixLen({ "a" }, { "b" }))
        end)

        it("counts the shared leading segments", function()
            assert.are.equal(2, epub.commonPrefixLen({ "a", "b", "c" }, { "a", "b", "d" }))
        end)

        it("is capped by the shorter list", function()
            assert.are.equal(1, epub.commonPrefixLen({ "a" }, { "a", "b" }))
        end)

        it("is 0 against an empty list", function()
            assert.are.equal(0, epub.commonPrefixLen({ "a", "b" }, {}))
        end)
    end)

    describe("pathHeadings", function()
        it("emits every level for the first chapter", function()
            local headings = epub.pathHeadings({ "Opuscula theologica", "Compendium theologiae" }, {})
            assert.are.equal(2, #headings)
            assert.are.equal(1, headings[1].level)
            assert.are.equal("Opuscula theologica", headings[1].text)
            assert.are.equal(2, headings[2].level)
            assert.are.equal("Compendium theologiae", headings[2].text)
        end)

        it("omits segments shared with the previous chapter", function()
            local prev = { "Opuscula theologica", "Compendium theologiae" }
            local headings = epub.pathHeadings({ "Opuscula theologica", "Compendium theologiae" }, prev)
            assert.are.equal(0, #headings)
        end)

        it("emits only the diverging suffix", function()
            local prev = { "Opuscula theologica", "Compendium theologiae" }
            local headings = epub.pathHeadings({ "Opuscula theologica", "Opuscula polemica" }, prev)
            assert.are.equal(1, #headings)
            assert.are.equal(2, headings[1].level)
            assert.are.equal("Opuscula polemica", headings[1].text)
        end)

        it("returns an empty list for a leaf with no heading_path", function()
            assert.are.equal(0, #epub.pathHeadings({}, {}))
        end)
    end)
end)
```

- [ ] **Step 2: Lancer les tests et vérifier l'échec**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua`
Expected: FAIL — `attempt to call a nil value (field 'commonPrefixLen')`

- [ ] **Step 3: Implémenter et refactorer `buildNavList` pour réutiliser `commonPrefixLen`**

Dans `epub.moon`, remplacer le bloc (lignes 90-110, du commentaire jusqu'à la fin de `buildNavList`) :

```moonscript
-- Builds the nested <ol> of nav.xhtml from the chapters' heading_path,
-- opening/closing a level of <li><ol> whenever the path diverges from the
-- previous chapter's, so the table of contents mirrors the site's own
-- Liber/Distinctio grouping instead of a flat list.
epub.buildNavList = (chapters) ->
    lines, prev_path = {}, {}
    for i, chapter in ipairs chapters
        path = chapter.heading_path or {}
        common = 0
        while common < #prev_path and common < #path and prev_path[common + 1] == path[common + 1]
            common += 1
        for _j = #prev_path, common + 1, -1
            table.insert lines, "</li></ol>"
        for j = common + 1, #path
            table.insert lines, "<li>" .. esc(path[j]) .. "<ol>"
        table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
            esc(chapter.title) .. "</a></li>"
        prev_path = path
    for _j = #prev_path, 1, -1
        table.insert lines, "</li></ol>"
    table.concat lines, "\n"
```

par :

```moonscript
-- Length of the shared leading segments of two lists of strings — used to
-- avoid re-opening/re-emitting heading_path levels a chapter shares with
-- its predecessor, both in nav.xhtml (buildNavList) and in each chapter's
-- own xhtml (pathHeadings).
epub.commonPrefixLen = (a, b) ->
    common = 0
    while common < #a and common < #b and a[common + 1] == b[common + 1]
        common += 1
    common

-- The heading_path segments (1-indexed level, text) that a chapter should
-- render as its own <hN> before its title: only the segments that diverge
-- from the previous chapter's path, so a run of chapters sharing an
-- ancestor heading (e.g. every capitulum of the same opusculum) does not
-- repeat that heading's text on every single page.
epub.pathHeadings = (path, prev_path) ->
    common = epub.commonPrefixLen path, prev_path
    headings = {}
    for level = common + 1, #path
        table.insert headings, { level: level, text: path[level] }
    headings

-- Builds the nested <ol> of nav.xhtml from the chapters' heading_path,
-- opening/closing a level of <li><ol> whenever the path diverges from the
-- previous chapter's, so the table of contents mirrors the site's own
-- Liber/Distinctio grouping instead of a flat list.
epub.buildNavList = (chapters) ->
    lines, prev_path = {}, {}
    for i, chapter in ipairs chapters
        path = chapter.heading_path or {}
        common = epub.commonPrefixLen path, prev_path
        for _j = #prev_path, common + 1, -1
            table.insert lines, "</li></ol>"
        for j = common + 1, #path
            table.insert lines, "<li>" .. esc(path[j]) .. "<ol>"
        table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
            esc(chapter.title) .. "</a></li>"
        prev_path = path
    for _j = #prev_path, 1, -1
        table.insert lines, "</li></ol>"
    table.concat lines, "\n"
```

- [ ] **Step 4: Lancer les tests et vérifier le succès**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua spec/unit/parser_spec.lua`
Expected: PASS — toutes les suites.

- [ ] **Step 5: Vérification syntaxique et commit**

Run: `cd custom_plugins/corpusthomisticum.koplugin && luajit moonc.lua epub.moon`
Expected: `epub.moon: OK`

```bash
git add custom_plugins/corpusthomisticum.koplugin/epub.moon \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua
git commit -m "corpusthomisticum: extract commonPrefixLen, add pathHeadings"
```

---

### Task 4: `epub.applyStructureHeadings`

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/epub.moon`
- Test: `custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua`

**Interfaces:**
- Consumes: nœuds `{ label, class, raw, children }` produits par `parser.parseStructure` (Task 1).
- Produces: `epub.applyStructureHeadings = (body, structure, base_level) -> string` — `body` avec chaque `<DIV CLASS="X">texte</DIV>` de premier niveau (et récursivement ses enfants) remplacé par `<hN id="sK">texte échappé</hN>`, `N = min(base_level + profondeur, 6)`. Effet de bord assumé : mutate chaque nœud de `structure` en place en lui ajoutant `id` et `level` (consommés par la Task 5 pour la nav). Un nœud dont le texte brut n'est pas retrouvé dans `body` (cas limite non observé mais possible) n'obtient pas d'`id` et reste sans lien de nav — pas d'erreur.

- [ ] **Step 1: Ajouter les tests (doivent échouer)**

Ajouter dans `spec/unit/epub_spec.lua`, avant la dernière ligne `end)` du fichier :

```lua
    describe("applyStructureHeadings", function()
        it("returns the body unchanged when there is no structure", function()
            local body = "<P>hello</P>"
            assert.are.equal(body, epub.applyStructureHeadings(body, {}, 2))
        end)

        it("replaces a single top-level marker with an anchored heading", function()
            local body = '<DIV CLASS="B">Liber 1</DIV><P>text</P>'
            local structure = { { label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>', children = {} } }
            local result = epub.applyStructureHeadings(body, structure, 1)
            assert.are.equal('<h2 id="s1">Liber 1</h2><P>text</P>', result)
            assert.are.equal("s1", structure[1].id)
            assert.are.equal(2, structure[1].level)
        end)

        it("nests children one level deeper and numbers ids in document order", function()
            local body = '<DIV CLASS="B">Liber 1</DIV><DIV CLASS="C">Caput 1</DIV><P>a</P><DIV CLASS="C">Caput 2</DIV><P>b</P>'
            local structure = {
                {
                    label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>',
                    children = {
                        { label = "Caput 1", class = "C", raw = '<DIV CLASS="C">Caput 1</DIV>', children = {} },
                        { label = "Caput 2", class = "C", raw = '<DIV CLASS="C">Caput 2</DIV>', children = {} },
                    },
                },
            }
            local result = epub.applyStructureHeadings(body, structure, 1)
            assert.are.equal(
                '<h2 id="s1">Liber 1</h2><h3 id="s2">Caput 1</h3><P>a</P><h3 id="s3">Caput 2</h3><P>b</P>',
                result)
            assert.are.equal("s1", structure[1].id)
            assert.are.equal("s2", structure[1].children[1].id)
            assert.are.equal("s3", structure[1].children[2].id)
        end)

        it("caps the heading level at h6", function()
            local body = '<DIV CLASS="B">Liber 1</DIV>'
            local structure = { { label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>', children = {} } }
            local result = epub.applyStructureHeadings(body, structure, 6)
            assert.are.equal('<h6 id="s1">Liber 1</h6>', result)
        end)

        it("escapes markup-significant characters in the label", function()
            local body = '<DIV CLASS="B">A &amp; B</DIV>'
            local structure = { { label = "A & B", class = "B", raw = '<DIV CLASS="B">A &amp; B</DIV>', children = {} } }
            local result = epub.applyStructureHeadings(body, structure, 1)
            assert.are.equal('<h2 id="s1">A &amp; B</h2>', result)
        end)
    end)
```

- [ ] **Step 2: Lancer les tests et vérifier l'échec**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua`
Expected: FAIL — `attempt to call a nil value (field 'applyStructureHeadings')`

- [ ] **Step 3: Implémenter**

Dans `epub.moon`, ajouter juste après la définition de `epub.pathHeadings` (introduite Task 3) :

```moonscript
-- Rewrites each internal <DIV CLASS="B|C|D|E|G"> marker (parser.parseStructure's
-- output) into an anchored heading, one level per nesting depth below
-- base_level (the chapter's own title level, so the first internal marker
-- starts one level deeper). Walks in document order so ids ("s1", "s2", …)
-- stay stable and readable; a marker whose raw text can't be found again
-- (should not happen — raw is a verbatim slice of this same body) is left
-- untouched and gets no id, rather than erroring.
epub.applyStructureHeadings = (body, structure, base_level) ->
    return body if #structure == 0
    counter, cursor = 0, 1
    walk = nil
    walk = (nodes, depth) ->
        for node in *nodes
            start_pos, end_pos = body\find(node.raw, cursor, true)
            if start_pos
                counter += 1
                node.id = "s" .. counter
                node.level = base_level + depth
                node.level = 6 if node.level > 6
                replacement = '<h' .. node.level .. ' id="' .. node.id .. '">' ..
                    esc(node.label) .. '</h' .. node.level .. '>'
                body = body\sub(1, start_pos - 1) .. replacement .. body\sub(end_pos + 1)
                cursor = start_pos + #replacement
            walk node.children, depth + 1
    walk structure, 1
    body
```

- [ ] **Step 4: Lancer les tests et vérifier le succès**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua spec/unit/parser_spec.lua`
Expected: PASS — toutes les suites.

- [ ] **Step 5: Vérification syntaxique et commit**

Run: `cd custom_plugins/corpusthomisticum.koplugin && luajit moonc.lua epub.moon`
Expected: `epub.moon: OK`

```bash
git add custom_plugins/corpusthomisticum.koplugin/epub.moon \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua
git commit -m "corpusthomisticum: render internal structure as anchored headings"
```

---

### Task 5: `buildChapterXhtml` — titres imbriqués + structure interne

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/epub.moon:40-56`
- Test: `custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua`

**Interfaces:**
- Consumes: `epub.pathHeadings` (Task 3), `epub.applyStructureHeadings` (Task 4).
- Produces: `epub.buildChapterXhtml = (chapter, prev_path) -> string`. Signature change : un second paramètre `prev_path` (le `heading_path` du chapitre précédent, `{}` pour le premier) remplace l'ancien appel à un seul argument. `chapter` gagne un usage du champ `structure` (déjà présent depuis Task 2, `{}` si absent).

- [ ] **Step 1: Ajouter les tests (doivent échouer)**

Ajouter dans `spec/unit/epub_spec.lua`, avant la dernière ligne `end)` :

```lua
    describe("buildChapterXhtml", function()
        it("renders a leaf chapter's own title as h1 when heading_path is empty", function()
            local chapter = { title = "De ente et essentia", body = "<P>text</P>", heading_path = {} }
            local xhtml = epub.buildChapterXhtml(chapter, {})
            assert.is_truthy(xhtml:find('<h1>De ente et essentia</h1>', 1, true))
        end)

        it("renders heading_path segments before the chapter's own title, at increasing depth", function()
            local chapter = {
                title = "Liber 1 capita 1-184", body = "<P>text</P>",
                heading_path = { "Opuscula theologica", "Compendium theologiae" },
            }
            local xhtml = epub.buildChapterXhtml(chapter, {})
            assert.is_truthy(xhtml:find('<h1>Opuscula theologica</h1>', 1, true))
            assert.is_truthy(xhtml:find('<h2>Compendium theologiae</h2>', 1, true))
            assert.is_truthy(xhtml:find('<h3>Liber 1 capita 1-184</h3>', 1, true))
        end)

        it("omits heading_path segments shared with the previous chapter", function()
            local prev_path = { "Opuscula theologica", "Compendium theologiae" }
            local chapter = {
                title = "Liber 2", body = "<P>text</P>",
                heading_path = { "Opuscula theologica", "Compendium theologiae" },
            }
            local xhtml = epub.buildChapterXhtml(chapter, prev_path)
            assert.is_falsy(xhtml:find('<h1>', 1, true))
            assert.is_falsy(xhtml:find('<h2>', 1, true))
            assert.is_truthy(xhtml:find('<h3>Liber 2</h3>', 1, true))
        end)

        it("renders internal structure markers below the chapter's own title level", function()
            local chapter = {
                title = "Capita 1-3", body = '<DIV CLASS="B">Liber 1</DIV><P>a</P>',
                heading_path = { "Summa contra Gentiles" },
                structure = { { label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>', children = {} } },
            }
            local xhtml = epub.buildChapterXhtml(chapter, {})
            assert.is_truthy(xhtml:find('<h1>Summa contra Gentiles</h1>', 1, true))
            assert.is_truthy(xhtml:find('<h2>Capita 1-3</h2>', 1, true))
            assert.is_truthy(xhtml:find('<h3 id="s1">Liber 1</h3>', 1, true))
        end)
    end)
```

- [ ] **Step 2: Lancer les tests et vérifier l'échec**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua`
Expected: FAIL (l'ancienne signature à un seul argument produit un `<h1>` pour `chapter.title` et un `<h2>` unique pour tout `heading_path` concaténé, incompatible avec les nouvelles assertions).

- [ ] **Step 3: Réécrire `buildChapterXhtml`**

Dans `epub.moon`, remplacer (lignes 40-56) :

```moonscript
epub.buildChapterXhtml = (chapter) ->
    heading = table.concat [esc h for h in *chapter.heading_path], " · "
    subtitle = heading != "" and ('<h2>' .. heading .. "</h2>") or ""
    table.concat {
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="la">\n<head>\n<title>'
        esc chapter.title
        '</title>\n<link rel="stylesheet" type="text/css" href="style.css"/>\n'
        "</head>\n<body>\n<h1>"
        esc chapter.title
        "</h1>\n"
        subtitle
        "\n"
        chapter.body
        "\n</body>\n</html>"
    }
```

par :

```moonscript
-- Renders one heading per heading_path segment that diverges from the
-- previous chapter's (pathHeadings), then the chapter's own title one
-- level deeper, then its body with any internal Liber/Caput/Quaestio/
-- Articulus markers turned into anchored headings continuing that same
-- depth — so a reader's outline mirrors nav.xhtml's own nesting instead of
-- putting every chapter's title at the same <h1>.
epub.buildChapterXhtml = (chapter, prev_path) ->
    path = chapter.heading_path or {}
    title_level = #path + 1
    title_level = 6 if title_level > 6
    body = epub.applyStructureHeadings chapter.body, chapter.structure or {}, title_level

    heading_lines = {}
    for h in *epub.pathHeadings path, prev_path
        level = h.level > 6 and 6 or h.level
        table.insert heading_lines, '<h' .. level .. '>' .. esc(h.text) .. '</h' .. level .. '>'
    table.insert heading_lines, '<h' .. title_level .. '>' .. esc(chapter.title) .. '</h' .. title_level .. '>'

    table.concat {
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="la">\n<head>\n<title>'
        esc chapter.title
        '</title>\n<link rel="stylesheet" type="text/css" href="style.css"/>\n'
        "</head>\n<body>\n"
        table.concat(heading_lines, "\n")
        "\n"
        body
        "\n</body>\n</html>"
    }
```

- [ ] **Step 4: Lancer les tests et vérifier le succès**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua spec/unit/parser_spec.lua`
Expected: PASS — toutes les suites.

- [ ] **Step 5: Vérification syntaxique et commit**

Run: `cd custom_plugins/corpusthomisticum.koplugin && luajit moonc.lua epub.moon`
Expected: `epub.moon: OK`

```bash
git add custom_plugins/corpusthomisticum.koplugin/epub.moon \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua
git commit -m "corpusthomisticum: nest chapter headings under heading_path depth"
```

---

### Task 6: TdM imbriquée vers les ancres internes (`buildNavList`/`buildNav`)

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/epub.moon` (bloc `buildNavList`/`buildNav` issu de Task 3)
- Test: `custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua`

**Interfaces:**
- Consumes: `chapter.structure` déjà mutée avec `id`/`level` par `epub.applyStructureHeadings` (Task 4) — donc `buildNavList` doit être appelée **après** que tous les chapitres ont été passés dans `buildChapterXhtml` (câblé Task 7).
- Produces: `epub.buildStructureList = (nodes, chapter_file) -> { string }` — lignes `<li>`/`<ol>` imbriquées ; `epub.buildNavList` étendue pour les insérer sous chaque chapitre ayant une structure.

- [ ] **Step 1: Ajouter les tests (doivent échouer)**

Ajouter dans `spec/unit/epub_spec.lua`, avant la dernière ligne `end)` :

```lua
    describe("buildStructureList", function()
        it("returns one <li><a> per node, nested for children", function()
            local structure = {
                {
                    label = "Quaestio 1", id = "s1", children = {
                        { label = "Articulus 1", id = "s2", children = {} },
                        { label = "Articulus 2", id = "s3", children = {} },
                    },
                },
            }
            local lines = epub.buildStructureList(structure, "content-5.xhtml")
            local html = table.concat(lines, "\n")
            assert.is_truthy(html:find('<a href="content-5.xhtml#s1">Quaestio 1</a>', 1, true))
            assert.is_truthy(html:find('<a href="content-5.xhtml#s2">Articulus 1</a>', 1, true))
            assert.is_truthy(html:find('<a href="content-5.xhtml#s3">Articulus 2</a>', 1, true))
        end)

        it("skips a node that never got an id", function()
            local structure = { { label = "Orphan", id = nil, children = {} } }
            local lines = epub.buildStructureList(structure, "content-1.xhtml")
            assert.are.equal(0, #lines)
        end)
    end)

    describe("buildNavList with internal structure", function()
        it("nests structure entries under their chapter's own <li>", function()
            local chapters = {
                {
                    title = "Quaestio 1", heading_path = { "Summa Theologiae" },
                    structure = { { label = "Articulus 1", id = "s1", children = {} } },
                },
            }
            local nav = epub.buildNavList(chapters)
            assert.is_truthy(nav:find('<a href="content-1.xhtml">Quaestio 1</a>', 1, true))
            assert.is_truthy(nav:find('<a href="content-1.xhtml#s1">Articulus 1</a>', 1, true))
        end)

        it("adds no nested <ol> for a chapter without structure", function()
            local chapters = { { title = "De ente et essentia", heading_path = {}, structure = {} } }
            local nav = epub.buildNavList(chapters)
            assert.are.equal('<li><a href="content-1.xhtml">De ente et essentia</a></li>', nav)
        end)
    end)
```

- [ ] **Step 2: Lancer les tests et vérifier l'échec**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua`
Expected: FAIL — `attempt to call a nil value (field 'buildStructureList')`, et la seconde suite `buildNavList with internal structure` échoue faute de lien `#s1`.

- [ ] **Step 3: Implémenter**

Dans `epub.moon`, ajouter juste avant `epub.buildNavList` (introduite Task 3) :

```moonscript
-- Nested <li> entries for a chapter's internal structure (Quaestio,
-- Articulus, …), each linking to the anchored heading applyStructureHeadings
-- produced inside that chapter's own xhtml file — so browsing to "Articulus
-- 3" jumps straight to it without needing a separate file. A node without
-- an id (its raw marker text wasn't found in the body — see
-- applyStructureHeadings) is skipped rather than emitting a dead link.
epub.buildStructureList = (nodes, chapter_file) ->
    lines = {}
    for node in *nodes
        continue unless node.id
        table.insert lines, '<li><a href="' .. chapter_file .. '#' .. node.id .. '">' ..
            esc(node.label) .. '</a>'
        children = epub.buildStructureList node.children, chapter_file
        if #children > 0
            table.insert lines, '<ol>'
            for line in *children
                table.insert lines, line
            table.insert lines, '</ol>'
        table.insert lines, '</li>'
    lines
```

Puis, dans `epub.buildNavList`, remplacer la ligne :

```moonscript
        table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
            esc(chapter.title) .. "</a></li>"
```

par :

```moonscript
        structure_lines = epub.buildStructureList chapter.structure or {}, epub.chapterFile(i)
        if #structure_lines > 0
            table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
                esc(chapter.title) .. "</a>"
            table.insert lines, '<ol>'
            for line in *structure_lines
                table.insert lines, line
            table.insert lines, '</ol>'
            table.insert lines, '</li>'
        else
            table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
                esc(chapter.title) .. "</a></li>"
```

- [ ] **Step 4: Lancer les tests et vérifier le succès**

Run: `cd custom_plugins/corpusthomisticum.koplugin && busted spec/unit/epub_spec.lua spec/unit/parser_spec.lua`
Expected: PASS — toutes les suites.

- [ ] **Step 5: Vérification syntaxique et commit**

Run: `cd custom_plugins/corpusthomisticum.koplugin && luajit moonc.lua epub.moon`
Expected: `epub.moon: OK`

```bash
git add custom_plugins/corpusthomisticum.koplugin/epub.moon \
        custom_plugins/corpusthomisticum.koplugin/spec/unit/epub_spec.lua
git commit -m "corpusthomisticum: nest internal structure entries into nav.xhtml"
```

---

### Task 7: Réordonner `epub.build` (câblage final)

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/epub.moon:124-159`

**Interfaces:**
- Consumes: `epub.buildChapterXhtml(chapter, prev_path)` (Task 5, signature à 2 arguments), `epub.buildNav(title, chapters)` (inchangée en signature, mais dépend maintenant que `chapter.structure[*].id`/`level` soient déjà renseignés).
- Produces: `epub.build` inchangée en signature externe (`(title, chapters, path, source_url)`), mais calcule désormais tous les xhtml de chapitres **avant** d'appeler `buildNav`, pour que les ids de structure existent déjà.

- [ ] **Step 1: Modifier `epub.build`**

Dans `epub.moon`, remplacer le corps de `epub.build` (lignes 124-159) :

```moonscript
epub.build = (title, chapters, path, source_url) ->
    return false, _("Nothing to write") unless chapters and #chapters > 0

    ok, cre = pcall require, "libs/libkoreader-cre"
    balance = (xhtml) ->
        return xhtml unless ok and cre and cre.getBalancedHTML
        -- crengine chokes on unbalanced markup; belt-and-braces pass.
        balanced = cre.getBalancedHTML xhtml, 0x0
        (balanced and balanced != "") and balanced or xhtml

    writer = Archiver.Writer\new{}
    tmp_path = path .. ".tmp"
    unless writer\open tmp_path, "epub"
        return false, _("Could not create the EPUB file")

    mtime = os.time!
    -- "mimetype" must come first and be stored uncompressed.
    writer\setZipCompression "store"
    writer\addFileFromMemory "mimetype", "application/epub+zip", mtime
    writer\setZipCompression "deflate"
    writer\addFileFromMemory "META-INF/container.xml", CONTAINER_XML, mtime
    writer\addFileFromMemory "OEBPS/content.opf", epub.buildOpf(title, chapters, source_url), mtime
    writer\addFileFromMemory "OEBPS/nav.xhtml", epub.buildNav(title, chapters), mtime
    writer\addFileFromMemory "OEBPS/style.css", epub.STYLESHEET, mtime
    for i, chapter in ipairs chapters
        writer\addFileFromMemory "OEBPS/" .. epub.chapterFile(i),
            balance(epub.buildChapterXhtml chapter), mtime
    writer\close!

    os.remove path
    unless os.rename tmp_path, path
        os.remove tmp_path
        return false, _("Could not save the EPUB file")
    logger.dbg "corpusthomisticum: wrote", path
    true
```

par :

```moonscript
epub.build = (title, chapters, path, source_url) ->
    return false, _("Nothing to write") unless chapters and #chapters > 0

    ok, cre = pcall require, "libs/libkoreader-cre"
    balance = (xhtml) ->
        return xhtml unless ok and cre and cre.getBalancedHTML
        -- crengine chokes on unbalanced markup; belt-and-braces pass.
        balanced = cre.getBalancedHTML xhtml, 0x0
        (balanced and balanced != "") and balanced or xhtml

    -- Rendered before buildNav: applyStructureHeadings (inside
    -- buildChapterXhtml) assigns each structure node's id/level as a side
    -- effect, and buildNav's nested <li> entries need those ids to exist.
    xhtmls, prev_path = {}, {}
    for chapter in *chapters
        table.insert xhtmls, epub.buildChapterXhtml chapter, prev_path
        prev_path = chapter.heading_path or {}

    writer = Archiver.Writer\new{}
    tmp_path = path .. ".tmp"
    unless writer\open tmp_path, "epub"
        return false, _("Could not create the EPUB file")

    mtime = os.time!
    -- "mimetype" must come first and be stored uncompressed.
    writer\setZipCompression "store"
    writer\addFileFromMemory "mimetype", "application/epub+zip", mtime
    writer\setZipCompression "deflate"
    writer\addFileFromMemory "META-INF/container.xml", CONTAINER_XML, mtime
    writer\addFileFromMemory "OEBPS/content.opf", epub.buildOpf(title, chapters, source_url), mtime
    writer\addFileFromMemory "OEBPS/nav.xhtml", epub.buildNav(title, chapters), mtime
    writer\addFileFromMemory "OEBPS/style.css", epub.STYLESHEET, mtime
    for i, xhtml in ipairs xhtmls
        writer\addFileFromMemory "OEBPS/" .. epub.chapterFile(i), balance(xhtml), mtime
    writer\close!

    os.remove path
    unless os.rename tmp_path, path
        os.remove tmp_path
        return false, _("Could not save the EPUB file")
    logger.dbg "corpusthomisticum: wrote", path
    true
```

- [ ] **Step 2: Suite complète + vérification syntaxique de tous les fichiers du plugin**

Run:
```bash
cd custom_plugins/corpusthomisticum.koplugin
busted spec/unit/parser_spec.lua spec/unit/epub_spec.lua
luajit moonc.lua *.moon
```
Expected: toutes les suites `busted` vertes ; `moonc.lua` imprime `OK` pour chaque fichier `.moon` du plugin (aucun `nil`/erreur).

- [ ] **Step 3: Commit**

```bash
git add custom_plugins/corpusthomisticum.koplugin/epub.moon
git commit -m "corpusthomisticum: render chapters before nav so structure ids exist"
```

---

### Task 8: Documentation

**Files:**
- Modify: `custom_plugins/corpusthomisticum.koplugin/README.md`

**Interfaces:** aucune (documentation seule).

- [ ] **Step 1: Mettre à jour la section « How the site is read » et « Development »**

Dans `README.md`, dans le tableau de la section *How the site is read*, ajouter une ligne après celle sur "Page body" :

```markdown
| Internal structure (Liber/Caput/Quaestio/Lectio/Articulus) | `<DIV CLASS="B"\|"C"\|"D"\|"E"\|"G">` markers inside the page body, turned into anchored headings and nested `nav.xhtml` entries pointing into the same chapter file — no extra files |
```

Et remplacer, dans la section *Development*, la ligne :

```markdown
Offline unit tests (parser only — the rest is network/UI orchestration, as
with `vatican.koplugin`):

    busted spec/unit/parser_spec.lua
```

par :

```markdown
Offline unit tests — the parser (`parser.moon`) and the pure EPUB-rendering
helpers (`epub.moon`); `catalog.moon` and the plugin menu wiring stay
untested here, as network/UI orchestration (same split as `vatican.koplugin`):

    busted spec/unit/parser_spec.lua spec/unit/epub_spec.lua
```

- [ ] **Step 2: Commit**

```bash
git add custom_plugins/corpusthomisticum.koplugin/README.md
git commit -m "corpusthomisticum: document internal structure and epub_spec.lua"
```

---

### Task 9: Déploiement et vérification manuelle via adb

**Files:** aucun fichier modifié — déploiement et vérification sur l'appareil connecté.

- [ ] **Step 1: Confirmer l'appareil adb**

Run: `cd /home/jacques/programmes/liseuse/koreader && nix develop --command adb devices`
Expected: au moins un appareil listé à l'état `device` (déjà confirmé connecté en Wi-Fi lors du brainstorming : `172.18.7.207:45541`).

- [ ] **Step 2: Déployer le plugin mis à jour**

Run:
```bash
cd /home/jacques/programmes/liseuse/koreader
nix develop --command adb push custom_plugins/corpusthomisticum.koplugin /sdcard/koreader/plugins/
```
Expected: la commande copie tous les fichiers du plugin (dont `parser.moon`, `catalog.moon`, `epub.moon` mis à jour) sous `/sdcard/koreader/plugins/corpusthomisticum.koplugin/` sur l'appareil.

- [ ] **Step 3: Relancer KOReader sur l'appareil**

Run: `nix develop --command adb shell am force-stop org.koreader.launcher` puis relancer l'application depuis l'écran d'accueil de l'appareil (`adb shell monkey -p org.koreader.launcher -c android.intent.category.LAUNCHER 1`), en laissant quelques secondes pour le démarrage.
Expected : KOReader redémarre et recharge les plugins depuis `/sdcard/koreader/plugins/` (donc la version mise à jour de `corpusthomisticum.koplugin`, non celle bakée dans l'APK — cf. mémoire projet sur `custom_plugins/`).

- [ ] **Step 4: Vérifier visuellement un ouvrage structuré (ex. Summa Theologiae, Ia q. 1)**

Naviguer dans le plugin (menu *Corpus Thomisticum* → *Percurrere opera* → Summa Theologiae → Prima pars → Quaestio 1), télécharger la question en EPUB, l'ouvrir, et vérifier au fil de captures d'écran (`adb exec-out screencap`) :
- la table des matières de l'EPUB affiche bien "Quaestio 1" avec, en dessous, une entrée imbriquée par article (Articulus 1…10) ;
- taper sur une entrée "Articulus N" saute directement au bon endroit dans le même fichier (pas de nouveau chapitre séparé) ;
- le texte du chapitre affiche "Prima pars" / "Quaestio 1" en titres successifs avant le contenu.

- [ ] **Step 5: Vérifier une collection multi-niveaux (ex. Opuscula theologica)**

Télécharger la catégorie *Opuscula theologica* entière en un seul EPUB, l'ouvrir, et vérifier que :
- une feuille directe (ex. "De articulis Fidei") garde son titre en tête de chapitre au niveau le plus haut ;
- un ouvrage subdivisé (ex. "Compendium theologiae" → "Liber 1 capita 1-184") affiche "Opuscula theologica" puis "Compendium theologiae" puis "Liber 1 capita 1-184" en titres de profondeur croissante, sans répétition de "Opuscula theologica"/"Compendium theologiae" sur le chapitre suivant ("Liber 1 capita 185-246").

- [ ] **Step 6: Consigner le résultat**

Si les deux vérifications manuelles sont conformes, l'implémentation est considérée complète, testée (suite `busted` + vérification manuelle sur l'appareil réel) et déployée. Aucun commit supplémentaire n'est nécessaire à cette étape (le code est déjà committé aux tâches précédentes) ; en cas d'écart constaté, revenir à la tâche concernée, corriger, re-tester avec `busted`, re-déployer (Step 2) et revérifier.

---

## Self-Review

**Couverture de la spec :**
- Titres imbriqués selon `heading_path`, dédupliqués entre chapitres consécutifs, plafonnés à `<h6>` → Tasks 3, 5.
- Détection des marqueurs internes B/C/D/E/G, arbre par pile de rang → Task 1.
- Rendu en `<hN id>` ancré dans le même fichier, sans multiplier les fichiers → Task 4, 5.
- TdM imbriquée avec liens d'ancre → Task 6.
- Ordonnancement correct (ids de structure disponibles avant `buildNav`) → Task 7.
- Cas limites (page sans structure, `heading_path` vide, rangs non contigus B→D) → couverts par les fixtures et tests des Tasks 1, 3, 4, 5, 6.
- Tests → chaque tâche de code a son cycle TDD ; README mis à jour (Task 8).
- Déploiement + vérification manuelle sur appareil réel via adb → Task 9.

**Cohérence des types/signatures :** `parser.parseStructure(body) -> { { label, class, raw, children } }` (Task 1) est le type consommé identiquement par `catalog.moon` (Task 2), `epub.applyStructureHeadings` (Task 4) et `epub.buildStructureList` (Task 6) — noms de champs (`label`, `class`, `raw`, `children`, puis `id`/`level` ajoutés par mutation) vérifiés cohérents à travers toutes les tâches. `epub.buildChapterXhtml` passe de 1 à 2 arguments dès Task 5 ; Task 7 est le seul appelant restant (`epub.build`) et est mis à jour en conséquence — pas d'appelant orphelin.

**Aucun placeholder** : chaque étape contient du code complet, des commandes exactes et la sortie attendue.
