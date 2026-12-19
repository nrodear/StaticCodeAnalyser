# Référence de configuration (`analyser.ini`)

🇬🇧 [English version](configuration.md) · 🇩🇪 [Deutsche Fassung](configuration_de.md)

Toutes les clés que l'outil lit dans `analyser.ini`, au même endroit. Le
fichier se trouve dans

```
%APPDATA%\StaticCodeAnalyser\analyser.ini
```

à côté de `ignore.txt`. Il est créé à la première utilisation ; un ancien
`repo.ini` est repris automatiquement. Toutes les clés sont facultatives —
une clé absente signifie la valeur par défaut indiquée ci-dessous.

**Les clés booléennes prennent `1` (activé) ou `0` (désactivé).** `True`,
`False` ou `yes` ne sont pas lus comme des nombres : la clé garde alors
sa valeur par défaut, sans message.

Le même fichier est lu par l'exécutable autonome, le plugin IDE et la ligne
de commande. Certaines clés portent leur consommateur dans leur nom
(`IdeProfile`, `IdeMinSeverity`) ; d'autres ne sont pas lues par les trois,
et leur ligne le dit (`IncludeTests`, `UsesCheck`, `OnlyNew`,
`[Baseline] File`, `[Scan] Dialect`). Les options de la ligne de commande
l'emportent sur le fichier, pour l'exécution où elles sont indiquées.

> SCA ne garde aucun réglage SonarQube : serveur, jeton et clé de projet
> relèvent de `sonar-scanner`, voir [sonarHowto_fr.md](../sonarHowto_fr.md).
> Les sections `[Sonar]` et `[SonarTokens]` des anciennes versions sont
> ignorées et peuvent être supprimées.

> reDelphix, les actions de code du plugin IDE, garde ses propres réglages
> dans `redelphix.ini`, à côté de ce fichier, et le crée avec un modèle
> commenté à la première utilisation. Avec la valeur par défaut
> `[UI] Language=auto`, les textes de reDelphix suivent la clé `Language`
> ci-dessous — voir
> [reDelphix/README.md](../reDelphix/README.md#sprache-und-redelphixini).


## `[Scan]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `Dialect` | String | _(vide)_ | Dialecte source sans option `--dialect` : `delphi` ou `fpc` (Lazarus/Free Pascal : collecte `*.pp`/`*.lpr`, apparie `.lfm`, defines FPC/LCL, saute les règles spécifiques Delphi SCA041/SCA129/SCA185). Vide = delphi. `auto` n'est compris que par la ligne de commande : de la racine de l'analyse vers le haut, le premier dossier contenant `*.dpr`/`*.dproj` ou `*.lpi`/`*.lpk` décide, Delphi l'emporte en cas d'égalité ; l'exécutable autonome traite `auto` comme delphi. L'option CLI et un scan de projet `.lpi`/`.lpk`/`.lpg` gagnent toujours ; l'interface bascule cette clé par clic droit sur la barre d'état. |

## `[Rules]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `Profile` | String | _(vide)_ | Profil de règles pour la ligne de commande et l'exécutable autonome. Vide = `default` (197 règles) ; le modèle écrit `Profile=default`. Outre les profils intégrés et les vôtres, un profil de `<racine du projet>\.sca\profiles.json` est un nom valide, voir [profiles_fr.md](profiles_fr.md#les-profils-fournis-par-le-projet). |
| `MinSeverity` | String | `hint` | Sévérité la plus basse signalée : `error`, `warning`, `hint`. |
| `MinConfidence` | String | `medium` | Seuil de confiance : `low` désactive le filtre, `medium` est la valeur livrée. |
| `EvidenceTiering` | Bool | `1` | Politique d'évidence « error = prouvé » : la sévérité de chaque résultat est plafonnée par la confiance du détecteur (high → `error` autorisé, medium → `warning` au plus, low → `hint` au plus). Mettre `0` pour retrouver le comportement d'avant 0.9.18, p. ex. pour des portes CI basées sur les anciens totaux d'erreurs. |
| `IdeProfile` | String | `ide-fast` | Profil utilisé par le plugin IDE. Reflété dans `Profile` à chaque exécution — sans l'écraser. |
| `IdeMinSeverity` | String | `hint` | Seuil de sévérité du plugin IDE, reflété de la même manière. |
| `EnableDetectorReviewFilter` | Bool | `0` | Outil de revue interne : ajoute l'entrée « Revue des détecteurs (1 résultat aléatoire par détecteur) » à la liste des sévérités. Seulement dans les builds compilés avec `DEBUG` ; les builds de release ignorent la clé. |

## `[Detectors]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `LeakyClasses` | String | _(vide)_ | Classes supplémentaires que SCA001 considère comme sujettes aux fuites, séparées par des virgules. |
| `ExcludeLeakyClasses` | String | _(vide)_ | Classes retirées de cette liste. |
| `OwnershipSinks` | String | _(vide)_ | Routines qui prennent la propriété d'un objet transmis (noms de routines simples, séparés par des virgules). Vide par défaut — voir DETECTORS. Candidats vérifiés sur le corpus (audit S4 2026-09-23) : `AddItem` (mORMot `TPdfDictionary`/`TPdfArray`), `Add` sur Alcinoe `TALXMLNodeList` / doublecmd `TDirectoryHotlist` / objets fpjson. ATTENTION : les noms agissent globalement — un nom listé supprime SCA001 pour TOUTE routine de ce nom ; c'est pourquoi le défaut reste vide. |
| `AutoDiscoverClasses` | Bool | `0` | Découvrir les classes sujettes aux fuites pendant l'analyse et les journaliser. |
| `CustomRulesFile` | String | _(vide)_ | Fichier YAML de règles personnalisées. |
| `FormatFunctions` | String | `Format,FormatUtf8,FormatString` | Fonctions de type `Format` pour la vérification des marqueurs (SCA005), séparées par des virgules. Une valeur **remplace** cette liste : citez aussi les trois valeurs par défaut si vous voulez les garder. |
| `MagicNumberTrivials` | String | `0,1,2,-1,10,100` | Nombres que SCA014 accepte sans constante nommée, séparés par des virgules. Une valeur **remplace** cette liste. |
| `IncludeTests` | Bool | `0` | Analyser aussi les répertoires de tests. Désactivé par défaut — les fixtures produisent du bruit. Exécutable autonome et plugin IDE seulement ; la ligne de commande utilise `--hide-test-fixtures` / `--show-test-fixtures`. |
| `UsesCheck` | Bool | `0` | Activer le détecteur coûteux de clauses `uses` inutilisées (SCA007). En ligne de commande, le profil `strict` (`--profile strict` ou `Profile=strict`) l'active indépendamment de cette clé ; l'exécutable autonome et le plugin IDE ne lisent que cette clé. |
| `MaxFileMB` | Integer | `5` | Les fichiers plus volumineux sont ignorés - par l'analyse et par les index inter-unités. |
| `LongMethodMaxBodyLines` | Integer | `50` | Seuil SCA012 : lignes de corps. |
| `LongMethodMaxStatements` | Integer | `30` | Seuil SCA012 : instructions. |
| `LongParamListMaxParams` | Integer | `5` | Seuil SCA013 : paramètres. |
| `DeepNestingMaxDepth` | Integer | `4` | Seuil SCA018 : profondeur d'imbrication. |
| `CyclomaticMax` | Integer | `10` | Seuil SCA022 : complexité de McCabe. |
| `CognitiveLimit` | Integer | `15` | Seuil SCA176 : complexité cognitive (l'imbrication pèse davantage que chez McCabe). |
| `MaxCaseBranches` | Integer | `10` | Seuil SCA091 : branches `case`. |
| `MaxLineLength` | Integer | `120` | Seuil de la règle sur la longueur de ligne (SCA062). La règle signale avec une confiance low ; elle n'apparaît donc qu'avec `[Rules] MinConfidence=low`. |
| `DuplicateBlockMinLines` | Integer | `8` | Taille minimale d'un bloc avant qu'une duplication soit signalée. |

## `[Components]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `ForbiddenClasses` | String | _(vide)_ | Classes de composants interdites dans toute DFM ; chaque utilisation est signalée comme SCA038. Séparées par des virgules, insensibles à la casse. Vide laisse la règle silencieuse. |

## `[Baseline]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `File` | String | _(vide)_ | JSON de référence. Un chemin relatif se résout par rapport au répertoire du projet ou du groupe, sinon par rapport à la racine de l'analyse ; la CLI se rabat sur le répertoire de travail si le fichier n'existe que là, et le signale. Vide = emplacement standard `.sca`. La ligne de commande ne lit cette clé qu'avec `--baseline-scan y`. |
| `OnlyNew` | Bool | `0` | N'afficher que les résultats absents de la base de référence. Exécutable autonome et plugin IDE seulement ; la ligne de commande utilise `--baseline` / `--baseline-scan`. |
| `PathInFingerprint` | Bool | `0` | Inclure le chemin relatif dans l'empreinte — distingue des fichiers homonymes dans des dossiers différents. |

**Une base de référence compte.** Le fichier contient une entrée par
résultat, et chaque entrée couvre au plus un résultat : deux entrées de
même empreinte couvrent deux résultats, un troisième est nouveau. Les
entrées s'appliquent en trois passes, chacune n'étant utilisée qu'une
fois : empreinte et hachage de contexte, puis le hachage de contexte seul,
puis l'empreinte seule. Là où un fichier a plus de résultats d'un type que
la base n'a d'entrées, les résultats en plus sont donc signalés comme
nouveaux.

**Les résultats hors d'une routine** ont une méthode vide, et la méthode
fait partie de l'empreinte. Une base écrite avant la v0.9.19 les reconnaît
encore par son hachage de contexte tant que les lignes autour sont
inchangées ; une base sans hachages de contexte les montre une fois comme
nouveaux.

### Quels seuils se réajustent sans invalider une base de référence

L'empreinte hache le message du résultat, et la plupart des règles à seuil
inscrivent la limite configurée dans ce message. Tourner un tel bouton
change donc l'*empreinte* de chaque résultat de cette règle sans changer
un seul résultat. Cinq des neuf seuils `[Detectors]` ci-dessus y
échappent, quatre non — le tableau dit lesquels, et le paragraphe qui
suit dit ce que le « Non » coûte réellement, c'est-à-dire moins qu'il
n'y paraît.

| Clé | Règle | L'empreinte survit-elle au réajustement ? |
|---|---|---|
| `[Detectors] LongMethodMaxBodyLines` | SCA012 | **Oui** |
| `[Detectors] LongMethodMaxStatements` | SCA012 | **Oui** |
| `[Detectors] DeepNestingMaxDepth` | SCA018 | **Oui** |
| `[Detectors] CyclomaticMax` | SCA022 | **Oui** |
| `[Detectors] CognitiveLimit` | SCA176 | **Oui** |
| `[Detectors] LongParamListMaxParams` | SCA013 | Non — mais voir plus bas, le hachage de contexte correspond généralement quand même |
| `[Detectors] MaxCaseBranches` | SCA091 | Non — mais voir plus bas, le hachage de contexte correspond généralement quand même |
| `[Detectors] MaxLineLength` | SCA062 | Non — mais voir plus bas, le hachage de contexte correspond généralement quand même |
| `[Detectors] DuplicateBlockMinLines` | SCA021 | Non — mais voir plus bas, le hachage de contexte correspond généralement quand même |

**Ce que les lignes « Non » veulent dire, et ce qu'elles ne veulent pas
dire.** Elles portent sur l'empreinte, et l'empreinte n'est qu'une des
deux sources de correspondance. Toute entrée d'une base de référence
écrite par la v0.9.8 ou une version plus récente porte aussi un *hachage
de contexte* (`contextHash`) sur les lignes de source autour du résultat,
et réajuster un seuil ne change que la formulation du message — ni la
ligne du résultat, ni le code alentour. Dans le cas normal ces résultats
continuent donc de correspondre et vous ne voyez rien. Ils apparaissent
une fois comme nouveaux quand le hachage de contexte ne peut pas aider :
sur une base de référence antérieure à la v0.9.8 (celles-là n'en portent
pas), quand le code à moins de trois lignes du résultat a changé lui
aussi, ou quand la base a été écrite avec l'autre réglage
`PathInFingerprint` (alors plus rien ne correspond, et l'exécution le
signale). Dans ces cas-là, réécrivez la base de référence
(`--write-baseline`, ou « Write baseline » dans l'interface et le plugin)
— en sachant qu'une réécriture accepte *tous* les résultats actuels, pas
seulement ceux acceptés auparavant. Ne réécrivez **pas** par précaution
au seul motif que vous avez tourné l'un de ces quatre boutons.

Cela fait des lignes « Oui » la promesse la plus forte, non la plus
faible : elles tiennent même quand le hachage de contexte ne correspond
*pas*, car pour ces cinq clés aucun nombre du message n'entre dans
l'empreinte. Changer `CyclomaticMax` change quels résultats sont
*signalés*, jamais lesquels votre base de référence *accepte* déjà.

Le seul cas que les cinq clés exemptées ne savent pas distinguer : pour
SCA012, SCA018, SCA022 et SCA176, deux méthodes homonymes d'un même
fichier — surcharges, ou le même nom dans deux classes d'une unité —
partagent une même empreinte. Chacune garde sa propre entrée de référence,
le compte reste donc juste ; seulement, les entrées ne disent pas quelle
méthode est laquelle. Sur le corpus de référence de 783 105 résultats cela concerne **183 à 185 résultats sur 37 990
(0,49 %) avec `PathInFingerprint=1`**, et **environ 1 450 (3,8 %) dans le
mode par défaut**, où le jeton de fichier est le nom de fichier nu et où
des fichiers homonymes dans des dossiers différents le partagent (le
corpus contient quatre copies de certaines unités JVCL et six d'une unité
CEF4Delphi). Les deux nombres valent par dépôt. L'écart du premier vient
de l'heuristique de noms de méthodes utilisée pour le compter, voir le
CHANGELOG.

Les quatre autres règles ont été écartées à dessein, non par oubli.
Retirer les nombres de *leurs* messages fusionnerait des résultats que
rien d'autre ne distingue — mesuré sur le même corpus et dans le même
mode de chemin, SCA013 perdrait 455 de ses 10 099 identités (4,5 %, neuf
fois le taux des cinq clés exemptées, parce que les surcharges diffèrent
précisément par le nombre de paramètres qui disparaîtrait) et SCA091 621
sur 1 944 (31,9 %, parce que cette règle ne retient aucun nom de méthode
et que son message est identique partout ailleurs). Dans le mode par
défaut l'écart de SCA013 se referme à 4,4 % contre 3,8 % — là,
l'argument repose sur la raison structurelle plutôt que sur le taux.

## `[Score]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `GradeBMax` | Integer | `50` | Score maximal donnant la note B. |
| `GradeCMax` | Integer | `200` | Score maximal donnant la note C. |
| `GradeDMax` | Integer | `500` | Score maximal donnant la note D ; au-delà, la note est E. |

## `[UI]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `Language` | String | `en` | Langue de l'interface : `de`, `en`, `fr`. Vide ou inconnue = anglais. reDelphix suit cette clé tant que son propre `redelphix.ini` n'en décide pas autrement (voir plus haut). |
| `Theme` | String | `system` | Thème de l'exécutable autonome : `system` (suivre Windows), `light`, `dark`. |
| `Element.<Nom>` | Bool | `1` | **Coupe-circuit par élément d'interface du plugin IDE.** `0` désactive exactement cet élément sans désinstaller — pour le cas où l'un d'eux perturbe l'IDE. Prend effet après un redémarrage de l'IDE ; les éléments ignorés sont signalés en sortie de débogage (préfixe `SCA-UI`). Noms valides : `SharedUiHooks`, `DockForm`, `LineHighlighter`, `EditorBulb` (ampoule avec les actions du résultat sur la ligne du curseur ; elle reçoit ses événements d'éditeur de `LineHighlighter`, donc `LineHighlighter=0` la désactive aussi), `AnnotationOverlay`, `WatchMode`, `WarmUpCaches`, `ViewMenuItem`, `EditorContextMenu`, `EditorContextActions` (actions de code sans résultat dans le menu contextuel de l'éditeur, section plate sous les actions du résultat avec l'en-tête désactivé « Actions de code » ; les actions du résultat restent ; sans `EditorContextMenu`, sans effet), `OptionsPageSCA`, `FindingsProperties`, `AboutBox`, `ToolsMenuItem`, `CompilerMessages` (activé par défaut comme tous les éléments depuis le 2026-12-19 ; `Element.CompilerMessages=0` le désactive : après chaque compilation, il lit les messages du compilateur avec un numéro H/W dans la fenêtre Messages et propose des aides d'édition dans l'ampoule et le menu contextuel de l'éditeur — H2443 ajoute l'unité au début de la clause uses de la section, H2164 supprime la variable locale inutilisée, W1010 ajoute `reintroduce` (et `override` seulement si le type de base, dans le même fichier, a une méthode virtuelle de même signature), W1035 initialise `Result` au début de la fonction, W1036 la variable locale au début de la routine, W1000 ne remplace une routine obsolète qu'avec une preuve (TThread.Resume -> Start comme SCA113, ou `deprecated 'use X'` avec les deux routines de même signature dans le même fichier ; sinon une entrée désactivée affiche le texte de la directive), H2219 supprime une méthode privée inutilisée avec son corps, W1050 transforme `C in [...]` en `CharInSet(C, [...])` (en ajoutant `System.SysUtils` si elle manque), H2077 supprime une affectation dont la partie droite est un littéral, W1057/W1058 rendent explicite une conversion de chaîne simple `X := Y;` ; les entrées qui changent le comportement sont signalées ; pour les avertissements dont l'identifiant est établi, le menu contextuel (jamais l'ampoule) propose « Supprimer cet avertissement sur cette ligne » avec `{$WARN <id> OFF}` / `{$WARN <id> DEFAULT}` (désactivé pour W1035 dans une routine locale ou une méthode anonyme : le compilateur les vérifie avec la routine englobante et y ignore la directive). Le même remplacement proposé par SCA et par le compilateur n'apparaît qu'une fois. Les messages du compilateur ne deviennent jamais des constats — ni liste, ni SARIF, ni baseline, ni comptage. Si le fichier a changé et que la ligne ne peut pas être retrouvée avec certitude, seule l'entrée désactivée « Message du compilateur obsolète - recompiler » apparaît. Les instances de test le forcent même contre `=0` dans l'ini via la variable d'environnement `SCA_COMPILER_MESSAGES=1` dans le processus de l'IDE). `PackageWizard` n'est délibérément pas désactivable — il porte le démontage de tous les autres. L'exécutable autonome ignore ces clés. |
| `ClipboardOnClick` | Integer | `1` | Ce qu'un clic sur une ligne copie : `1` rien, `2` mini-ticket Jira, `3` invite Markdown. |
| `EditorColorScheme` | String | `default` | Palette de la bande de marqueurs de l'éditeur et de la barre de titre de la surimpression. |
| `OverlayPosition` | String | `below` | Ancrage de la surimpression au survol par rapport à la ligne du résultat. `below` (par défaut) commence une ligne en dessous, en début de ligne ; `sameline` recouvre la ligne du résultat. |
| `OverlayShowOnHover` | Bool | `0` | Afficher la surimpression au survol plutôt qu'au clic. |
| `EditorBulbMode` | String | `paint` | Comment le plugin IDE affiche l'ampoule sur la ligne du curseur : `paint` la dessine dans la gouttière comme les marqueurs de constats (défilement fluide même avec une carte graphique faible) ; `window` utilise la petite fenêtre enfant des versions jusqu'à 0.9.19.2 - pour comparer ou si le dessin pose problème. Toute autre valeur signifie `paint`. Un clic ou un clic droit sur l'ampoule dessinée ouvre son menu ; sous Delphi 12, le clic place aussi le curseur sur cette ligne (l'éditeur ne laisse pas un plugin l'absorber), pas sous Delphi 13. Prend effet après un redémarrage de l'IDE. |
| `EditorBulbAlways` | Bool | `1` | Avec `EditorBulbMode=paint` : `1` dessine l'ampoule sur **chaque** ligne visible dont le constat ou le message du compilateur peut avoir une aide d'éditeur (décidé par règle ou par numéro de message, à faible coût, sans analyse syntaxique), pas seulement sur la ligne du curseur. Le clic vérifie si une aide s'applique vraiment : le menu montre alors les aides, ou "Aucune action pour cette ligne". Un clic sur l'ampoule d'une autre ligne place le curseur au début de cette ligne et ouvre son menu. Les actions de code sans message (actions de contexte) restent sur la ligne du curseur. `0` = ampoule seulement sur la ligne du curseur, comme avant (arrêt d'urgence). L'ampoule prend la couleur du message le plus grave avec aide sur sa ligne (erreur, avertissement, indication), dans le schéma de couleurs des marqueurs de constats (`EditorColorScheme`) ; jaune sans message. Les ampoules des autres lignes suivent les lignes de la dernière analyse ou compilation, comme le menu contextuel. Prend effet après un redémarrage de l'IDE. |
| `DpccKnowledge` | Bool | `1` | Avec l'élément `CompilerMessages` activé (par défaut) et le plugin DelphiCodeCompletion (dpcc) dans la même IDE **32 bits** : pour **E2003** (identificateur non déclaré ; reconnu dans les textes de message allemands, anglais et français), l'ampoule apparaît sur la ligne et demande à dpcc quelles unités déclarent l'identificateur (attente de 250 ms au plus ; après chaque compilation, le plugin interroge d'avance jusqu'à 50 identificateurs). Le menu propose « Ajouter l'unité X à la clause uses » pour 5 unités au plus dans l'ordre de dpcc (projet, chemin de recherche, bibliothèque, paquet de l'IDE), avec une entrée désactivée pour le reste s'il y en a plus ; les unités déjà présentes dans la clause uses de la section sont omises. Sur une ligne de l'interface, une unité qui ne figure que dans la clause uses de l'implementation reçoit à la place « Déplacer l'unité X de la clause uses de l'implementation vers celle de l'interface ». Tant que dpcc indexe encore, une entrée désactivée le signale. dpcc ne connaît pas les unités qui n'existent qu'en `.dcu`. Sans dpcc, dans l'IDE 64 bits ou avec `0`, rien ne change. Après trois appels échoués en cinq minutes, le plugin cesse d'interroger jusqu'au prochain démarrage de l'IDE. Prend effet après un redémarrage de l'IDE. |
| `OverlayTextOnly` | Bool | `0` | Remplacer la fenêtre de surimpression par un conseil transparent sur une ligne. |

## `[Silent]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `Enabled` | Bool | `1` | Affiche l'entrée « Analyser le fichier courant (silencieux) » dans le menu contextuel de l'éditeur du plugin IDE : elle analyse le fichier en cours d'édition et marque les résultats dans l'éditeur sans ouvrir la fenêtre ancrable. `0` masque l'entrée. Aussi sur la page d'options du plugin. |

## `[Diagnostics]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `EditorPerfLog` | Bool | `0` | **Journal de performance du plugin IDE dans l'éditeur de code** - pour le cas où le défilement ou l'ampoule semblent lents sur une machine donnée. `1` écrit `editor-perf.log` à côté de `analyser.ini` (`%APPDATA%\StaticCodeAnalyser\`). Prend effet **sans redémarrer l'IDE** : le plugin vérifie l'horodatage de `analyser.ini` au plus toutes les 3 secondes - on l'active, on fait défiler, on le désactive. Chaque ligne porte l'identifiant du processus (`pid=`) : deux IDE peuvent écrire dans le même fichier, le rapport les sépare. Contenu : un en-tête par session (réécrit en `session=resume` si le fichier a été supprimé ou a tourné pendant la session ; Windows, CPU et cœurs, carte graphique avec résolution et fréquence par affichage, DPI par moniteur, version de l'IDE, thème, police de l'éditeur, éléments d'interface activés) ; des lignes individuelles (`EVT`) pour chaque événement à partir de `EditorPerfLogThresholdMs` - passe de dessin de l'éditeur (`paint`, temps réel IDE compris), temps propre du plugin (`paint.own`, `paint.deco`), défilement (`scroll`), ampoule (`bulb.update`, `bulb.plan`, `bulb.dcc`, `bulb.place` - déplacer la fenêtre ou, avec `EditorBulbMode=paint`, faire redessiner l'ancienne et la nouvelle ligne -, `bulb.paint` pour le dessin, `bulb.menu`, `caret`), overlay au survol (`overlay.show`), redessins complets demandés par le plugin (`invalidate`), mise en page de l'indication (`hint.fit` avec succès/échec du cache) - avec le **nom** du fichier (jamais un chemin), la ligne, le nombre de lignes du tampon et le nombre de résultats/aides quand il est connu ; une ligne pour l'écart entre deux passes de dessin (`frame`) seulement à partir de 50 ms ; et toutes les 5 secondes un résumé par type d'événement (`SUM` : nombre, moyenne, p95, max, somme), pour voir aussi les nombreux petits coûts. Aucun texte source. À 10 Mo le fichier devient `editor-perf.log.prev`. Avec `0` le plugin ne compare qu'une valeur de minuterie. Analyse avec `python tools/editor_perf_report.py editor-perf.log`. |
| `EditorPerfLogThresholdMs` | Integer | `4` | À partir de combien de millisecondes un événement obtient sa propre ligne dans `editor-perf.log`. `0` écrit chaque événement (gros fichier) ; une valeur négative vaut `4`. Les résumés comptent toujours tous les événements. |

## `[Repo]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `BaseBranch` | String | _(vide)_ | Branche de référence pour « Branch-Changes ». Vide = détection automatique. |
| `IncludeWorkingTree` | Bool | `1` | Inclure les modifications non validées dans le diff. |

## `[Paths]`

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `GitExe` | String | _(vide)_ | Chemin vers `git.exe`. Vide = recherche dans `PATH`. |
| `SvnExe` | String | _(vide)_ | Chemin vers `svn.exe`. Vide = recherche dans `PATH`. |


## `[Editor]` — comment un résultat s'ouvre (exécutable autonome uniquement)

Le plugin IDE saute directement à l'emplacement via la ToolsAPI et ignore
cette section - à une exception près : les résultats dans les fichiers
`.dproj`/`.groupproj` (règles SCA211/SCA212/SCA216). L'IDE ne sait les
charger que comme projet ; le plugin les ouvre donc dans `ExternalEditor`
s'il est défini, sinon dans le programme que Windows utilise pour les
fichiers `.txt`. L'exécutable autonome affiche les résultats dans `.dpr`,
`.dpk`, `.dproj` et `.groupproj` dans sa visionneuse de texte intégrée si
aucun éditeur externe n'est défini ; l'IDE Delphi les chargerait comme
projet.

| Clé | Type | Défaut | Signification |
|---|---|---|---|
| `ExternalEditor` | String | _(vide)_ | Chemin complet vers un éditeur. S'il est défini, il ouvre **tous** les types de fichiers — y compris `.dfm` — et l'IDE Delphi n'est plus sollicité. |
| `ExternalEditorArgs` | String | `-g "%file%:%line%"` | Arguments. Marqueurs : `%file%`, `%line%`, `%col%`, `%dir%`, `%%`. La valeur par défaut correspond à Visual Studio Code. L'EDI Lazarus n'accepte qu'un nom de fichier - utiliser `%file%` ; il ne peut pas sauter à la ligne. |
| `DfmTarget` | String | `ide` | Ce qu'ouvre un résultat `.dfm` lorsqu'aucun éditeur externe n'est défini : `ide` ou `viewer` (visionneuse de texte intégrée, qui atteint la ligne de façon fiable). |

## Écrit automatiquement — ne pas modifier

Ces sections sont maintenues par l'application. Une modification manuelle ne
tient pas ; la prochaine fermeture de la fenêtre les écrase.

| Section | Clés | Écrit par |
|---|---|---|
| `[Window]` | `Left`, `Top`, `Width`, `Height`, `Maximized` | exécutable autonome, à la fermeture |
| `[FindingsPropertiesPanel]` | `Left`, `Top`, `Width`, `Height` | plugin IDE, à la fermeture |

## `[PathOverrides]`

Écarte ou reclasse les résultats selon le chemin : le code tiers, généré ou
de test reste dans l'analyse sans affaiblir le profil. La section n'est lue
que dans `analyser.ini` sous `%APPDATA%\StaticCodeAnalyser\` (EXE autonome,
plugin IDE et CLI) ; il n'existe pas de copie par dépôt.

Chaque ligne s'écrit `<glob> = <action>` :

- **Glob :** comparé au chemin **complet et absolu** du fichier du résultat,
  sans tenir compte de la casse ; `\` et `/` sont équivalents, `*` comme `**`
  traversent les dossiers. Commencez le motif par `**\` - un motif relatif
  comme `third_party\**` ne correspond jamais.
- **Action :** `drop:*` (écarter tous les résultats), `drop:KindA,KindB`
  (seulement ces types), `severity:hint:<types>`, `severity:warn:<types>`,
  `severity:error:<types>` (`<types>` = `*` ou une liste séparée par des
  virgules). Les types sont les noms de règle qu'accepte aussi
  `// noinspection`, par exemple `MagicNumber`.
- La première ligne qui correspond l'emporte. Une ligne avec une autre
  valeur (par exemple `third_party=hint`) est ignorée sans message.

```ini
[PathOverrides]
**\third_party\** = severity:hint:*
**\generated\**   = drop:*
**\legacy\**      = drop:MagicNumber,BeginEndRequired
```

Les erreurs de lecture (`FileReadError`) ne sont jamais écartées. Les
résultats abaissés sont exclus de l'export Sonar, sauf avec
`--sonar-keep-downgraded`.

---

_Clés relevées par un balayage de **tous** les lecteurs de l'INI de
l'arborescence (`uRepoSettings`, `uAppTheme`, `uEditorCommand`,
`uCognitiveComplexity`, `uUiElementRegistry`, …). Si vous ajoutez une clé,
ajoutez-la ici — il n'existe pas encore de générateur pour cette page._
