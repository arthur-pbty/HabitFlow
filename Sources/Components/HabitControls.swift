import SwiftUI

struct WeekdaySelector: View {
    @Binding var selection: Set<Weekday>

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Weekday.mondayFirst) { day in
                let isSelected = selection.contains(day)
                Button {
                    if isSelected {
                        selection.remove(day)
                    } else {
                        selection.insert(day)
                    }
                    Haptics.selection()
                } label: {
                    Text(day.letter)
                        .font(.hfLabel)
                        .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
                        .frame(width: 40, height: 40)
                        .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.sunken), in: Circle())
                        .frame(maxWidth: .infinity, minHeight: Design.minTapSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct ColorPalettePicker: View {
    @Binding var selectedHex: String

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 10),
        count: 5
    )

    private var customColorBinding: Binding<Color> {
        Binding {
            Color(hex: selectedHex)
        } set: { newColor in
            guard let hex = newColor.hexString else { return }
            selectedHex = hex
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(HabitColor.palette) { color in
                    let isSelected = selectedHex.caseInsensitiveCompare(color.hex) == .orderedSame
                    Button {
                        selectedHex = color.hex
                        Haptics.selection()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color(hex: color.hex))
                                .frame(width: 32, height: 32)
                            if isSelected {
                                Circle()
                                    .strokeBorder(Color(hex: color.hex), lineWidth: 2.5)
                                    .frame(width: 40, height: 40)
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: Design.minTapSize)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(color.name)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            Divider()

            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: Radius.xs + 2, style: .continuous)
                    .fill(Color(hex: selectedHex))
                    .frame(width: 30, height: 30)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.xs + 2, style: .continuous)
                            .strokeBorder(Palette.hairline, lineWidth: 1)
                    }

                ColorPicker(
                    "Couleur personnalisée",
                    selection: customColorBinding,
                    supportsOpacity: false
                )
                .font(.hfSupporting)

                Spacer(minLength: 4)

                Text(selectedHex.uppercased())
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct HabitSymbol: Identifiable, Hashable {
    let name: String
    let keywords: String

    var id: String { name }
}

struct SymbolPickerView: View {
    @Binding var selectedSymbol: String
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""

    private var filteredSymbols: [HabitSymbol] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return Self.symbols }
        let terms =
            query
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .split(separator: " ")
            .map(String.init)
        return Self.symbols.filter { symbol in
            let haystack = "\(symbol.name) \(symbol.keywords)"
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 54, maximum: 64), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if filteredSymbols.isEmpty {
                    ContentUnavailableView(
                        "Aucune icône",
                        systemImage: "magnifyingglass",
                        description: Text("Essayez un autre mot, par exemple « course », « eau » ou « lecture ».")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(filteredSymbols) { symbol in
                                symbolButton(symbol.name)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(Design.background.ignoresSafeArea())
            .navigationTitle("Choisir une icône")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Rechercher une icône")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func symbolButton(_ symbol: String) -> some View {
        let isSelected = symbol == selectedSymbol
        return Button {
            selectedSymbol = symbol
            Haptics.selection()
            dismiss()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
                .frame(width: 52, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.sunken))
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension SymbolPickerView {
    static let symbols: [HabitSymbol] = [
        // Mouvement et sport
        HabitSymbol(name: "figure.walk", keywords: "marche promenade pied"),
        HabitSymbol(name: "figure.run", keywords: "course running jogging"),
        HabitSymbol(name: "figure.hiking", keywords: "randonnée marche montagne"),
        HabitSymbol(name: "figure.yoga", keywords: "yoga étirement relaxation"),
        HabitSymbol(name: "figure.cooldown", keywords: "étirement cool down"),
        HabitSymbol(name: "figure.strengthtraining.traditional", keywords: "musculation force sport"),
        HabitSymbol(name: "figure.strengthtraining.functional", keywords: "musculation fonctionnel sport"),
        HabitSymbol(name: "figure.core.training", keywords: "gainage abdos sport"),
        HabitSymbol(name: "figure.indoor.cycle", keywords: "vélo intérieur sport"),
        HabitSymbol(name: "figure.outdoor.cycle", keywords: "vélo extérieur sport"),
        HabitSymbol(name: "figure.pool.swim", keywords: "natation piscine nager"),
        HabitSymbol(name: "figure.rower", keywords: "rameur aviron sport"),
        HabitSymbol(name: "figure.dance", keywords: "danse sport"),
        HabitSymbol(name: "figure.boxing", keywords: "boxe sport"),
        HabitSymbol(name: "figure.martial.arts", keywords: "arts martiaux judo karaté"),
        HabitSymbol(name: "dumbbell.fill", keywords: "haltère musculation sport"),
        HabitSymbol(name: "sportscourt.fill", keywords: "terrain sport stade"),
        HabitSymbol(name: "tennisball.fill", keywords: "tennis balle sport"),
        HabitSymbol(name: "soccerball", keywords: "football foot ballon sport"),
        HabitSymbol(name: "basketball.fill", keywords: "basket ballon sport"),
        HabitSymbol(name: "volleyball.fill", keywords: "volley ballon sport"),
        HabitSymbol(name: "bicycle", keywords: "vélo cycle"),
        HabitSymbol(name: "figure.skiing.downhill", keywords: "ski sport hiver"),
        HabitSymbol(name: "figure.snowboarding", keywords: "snowboard sport hiver"),

        // Santé et corps
        HabitSymbol(name: "heart.fill", keywords: "cœur amour santé"),
        HabitSymbol(name: "heart.text.square.fill", keywords: "santé cœur dossier"),
        HabitSymbol(name: "lungs.fill", keywords: "poumons respiration souffle"),
        HabitSymbol(name: "brain.head.profile", keywords: "cerveau mental réflexion"),
        HabitSymbol(name: "pills.fill", keywords: "médicament cachet santé"),
        HabitSymbol(name: "cross.case.fill", keywords: "trousse santé soin"),
        HabitSymbol(name: "stethoscope", keywords: "médecin santé écoute"),
        HabitSymbol(name: "bandage.fill", keywords: "pansement soin blessure"),
        HabitSymbol(name: "syringe.fill", keywords: "piqûre vaccin santé"),
        HabitSymbol(name: "bed.double.fill", keywords: "lit dormir sommeil"),
        HabitSymbol(name: "moon.zzz.fill", keywords: "nuit dormir sommeil"),
        HabitSymbol(name: "sunrise.fill", keywords: "matin lever soleil"),
        HabitSymbol(name: "sun.max.fill", keywords: "soleil matin lumière"),
        HabitSymbol(name: "shower.fill", keywords: "douche hygiène"),
        HabitSymbol(name: "toothbrush.fill", keywords: "dents brossage hygiène"),
        HabitSymbol(name: "hands.sparkles.fill", keywords: "lavage mains hygiène"),
        HabitSymbol(name: "hand.wave.fill", keywords: "main salut vague"),
        HabitSymbol(name: "face.smiling", keywords: "sourire humeur bonheur"),
        HabitSymbol(name: "figure.mind.and.body", keywords: "méditation bien-être corps esprit"),
        HabitSymbol(name: "eye.fill", keywords: "yeux vision regard"),
        HabitSymbol(name: "ear.fill", keywords: "oreille écoute audition"),
        HabitSymbol(name: "nose.fill", keywords: "nez respiration odorat"),

        // Eau et alimentation
        HabitSymbol(name: "drop.fill", keywords: "eau goutte hydratation"),
        HabitSymbol(name: "cup.and.saucer.fill", keywords: "café thé tasse boisson"),
        HabitSymbol(name: "mug.fill", keywords: "tasse boisson thé"),
        HabitSymbol(name: "waterbottle.fill", keywords: "bouteille eau hydratation"),
        HabitSymbol(name: "fork.knife", keywords: "manger repas nourriture"),
        HabitSymbol(name: "carrot.fill", keywords: "légume carotte alimentation"),
        HabitSymbol(name: "leaf.fill", keywords: "feuille nature végétal"),
        HabitSymbol(name: "apple.logo", keywords: "fruit pomme alimentation"),
        HabitSymbol(name: "birthday.cake.fill", keywords: "gâteau anniversaire dessert"),
        HabitSymbol(name: "takeoutbag.and.cup.and.straw.fill", keywords: "repas emporter nourriture"),
        HabitSymbol(name: "wineglass.fill", keywords: "vin verre boisson"),
        HabitSymbol(name: "water.waves", keywords: "eau vagues mer"),

        // Travail, étude et création
        HabitSymbol(name: "book.fill", keywords: "livre lecture lire"),
        HabitSymbol(name: "books.vertical.fill", keywords: "livres lecture bibliothèque"),
        HabitSymbol(name: "text.book.closed.fill", keywords: "livre lecture étude"),
        HabitSymbol(name: "graduationcap.fill", keywords: "études école diplôme"),
        HabitSymbol(name: "pencil.line", keywords: "crayon écrire dessin"),
        HabitSymbol(name: "pencil.and.outline", keywords: "crayon écrire dessin"),
        HabitSymbol(name: "square.and.pencil", keywords: "écrire note carnet"),
        HabitSymbol(name: "note.text", keywords: "note texte écrire"),
        HabitSymbol(name: "doc.text.fill", keywords: "document texte travail"),
        HabitSymbol(name: "folder.fill", keywords: "dossier rangement travail"),
        HabitSymbol(name: "briefcase.fill", keywords: "travail bureau entreprise"),
        HabitSymbol(name: "laptopcomputer", keywords: "ordinateur travail code"),
        HabitSymbol(name: "keyboard.fill", keywords: "clavier écrire ordinateur"),
        HabitSymbol(name: "key.fill", keywords: "clé sécurité accès"),
        HabitSymbol(name: "terminal.fill", keywords: "code terminal programmation"),
        HabitSymbol(name: "chevron.left.forwardslash.chevron.right", keywords: "code programmation"),
        HabitSymbol(name: "paintbrush.fill", keywords: "peinture art dessin"),
        HabitSymbol(name: "paintpalette.fill", keywords: "couleur peinture art"),
        HabitSymbol(name: "camera.fill", keywords: "photo appareil souvenir"),
        HabitSymbol(name: "video.fill", keywords: "vidéo filmer"),
        HabitSymbol(name: "music.note", keywords: "musique note chanson"),
        HabitSymbol(name: "music.mic", keywords: "micro chant musique"),
        HabitSymbol(name: "guitars.fill", keywords: "guitare musique instrument"),
        HabitSymbol(name: "pianokeys", keywords: "piano musique instrument"),
        HabitSymbol(name: "theatermasks.fill", keywords: "théâtre spectacle art"),
        HabitSymbol(name: "scissors", keywords: "ciseaux bricolage création"),

        // Maison et quotidien
        HabitSymbol(name: "house.fill", keywords: "maison foyer"),
        HabitSymbol(name: "sofa.fill", keywords: "canapé salon maison"),
        HabitSymbol(name: "tray.fill", keywords: "plateau rangement"),
        HabitSymbol(name: "washer.fill", keywords: "machine laver lessive"),
        HabitSymbol(name: "dishwasher.fill", keywords: "lave-vaisselle vaisselle"),
        HabitSymbol(name: "refrigerator.fill", keywords: "frigo cuisine"),
        HabitSymbol(name: "oven.fill", keywords: "four cuisine"),
        HabitSymbol(name: "trash.fill", keywords: "poubelle ménage"),
        HabitSymbol(name: "broom.fill", keywords: "balai ménage nettoyage"),
        HabitSymbol(name: "sparkles", keywords: "propreté ménage brillant"),
        HabitSymbol(name: "lightbulb.fill", keywords: "ampoule idée lumière"),
        HabitSymbol(name: "lamp.desk.fill", keywords: "lampe bureau maison"),
        HabitSymbol(name: "clock.fill", keywords: "horloge temps heure"),
        HabitSymbol(name: "alarm.fill", keywords: "réveil alarme heure"),
        HabitSymbol(name: "calendar", keywords: "calendrier date planning"),
        HabitSymbol(name: "calendar.badge.clock", keywords: "calendrier date planning"),
        HabitSymbol(name: "checklist", keywords: "liste tâches contrôle"),
        HabitSymbol(name: "checkmark.seal.fill", keywords: "validé succès contrôle"),
        HabitSymbol(name: "target", keywords: "objectif cible but"),
        HabitSymbol(name: "flag.fill", keywords: "drapeau objectif étape"),
        HabitSymbol(name: "chart.bar.fill", keywords: "graphique progrès statistiques"),
        HabitSymbol(name: "chart.line.uptrend.xyaxis", keywords: "progrès courbe hausse"),
        HabitSymbol(name: "trophy.fill", keywords: "trophée réussite victoire"),
        HabitSymbol(name: "medal.fill", keywords: "médaille récompense réussite"),
        HabitSymbol(name: "star.fill", keywords: "étoile favori réussite"),
        HabitSymbol(name: "flame.fill", keywords: "flamme série feu"),
        HabitSymbol(name: "bolt.fill", keywords: "éclair énergie rapide"),
        HabitSymbol(name: "crown.fill", keywords: "couronne réussite roi"),

        // Argent et achats
        HabitSymbol(name: "wallet.pass.fill", keywords: "portefeuille argent budget"),
        HabitSymbol(name: "banknote.fill", keywords: "argent billet budget"),
        HabitSymbol(name: "creditcard.fill", keywords: "carte bancaire paiement"),
        HabitSymbol(name: "cart.fill", keywords: "panier courses achat"),
        HabitSymbol(name: "bag.fill", keywords: "sac achat boutique"),
        HabitSymbol(name: "gift.fill", keywords: "cadeau anniversaire"),
        HabitSymbol(name: "building.columns.fill", keywords: "banque épargne argent"),

        // Social et communication
        HabitSymbol(name: "person.2.fill", keywords: "personnes amis famille"),
        HabitSymbol(name: "person.3.fill", keywords: "groupe amis famille"),
        HabitSymbol(name: "person.crop.circle.fill", keywords: "profil personne"),
        HabitSymbol(name: "message.fill", keywords: "message discussion conversation"),
        HabitSymbol(name: "phone.fill", keywords: "téléphone appel"),
        HabitSymbol(name: "phone.down.fill", keywords: "raccrocher appel"),
        HabitSymbol(name: "envelope.fill", keywords: "email courrier message"),
        HabitSymbol(name: "paperplane.fill", keywords: "envoyer message"),
        HabitSymbol(name: "hand.thumbsup.fill", keywords: "pouce approbation"),
        HabitSymbol(name: "heart.circle.fill", keywords: "amour cœur gentillesse"),

        // Nature, animaux et voyages
        HabitSymbol(name: "pawprint.fill", keywords: "animal chien chat patte"),
        HabitSymbol(name: "dog.fill", keywords: "chien animal"),
        HabitSymbol(name: "cat.fill", keywords: "chat animal"),
        HabitSymbol(name: "bird.fill", keywords: "oiseau animal"),
        HabitSymbol(name: "fish.fill", keywords: "poisson animal"),
        HabitSymbol(name: "tree.fill", keywords: "arbre nature forêt"),
        HabitSymbol(name: "camera.macro", keywords: "fleur nature macro"),
        HabitSymbol(name: "mountain.2.fill", keywords: "montagne nature randonnée"),
        HabitSymbol(name: "globe.europe.africa.fill", keywords: "monde terre voyage"),
        HabitSymbol(name: "airplane", keywords: "avion voyage vacances"),
        HabitSymbol(name: "car.fill", keywords: "voiture trajet"),
        HabitSymbol(name: "bus.fill", keywords: "bus transport"),
        HabitSymbol(name: "tram.fill", keywords: "tram transport"),
        HabitSymbol(name: "map.fill", keywords: "carte voyage"),
        HabitSymbol(name: "tent.fill", keywords: "tente camping voyage"),

        // Divers et loisirs
        HabitSymbol(name: "gamecontroller.fill", keywords: "jeu manette loisir"),
        HabitSymbol(name: "dice.fill", keywords: "dé jeu hasard"),
        HabitSymbol(name: "puzzlepiece.fill", keywords: "puzzle jeu réflexion"),
        HabitSymbol(name: "film.fill", keywords: "film cinéma série"),
        HabitSymbol(name: "popcorn.fill", keywords: "popcorn cinéma"),
        HabitSymbol(name: "tv.fill", keywords: "télévision écran"),
        HabitSymbol(name: "headphones", keywords: "casque musique écoute"),
        HabitSymbol(name: "mic.fill", keywords: "micro enregistrement voix"),
        HabitSymbol(name: "sparkles.rectangle.stack.fill", keywords: "magie étincelles"),
        HabitSymbol(name: "shield.fill", keywords: "bouclier protection sécurité"),
        HabitSymbol(name: "lock.fill", keywords: "cadenas sécurité"),
        HabitSymbol(name: "recycle", keywords: "recyclage écologie"),
        HabitSymbol(name: "leaf.circle.fill", keywords: "écologie nature feuille"),
        HabitSymbol(name: "camera.filters", keywords: "photo filtre création"),
        HabitSymbol(name: "wand.and.stars", keywords: "magie création"),
        HabitSymbol(name: "graduationcap.circle.fill", keywords: "études école"),
        HabitSymbol(name: "bookmark.fill", keywords: "marque-page lecture"),
        HabitSymbol(name: "paperclip", keywords: "trombone bureau"),
        HabitSymbol(name: "tray.and.arrow.down.fill", keywords: "rangement recevoir"),
        HabitSymbol(name: "square.grid.2x2.fill", keywords: "grille catégories"),
        HabitSymbol(name: "circle.hexagongrid.fill", keywords: "grille hexagone"),
        HabitSymbol(name: "rectangle.stack.fill", keywords: "pile cartes"),
        HabitSymbol(name: "text.alignleft", keywords: "texte liste"),
        HabitSymbol(name: "quote.bubble.fill", keywords: "citation parole"),
        HabitSymbol(name: "questionmark.circle.fill", keywords: "question aide"),
        HabitSymbol(name: "info.circle.fill", keywords: "information aide")
    ]
}
