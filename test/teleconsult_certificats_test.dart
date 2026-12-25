import 'package:efarm360/core/session.dart';
import 'package:efarm360/features/farm/sante_pages.dart';
import 'package:efarm360/features/modules/cattle_weighing.dart';
import 'package:efarm360/features/modules/module_pages.dart';
import 'package:efarm360/features/modules/spec.dart';
import 'package:efarm360/features/vet/certificats.dart';
import 'package:efarm360/features/vet/teleconsultation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers.dart';

class _Farm extends SessionNotifier {
  @override
  Future<Profile?> build() async => Profile({'type': 'ferme', 'id': 1, 'role': 'admin', 'tous_les_sites': true, 'site_id': null});
}

/// Affiche [page] au-dessus d'un écran d'accueil : un « pop » de la page ne vide alors pas la pile de navigation.
Future<void> _open(WidgetTester t, Widget page, Map<String, Handler> routes) async {
  final (api, _, _) = await makeClient(routes);
  await t.pumpWidget(ProviderScope(
    overrides: [apiProvider.overrideWithValue(api), sessionProvider.overrideWith(_Farm.new)],
    child: MaterialApp(home: Builder(builder: (c) => Scaffold(body: Center(child: ElevatedButton(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => page)), child: const Text('ouvrir')))))),
  ));
  await t.tap(find.text('ouvrir'));
  await t.pumpAndSettle();
}

Map<String, dynamic> _rdv({String statut = 'planifiee', bool salle = false, bool paye = false}) => {
      'id': 7,
      'statut': statut,
      'statut_libelle': 'x',
      'motif': 'Mortalité inhabituelle',
      'urgence': 'urgente',
      'date_prevue': '2026-12-30 10:00:00',
      'duree_min': 20,
      'tarif_xof': 5000,
      'paye': paye,
      'salle_ouverte': salle,
      'veterinaire': {'id': 3, 'nom': 'Sow', 'cabinet': 'Cabinet Sow'},
      'ferme': {'id': 1, 'nom': 'Ferme Ndiaye', 'telephone': '771234567'},
      'photos': [
        {'id': 1, 'de': 'moi', 'auteur': 'Éleveur', 'legende': 'Fientes', 'created_at': '2026-12-29 08:00:00'}
      ],
    };

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  group('règles des écrans (sans interface)', () {
    test('un rendez-vous est « ouvert » tant qu\'il est demandé, planifié ou en cours', () {
      for (final s in ['demandee', 'planifiee', 'en_cours']) {
        expect(teleconsultationOuverte({'statut': s}), isTrue, reason: s);
      }
      for (final s in ['terminee', 'refusee', 'annulee', 'expiree']) {
        expect(teleconsultationOuverte({'statut': s}), isFalse, reason: s);
      }
    });

    test('liste ferme : motif, vétérinaire, date et urgence', () {
      final r = _rdv();
      expect(farmTeleconsultModule.itemTitle(r), 'Mortalité inhabituelle');
      final sub = farmTeleconsultModule.itemSubtitle!(r);
      expect(sub, contains('Sow'));
      expect(sub, contains('urgent'));
      expect(farmTeleconsultModule.itemTrailing!(r), 'Planifiée');
    });

    test('liste vétérinaire : la ferme remplace le vétérinaire', () {
      expect(vetTeleconsultModule.itemSubtitle!(_rdv()), contains('Ferme Ndiaye'));
    });

    test('certificat : numéro ou « Brouillon », type et statut en clair', () {
      final brouillon = {'id': 1, 'numero': null, 'client': 'Ndiaye', 'modele': 'transport', 'espece': 'pondeuse', 'date_examen': '2026-12-20', 'statut': 'brouillon'};
      expect(vetCertificatsModule.itemTitle(brouillon), 'Brouillon · Ndiaye');
      expect(vetCertificatsModule.itemSubtitle!(brouillon), contains('Transport'));
      expect(vetCertificatsModule.itemTrailing!(brouillon), 'Brouillon');
      expect(vetCertificatsModule.itemTitle({...brouillon, 'numero': 'CERT-2026-0001', 'statut': 'emis'}), 'CERT-2026-0001 · Ndiaye');
    });

    test('acte de santé : type, lot et retard', () {
      final r = {'libelle': 'Newcastle', 'type': 'vaccination', 'lot_code': 'LOT-3', 'date_acte': '2026-12-01', 'statut': 'prevu', 'en_retard': true};
      final sub = farmSanteModule.itemSubtitle!(r);
      expect(sub, contains('Vaccination'));
      expect(sub, contains('LOT-3'));
      expect(sub, contains('en retard'));
      expect(farmSanteModule.itemTrailing!(r), 'Prévu');
    });
  });

  group('écrans', () {
    testWidgets('téléconsultation côté ferme : détail, salle fermée = pas de bouton « Rejoindre », annulation proposée', (t) async {
      await _open(t, ModuleDetailPage(farmTeleconsultModule, 7), {'GET /vets/teleconsultations/7': (_) => ok(_rdv())});
      expect(find.text('Fientes'), findsOneWidget);
      expect(find.text('Rejoindre la visio'), findsNothing);
      await t.ensureVisible(find.text('Annuler le rendez-vous'));
      expect(find.text('Annuler le rendez-vous'), findsOneWidget);
    });

    testWidgets('téléconsultation : salle ouverte = « Rejoindre la visio » proposé', (t) async {
      await _open(t, ModuleDetailPage(farmTeleconsultModule, 7), {'GET /vets/teleconsultations/7': (_) => ok(_rdv(statut: 'en_cours', salle: true))});
      await t.ensureVisible(find.text('Rejoindre la visio'));
      expect(find.text('Rejoindre la visio'), findsOneWidget);
    });

    testWidgets('téléconsultation côté vétérinaire : une demande se planifie ou se refuse, rien d\'autre', (t) async {
      await _open(t, ModuleDetailPage(vetTeleconsultModule, 7), {'GET /vet/teleconsultations/7': (_) => ok(_rdv(statut: 'demandee'))});
      await t.ensureVisible(find.text('Planifier'));
      expect(find.text('Planifier'), findsOneWidget);
      expect(find.text('Refuser'), findsOneWidget);
      expect(find.text('Terminer'), findsNothing);
      expect(find.text('Marquer comme payée'), findsNothing);
    });

    testWidgets('téléconsultation terminée et non payée : « Marquer comme payée » proposé', (t) async {
      await _open(t, ModuleDetailPage(vetTeleconsultModule, 7), {'GET /vet/teleconsultations/7': (_) => ok(_rdv(statut: 'terminee'))});
      await t.ensureVisible(find.text('Marquer comme payée'));
      expect(find.text('Marquer comme payée'), findsOneWidget);
      expect(find.text('Annuler le rendez-vous'), findsNothing);
    });

    testWidgets('certificat émis : annulation et facturation proposées, pas de suppression', (t) async {
      await _open(t, ModuleDetailPage(vetCertificatsModule, 5), {
        'GET /vet/certificats/5': (_) => ok({'id': 5, 'numero': 'CERT-2026-0005', 'statut': 'emis', 'modele': 'bonne_sante', 'espece': 'pondeuse', 'effectif': 300, 'date_examen': '2026-12-20', 'client': {'id': 1, 'nom': 'Ndiaye'}}),
      });
      await t.ensureVisible(find.text('Annuler le certificat'));
      expect(find.text('Annuler le certificat'), findsOneWidget);
      expect(find.text('Facturer'), findsOneWidget);
      expect(find.text('Supprimer le brouillon'), findsNothing);
      expect(find.text('Émettre'), findsNothing);
    });

    testWidgets('émission d\'un certificat : un délai d\'attente demande une confirmation, puis l\'envoie', (t) async {
      final corps = <Object?>[];
      await _open(t, const CertificatIssuePage(5), {
        'POST /vet/certificats/5/issue': (o) {
          corps.add(o.data);
          if (corps.length == 1) return ko(409, 'confirmation_requise', 'Un délai d\'attente est en cours pour ce lot.');
          return ok({'message': 'Certificat émis'});
        },
      });
      await t.tap(find.byIcon(Icons.verified_outlined));
      await t.pumpAndSettle();
      expect(find.text('Un délai d\'attente est en cours pour ce lot.'), findsOneWidget);
      expect(find.text('Émettre malgré l\'avertissement'), findsOneWidget);
      expect(corps.length, 1);
      expect((corps.first as Map).containsKey('confirmer'), isFalse);

      await t.tap(find.byIcon(Icons.verified_outlined));
      await t.pumpAndSettle();
      expect(corps.length, 2);
      expect((corps.last as Map)['confirmer'], isTrue);
    });

    testWidgets('émission d\'un certificat : un refus du serveur s\'affiche sans confirmation proposée', (t) async {
      await _open(t, const CertificatIssuePage(5), {
        'POST /vet/certificats/5/issue': (_) => ko(422, 'champs_invalides', 'Indiquez l\'effectif examiné.'),
      });
      await t.tap(find.byIcon(Icons.verified_outlined));
      await t.pumpAndSettle();
      expect(find.text('Indiquez l\'effectif examiné.'), findsOneWidget);
      expect(find.text('Émettre malgré l\'avertissement'), findsNothing);
    });

    testWidgets('pesée du troupeau : seuls les poids saisis partent, virgule acceptée, champs vidés ensuite', (t) async {
      final corps = <Object?>[];
      await _open(t, const CattleWeighingPage(), {
        'GET /cattle': (_) => ok([
              {'id': 1, 'numero': 'B-001', 'nom': 'Fatou', 'poids': 310.5},
              {'id': 2, 'numero': 'B-002', 'nom': null, 'poids': null},
              {'id': 3, 'numero': 'B-003', 'nom': 'Awa', 'poids': 280},
            ], meta: {'page': 1, 'per_page': 100, 'total': 3, 'pages': 1}),
        'POST /cattle/weighing': (o) {
          corps.add(o.data);
          return ok({'message': '2 pesées enregistrées'});
        },
      });
      expect(find.text('B-001 · Fatou'), findsOneWidget);
      expect(find.text('Aucun poids enregistré'), findsOneWidget);
      await t.enterText(find.byType(TextField).at(0), '312,5');
      await t.enterText(find.byType(TextField).at(2), '285');
      await t.pump();
      expect(find.text('2 animaux pesés'), findsOneWidget);
      await t.tap(find.byIcon(Icons.save));
      await t.pumpAndSettle();
      expect(corps.length, 1);
      final body = corps.first as Map;
      expect(body['poids'], {'1': 312.5, '3': 285});
      expect(body['jour'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(find.text('0 animal pesé'), findsOneWidget);
    });

    testWidgets('pesée du troupeau : rien à envoyer sans poids saisi', (t) async {
      var posted = 0;
      await _open(t, const CattleWeighingPage(), {
        'GET /cattle': (_) => ok([{'id': 1, 'numero': 'B-001', 'nom': null, 'poids': null}], meta: {'page': 1, 'per_page': 100, 'total': 1, 'pages': 1}),
        'POST /cattle/weighing': (_) {
          posted++;
          return ok({});
        },
      });
      await t.tap(find.byIcon(Icons.save));
      await t.pumpAndSettle();
      expect(posted, 0);
    });

    testWidgets('champ date et heure : valeur reprise du serveur, renvoyée au format « AAAA-MM-JJ HH:MM »', (t) async {
      Map<String, dynamic>? envoye;
      await _open(
        t,
        DynamicFormPage(
          title: 'Planifier',
          fields: const [FieldSpec('date_prevue', 'Date et heure', type: FieldType.datetime, required: true)],
          initialValues: const {'date_prevue': '2026-12-30 09:05:00'},
          submit: (body) async {
            envoye = body;
            return null;
          },
        ),
        {},
      );
      expect(find.textContaining('09:05'), findsOneWidget);
      await t.tap(find.byType(FilledButton).first);
      await t.pumpAndSettle();
      expect(envoye, isNotNull);
      expect(envoye!['date_prevue'], '2026-12-30 09:05');
    });

    test('formatDateTimeField : zéros de gauche', () {
      expect(formatDateTimeField(DateTime(2026, 1, 2, 3, 4)), '2026-01-02 03:04');
    });

    testWidgets('modification d\'un certificat : le client s\'affiche par son nom, pas par « #id »', (t) async {
      await _open(
        t,
        DynamicFormPage(
          title: 'Modifier',
          fields: const [FieldSpec('client_id', 'Client', type: FieldType.pick, required: true, optionsPath: '/vet/clients', optionLabel: 'nom')],
          initialValues: const {'client_id': 12, 'client': {'id': 12, 'nom': 'Ferme Ndiaye'}},
          submit: (body) async => null,
        ),
        {'GET /vet/clients': (_) => ok([{'id': 12, 'nom': 'Ferme Ndiaye'}], meta: {'page': 1, 'per_page': 100, 'total': 1, 'pages': 1})},
      );
      expect(find.text('Ferme Ndiaye'), findsWidgets);
      expect(find.text('#12'), findsNothing);
    });
  });
}
