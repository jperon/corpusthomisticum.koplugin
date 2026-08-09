# CorpusThomisticum : titres imbriqués et TdM fine — design

Date : 2026-08-09
Périmètre : `custom_plugins/corpusthomisticum.koplugin/` (`parser.moon`, `epub.moon`, et les specs associées).

## Contexte

Le plugin télécharge des sous-arbres du catalogue de corpusthomisticum.org et les
assemble en un seul EPUB multi-chapitres (`catalog.buildWork` + `epub.build`).
Deux défauts de structuration ont été identifiés :

1. **Titres non imbriqués.** `epub.buildChapterXhtml` met toujours le titre
   propre de la feuille catalogue en `<h1>`, et écrase tout `heading_path`
   (le chemin de catégories/ouvrages parents) en un unique `<h2>` concaténé
   par « · ». Dès qu'on télécharge une collection à plusieurs niveaux (ex.
   *Opuscula theologica*, qui contient à la fois des opuscules-feuilles et
   des ouvrages eux-mêmes subdivisés comme *Compendium theologiae*), la
   hiérarchie de titres produite est incohérente avec la table des matières
   réelle (`nav.xhtml`), qui elle nidifie correctement via `heading_path`.

2. **Granularité insuffisante pour les ouvrages structurés.** Le corps HTML
   d'une seule page récupérée contient souvent, au-delà du titre de tête déjà
   extrait par `parser.parseDocument`, des marqueurs de sous-structure que le
   plugin ignore aujourd'hui :

   | Classe CSS | Signification | Exemple vérifié en ligne |
   | --- | --- | --- |
   | `DIV CLASS="B"` | Liber / Pars | `scg1001.html`, `can1.html` |
   | `DIV CLASS="C"` | Caput (chapitre) | `scg1001.html` (9 capita en une page) |
   | `DIV CLASS="D"` | Quaestio / Lectio | `sth1001.html` (1 quaestio), `can1.html` (14 lectiones) |
   | `DIV CLASS="E"` | Articulus | `sth1001.html` (10 articles dans une quaestio) |
   | `DIV CLASS="G"` | Prooemium (déjà géré, mais seulement en tout début de page) | tous |

   Une seule page téléchargée peut donc représenter plusieurs unités
   éditoriales distinctes (9 chapitres, ou 1 question + 10 articles), toutes
   fusionnées aujourd'hui en une seule entrée de table des matières.

Le nombre de marqueurs présents et leur combinaison varient selon le type
d'ouvrage (livre/chapitre pour les commentaires bibliques ou la Somme contre
les Gentils, question/article pour la Somme théologique, livre/leçon pour
les commentaires aristotéliciens) — il n'y a pas de rang absolu fixe par
lettre, seulement un ordre relatif d'imbrication.

## Objectifs

- Le titre de chaque niveau du `heading_path` doit apparaître comme un
  vrai `<hN>` de profondeur croissante (comme le fait déjà
  `epub.buildNavList` pour l'`<ol>` imbriqué de `nav.xhtml`), et non plus
  être écrasé en un `<h2>` unique.
- Les marqueurs de sous-structure internes à une page (B/C/D/E/G en
  profondeur) doivent devenir des `<hN>` avec ancre à l'intérieur du même
  fichier xhtml, et obtenir chacun une entrée imbriquée dans `nav.xhtml`
  pointant vers cette ancre — **sans** multiplier le nombre de fichiers
  xhtml ni changer la granularité de récupération/cache par page.

## Design

### 1. Titres imbriqués selon `heading_path`

Dans `epub.buildChapterXhtml` (ou une fonction voisine dédiée), pour un
chapitre donné :

- Émettre un `<hN>` par segment de `chapter.heading_path`, N allant de 1 à
  `#heading_path`, dans l'ordre.
- Émettre ensuite le titre propre du chapitre (`chapter.title`) en
  `<h(#heading_path + 1)>`.
- Une feuille directe (`heading_path` vide) garde le comportement actuel :
  `chapter.title` seul, en `<h1>`.
- **Déduplication entre chapitres consécutifs** : pour éviter de répéter le
  même intitulé de section sur des dizaines de chapitres successifs (ex.
  tous les capitula de *Compendium theologiae* répétant "Opuscula
  theologica" et "Compendium theologiae"), un segment de `heading_path`
  n'est émis dans le xhtml d'un chapitre que s'il diffère du même rang dans
  le `heading_path` du chapitre précédent — même calcul de préfixe commun
  que celui déjà utilisé par `epub.buildNavList` (la variable `common`).
  Cette fonction de préfixe commun est donc partagée/réutilisée plutôt que
  dupliquée.
- Le niveau HTML `<hN>` est plafonné à `<h6>` (limite XHTML) ; au-delà,
  rester à `<h6>` pour les profondeurs supplémentaires — cas limite non
  rencontré en pratique (le catalogue ne descend pas aussi profond) mais à
  couvrir pour ne pas produire de balise invalide.

### 2. Détection de la sous-structure interne (parser.moon)

Nouvelle fonction pure et testable hors-ligne, aux côtés de
`parser.parseDocument` :

```
parser.parseStructure = (body) -> ...
```

- Parcourt `body` (le HTML déjà isolé par `parser.parseDocument`, donc déjà
  circonscrit entre l'en-tête et le pied de page) et repère, dans l'ordre du
  document, chaque `<DIV CLASS="[BCDEG]">(.-)</DIV>`.
- Construit une pile de niveaux par rang **relatif** (pas de rang fixe par
  lettre) : chaque nouveau marqueur ferme les niveaux ouverts de rang égal
  ou supérieur au sien, exactement comme le fait déjà `parser.parseCatalog`
  pour l'arbre du catalogue (réutilisation du même patron : rang implicite
  = position dans la séquence alphabétique B<C<D<E<G rencontrée, pas valeur
  absolue).
- Retourne un arbre `{ label, children }` où chaque nœud correspond à un
  marqueur, avec sa position (offset) dans `body` pour permettre à l'étape
  de rendu de localiser et transformer le `<DIV>` d'origine.
- Le tout premier `<DIV CLASS="G">` du corps continue d'être consommé comme
  titre de page par `parser.parseDocument` (comportement inchangé, il ne
  fait donc pas partie de l'arbre retourné par `parseStructure` — celle-ci
  s'applique au corps déjà amputé de ce G initial).
- Page sans marqueur interne (cas fréquent : opuscule tenant sur une seule
  page, ex. *De ente et essentia*) → `parseStructure` retourne une liste
  vide.

### 3. Rendu et TdM (epub.moon)

- `epub.buildChapterXhtml` utilise `parser.parseStructure` (ou reçoit sa
  sortie déjà calculée en amont) pour remplacer chaque `<DIV CLASS="[BCDEG]">
  texte</DIV>` repéré par `<hN id="sK">texte</hN>`, N poursuivant la
  numérotation du point 1 (donc en repartant de
  `#heading_path + 2` pour le premier marqueur interne, incrémenté à chaque
  niveau d'imbrication de la structure interne, plafonné à `<h6>`), et `sK`
  un identifiant déterministe (`s1`, `s2`, … dans l'ordre de rencontre au
  sein du chapitre).
- `epub.buildNav` reçoit, pour chaque chapitre, l'arbre retourné par
  `parseStructure` et ajoute, sous l'entrée `<li>` du chapitre, des `<li>`
  imbriqués pointant vers `content-i.xhtml#sK` — extension de
  `epub.buildNavList`, qui gère déjà l'imbrication pour `heading_path`.

### Flux de données

```
catalog.buildWork
  → parser.parseDocument (title, body)   [inchangé]
  → parser.parseStructure(body)          [nouveau]
epub.build
  → epub.buildChapterXhtml(chapter, structure, base_level)
  → epub.buildNav(title, chapters)       [étendu pour inclure la structure interne]
```

### Cas limites couverts

- Page sans structure interne : rendu inchangé, aucune entrée de TdM
  supplémentaire.
- `heading_path` vide (feuille directe) : titre seul en `<h1>`, structure
  interne éventuelle démarre en `<h2>`.
- Chapitres consécutifs partageant un préfixe de `heading_path` : segments
  communs non répétés dans le texte (mais toujours présents une fois dans
  `nav.xhtml`, comportement déjà correct de `buildNavList`).
- Profondeur totale (heading_path + structure interne) dépassant `<h6>` :
  plafonnée à `<h6>`.

## Tests

Étendre `spec/unit/parser_spec.lua` :

- Nouvelle fixture `document_sample_structured.html` (extrait réel, à partir
  d'un cas vérifié en ligne comportant plusieurs `DIV CLASS="C"` — type
  Contra Gentiles) : `parseStructure` retourne l'arbre attendu, avec labels
  et imbrication corrects.
- Nouvelle fixture couvrant un cas `D` + plusieurs `E` (type quaestio/
  articulus) : imbrication à deux niveaux.
- Cas page sans marqueur interne (réutilise `document_sample.html`
  existant) : `parseStructure` retourne une liste vide.
- Cas de rangs non contigus (seulement `B` puis `D`, sans `C` : type
  commentaire De anima, Liber → Lectio direct) : la pile de rang relatif
  imbrique correctement sans niveau fantôme pour `C`.

Pas de test réseau ni UI ajouté (cohérent avec le reste du plugin : seul
`parser.moon` est testé hors-ligne, `epub.moon`/`catalog.moon` restent de
l'orchestration non testée automatiquement, comme documenté dans le
README).
