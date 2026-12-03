# HabitFlow — direction artistique et design system

Refonte de l'interface de la version 1.9 : état des lieux, intention, puis
règles du design system (`Sources/DesignSystem/`) et leur application aux
écrans.

## 1. État des lieux (avant la refonte)

L'interface était déjà native et sobre, mais sans langage commun.

| Constat | Exemples |
| --- | --- |
| Couleurs codées en dur, sans rôle | `.orange` pour un avertissement, une série et un dépassement ; `.yellow` pour les badges ; `.cyan` pour les jokers ; `.green`/`.red` pour l'état des notifications |
| Accent incohérent | L'accent choisi dans les réglages suivait les boutons, mais pas toujours les anneaux ni les cartes |
| Texte blanc illisible | Boutons remplis de la couleur de l'habitude, en blanc même sur l'ambre ou le turquoise (contraste de 2 à 2,5:1) |
| Trois styles de bouton concurrents | `.borderedProminent`, `.bordered` teinté, et des boutons dessinés à la main avec rayons de 12, 14 ou 16 |
| Dégradés décoratifs | Carte « Ton année » à trois couleurs, résumé du mois bleu-violet, minuteur à double dégradé, anneau en dégradé avec halo |
| Espacements et rayons dispersés | Marges de 6, 10, 12, 14, 16, 18, 20 et 22 ; rayons de 5, 10, 12, 13, 14, 16, 18, 20, 24 et 26 |
| Polices au cas par cas | Mélange de styles système et de tailles fixes ; chiffres tantôt arrondis, tantôt non |
| Zones tactiles trop petites | Pastilles d'accent de 28 points, chevrons du calendrier de 34, bouton plein écran du minuteur de 34 |
| Fond « gris froid » | `systemGroupedBackground` partout, sans personnalité |

## 2. Intention

**« Papier et sauge ».** HabitFlow est un carnet que l'on ouvre chaque jour.
L'interface doit être calme, lisible d'un coup d'œil, et laisser la place aux
habitudes de l'utilisateur, qui apportent leur propre couleur.

Principes :

1. **L'action du jour d'abord.** Chaque écran a une information principale
   (ce qui reste à faire, la série, le temps restant), affichée en grand.
2. **Une seule couleur d'accent.** Celle choisie dans les réglages. Les
   couleurs d'habitude servent d'identité (icône, coche, graphique) ; les
   couleurs sémantiques servent uniquement à signaler un état.
3. **La profondeur par la matière, pas par l'ombre.** Fond légèrement chaud,
   cartes claires cernées d'un filet fin. Les ombres sont réservées aux
   cartes partageables, qui flottent au-dessus de l'écran.
4. **Le verre là où il a du sens.** Liquid Glass (iOS 26) seulement sur ce
   qui flotte : bandeau d'enchaînement, commandes du minuteur. Les barres de
   navigation et d'onglets natives l'obtiennent d'elles-mêmes.
5. **Les chiffres sont la signature.** SF Pro Rounded est réservée aux
   valeurs chiffrées ; tout le reste est en SF Pro.
6. **Rien d'animé pour rien.** Animations courtes, sans rebond appuyé, et
   remplacées par un fondu avec « Réduire les animations ».

## 3. Palette (`Colors.swift`)

Toutes les couleurs sont dynamiques (clair / sombre). Contrastes calculés
selon WCAG 2.1.

| Rôle | Clair | Sombre | Usage |
| --- | --- | --- | --- |
| `canvas` | `#F5F4EF` | `#0E100E` | Fond des écrans, listes et formulaires |
| `surface` | `#FFFFFF` | `#1A1D1A` | Cartes, widgets |
| `sunken` | `#ECEBE5` | `#252925` | Pistes de progression, puces, boutons neutres |
| `hairline` | `#E2E0D8` | `#2D322D` | Filet des cartes, séparateurs |
| `success` | `#2E7D61` | `#5CC59A` | Hausse, notifications actives |
| `warning` | `#A8620F` | `#F2A848` | Limite dépassée, échec de sauvegarde, pause |
| `danger` | `#C23B33` | `#FF7A70` | Refus, suppression |
| `info` | `#2F67D8` | `#7AA5FF` | Jokers, information |
| `ember` | `#BE521C` | `#FF8D52` | Séries (flamme) |
| `gold` | `#B07D0A` | `#F5C34B` | Badges (icônes uniquement) |
| `onAccent` | blanc | `#0E100E` | Texte posé sur l'accent |

Accents proposés (réglages) : sauge `#2E7D61`/`#5CC59A`, bleu, violet,
orange, rose. Chacun est plus profond en clair et plus lumineux en sombre ;
tous atteignent au moins 4,5:1 avec le texte posé dessus et avec les
surfaces.

Mesures :

- texte secondaire système sur `canvas` : 5,6:1 en clair, 8,2:1 en sombre ;
- sémantiques sur `surface` : de 4,6 à 5,3:1 en clair, de 6,7 à 8,5:1 en sombre.

Les textes utilisent les styles hiérarchiques du système (`.primary`,
`.secondary`, `.tertiary`), qui suivent « Augmenter le contraste ».

**Texte sur la couleur d'une habitude.** `Color.readable(onHex:)` choisit
blanc tant qu'il atteint 3:1 (texte en gras de 17 points), encre sinon. Avec
les dix couleurs proposées, le turquoise, l'orange et l'ambre passent à
l'encre ; les autres restent en blanc, de 3,4 à 5,1:1.

## 4. Typographie (`Tokens.swift`)

Tout passe par les styles de texte du système, donc tout suit Dynamic Type,
sauf le chiffre-héros (taille fixe, réduite par `minimumScaleFactor`).

| Jeton | Style | Usage |
| --- | --- | --- |
| `hfHero` | 64 pt, Rounded, gras | Jours sans craquer, temps restant, quantité |
| `hfDisplay` | Large Title, Rounded, gras | « 3 sur 5 » du jour, badges débloqués |
| `hfMetric` | Title 2, Rounded, gras | Valeur d'une carte |
| `hfMetricSmall` | Headline, Rounded, demi-gras | Valeur d'une colonne ou d'une ligne |
| `hfSectionTitle` | Title 3, demi-gras | Titre de section |
| `hfCardTitle` | Headline | Titre de carte, boutons |
| `hfRowTitle` | Body, medium | Nom d'une habitude |
| `hfLabel` | Subheadline, demi-gras | Libellés d'action, puces |
| `hfSupporting` | Subheadline | Texte d'accompagnement |
| `hfCaption` | Caption | Détails d'une ligne |
| `hfOverline` | Footnote, demi-gras | Titre de groupe (« Matin ») |
| `hfFootnote` | Caption 2 | Explications sous un graphique |

## 5. Espacements, rayons, mouvement (`Tokens.swift`)

- **Espacements** sur une grille de 4 : `xxs` 4, `xs` 8, `s` 12, `m` 16,
  `l` 20, `xl` 24, `xxl` 32.
- **Mise en page** :
  - marge latérale de 16 (alignée sur les grands titres) ;
  - 28 entre sections, 12 entre un titre et son contenu ;
  - 16 dans une carte ;
  - zone tactile minimale de 44.
- **Rayons**, toujours en courbe continue : `xs` 6 (cases), `s` 10 (cases du
  calendrier, champs), `m` 14 (boutons), `l` 22 (cartes).
- **Mouvement** :
  - `Motion.quick` (0,22 s) pour un appui ou une coche ;
  - `Motion.standard` (0,32 s) pour un changement d'état ;
  - `Motion.progress` (0,45 s) pour un anneau ou une barre.
  - `Motion.animate` et `.motion(_:value:)` remplacent `withAnimation` et
    `.animation` : avec « Réduire les animations », un fondu de 0,15 s.

## 6. Composants (`Components.swift`)

| Composant | Rôle |
| --- | --- |
| `cardBackground()` | Carte : `surface`, filet `hairline`, rayon 22 |
| `floatingSurface()` | Élément flottant : Liquid Glass (iOS 26), matériau avant |
| `themedList()` | Fond `canvas` pour les `List` et `Form` natifs |
| `PrimaryButtonStyle` | Action principale ; `.habit(hex)` pour la couleur d'une habitude, `compact` pour un bandeau |
| `SecondaryButtonStyle` | Action secondaire teintée |
| `NeutralButtonStyle` | Action neutre ou réversible (« J'ai craqué », « − ») |
| `PressableStyle` | Carte ou icône touchable : enfoncement à 98 % |
| `ToolbarIcon` | Icône de barre d'outils, 44 × 44 |
| `SettingsLabelStyle` | Icône de réglage dans un carré de couleur, comme l'app Réglages |
| `FilterChip`, `Pill`, `StreakPill` | Filtres, pastilles d'état, série |
| `InlineMessage` | Information, réussite, avertissement, erreur ; toujours une icône en plus de la couleur |
| `ProgressRing`, `ProgressBar` | Progression, couleur pleine sur piste `sunken` |
| `StatCard`, `MetricColumn`, `MetricDivider` | Chiffres clés |
| `EmptyStateView` | État vide avec action facultative |
| `SectionHeader`, `GroupLabel` | Titres de section (trait `isHeader` pour VoiceOver) |
| `HabitIcon` | Icône d'habitude sur fond teinté |
| `ShareCard` | Identité des images partagées : encre `#13221C`, chiffres sauge |

## 7. Écrans

Tous les écrans ont été repris sur ces jetons. Ni parcours ni règle métier
n'ont changé.

- **Onglets** :
  - icônes homogènes (`checkmark.circle`, `square.grid.2x2`, `chart.bar`),
    remplies automatiquement par iOS ;
  - le bandeau de stockage de secours devient un `InlineMessage`.
- **Aujourd'hui** :
  - la ligne de résumé devient une carte d'en-tête : grand « 3 sur 5 »,
    phrase d'état (« Encore 2 habitudes à faire », « Journée accomplie »),
    série et anneau ;
  - une habitude faite passe au second plan (nom et icône atténués), pour
    que l'œil aille vers ce qui reste ;
  - filtres en `FilterChip`, groupes « Matin, Midi… » en `GroupLabel` ;
  - le bandeau d'enchaînement flotte en verre.
- **Habitudes** :
  - effectif dans les titres de section ;
  - pastilles « En pause » et compteur de période ;
  - créneau horaire affiché ;
  - icône désaturée pour une habitude en pause.
- **Fiche d'une habitude** :
  - en-tête avec grande icône, fréquence, pastilles (pause, créneau) ;
  - toutes les actions passent par les trois styles de bouton, avec texte
    lisible sur la couleur de l'habitude ;
  - barres de progression homogènes ;
  - statistiques en `MetricColumn`, la série en couleur de flamme ;
  - heatmap et légende sur la palette, jour courant cerclé en encre plutôt
    qu'en couleur.
- **Éditeur, journal, programmes** : formulaires natifs sur le fond de
  l'app ; message de validation en avertissement ; icône agrandie.
- **Progrès** :
  - bandeau « Ton année » en couleur pleine ;
  - raccourcis Badges et Bilan en cartes touchables ;
  - barres du graphique arrondies sans dégradé ;
  - comparaison mois par mois avec écarts en succès ou avertissement.
- **Calendrier** :
  - jours sans activité transparents ;
  - jour sélectionné cerclé en encre ;
  - texte d'un jour complet en `onAccent`.
- **Badges, bilan, résumés** :
  - or réservé aux badges ;
  - cartes partageables « encre et sauge », reconnaissables hors de l'app ;
  - boutons de partage en action principale.
- **Minuteur plein écran** :
  - fond d'encre et un seul halo de la couleur de l'habitude, plus fort
    pendant la session ;
  - anneau plein, sans dégradé ni halo ;
  - commandes en verre.
- **Séance** : boutons du système, texte lisible sur la couleur de
  l'habitude, compteur de répétitions dans la couleur de l'habitude.
- **Réglages** :
  - icônes de rubrique façon Réglages ;
  - pastilles d'accent de 44 points de haut ;
  - aperçu de l'icône de l'app dans « À propos » ;
  - échec de sauvegarde signalé par une icône.
- **Widgets** : surfaces, pistes, sauge et flamme repris de la palette
  (`WidgetPalette`).

## 8. Accessibilité

- Zones tactiles d'au moins 44 points sur toutes les commandes reprises
  (pastilles d'accent, jours de la semaine, chevrons, ajustements de séance,
  humeurs).
- Titres de section marqués `isHeader` pour la navigation VoiceOver par
  titres.
- Icônes décoratives masquées de VoiceOver. Cartes chiffrées regroupées en
  un seul élément lisible (« 3 sur 5 habitudes faites. Encore 2… »).
- L'état n'est jamais porté par la couleur seule : icône et texte
  accompagnent chaque couleur sémantique.
- Dynamic Type partout, sauf le chiffre-héros, borné et réductible. Noms
  d'habitude sur deux lignes au lieu d'être tronqués à une.
- « Réduire les animations » : déplacements et ressorts remplacés par un
  fondu.

## 9. Limites connues

- Le rendu n'a pas pu être vu sur un appareil ni dans un simulateur : la
  compilation iOS se fait uniquement sur Codemagic. Les contrastes sont
  calculés, pas mesurés à l'écran.
- Les widgets ignorent l'accent choisi dans les réglages (ils n'y ont pas
  accès) et restent en sauge.
- Le chiffre-héros (64 points) ne grandit pas avec Dynamic Type ; il se
  réduit si la place manque.
