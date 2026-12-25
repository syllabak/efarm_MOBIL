import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/session.dart';
import '../../ui/common.dart';
import '../../ui/tr_text.dart';
import '../modules/spec.dart';

// Téléconsultation (visio ferme ↔ vétérinaire). Routes : `/vets/teleconsultations` (ferme) et `/vet/teleconsultations` (vétérinaire),
// documentées dans `docs/api/mobile-v1.md`. Les règles (créneau, chevauchement, ouverture de la salle) restent celles du serveur.

String _join(Iterable<Object?> parts, [String sep = ' · ']) => parts.where((e) => e != null && '$e'.isNotEmpty).join(sep);

const statutsTeleconsultation = {
  'demandee': 'Demandée',
  'planifiee': 'Planifiée',
  'en_cours': 'En cours',
  'terminee': 'Terminée',
  'refusee': 'Refusée',
  'annulee': 'Annulée',
  'expiree': 'Expirée',
};

const _urgences = {'normale': 'Normale', 'urgente': 'Urgente'};

/// Rendez-vous encore actif : demandé, planifié ou en cours.
bool teleconsultationOuverte(Map<String, dynamic> r) => const {'demandee', 'planifiee', 'en_cours'}.contains('${r['statut']}');

String _nomDe(Object? o) => o is Map ? '${o['nom'] ?? ''}' : '';

String _quand(Map<String, dynamic> r) {
  final prevue = r['date_prevue'];
  if (prevue != null && '$prevue'.isNotEmpty) return fmtDateTime(prevue);
  final souhaitee = r['date_souhaitee'];
  if (souhaitee != null && '$souhaitee'.isNotEmpty) return 'souhaité ${fmtDateTime(souhaitee)}';
  return '';
}

String _libelleStatut(Map<String, dynamic> r) => statutsTeleconsultation['${r['statut']}'] ?? '${r['statut']}';

const _filtres = [
  FilterSpec('statut', {'': 'Toutes', 'ouvertes': 'À venir', 'historique': 'Passées'}, defaultValue: 'ouvertes'),
];

const _colonnes = [
  ColumnSpec('statut', 'Statut', fmt: Fmt.label, labels: statutsTeleconsultation),
  ColumnSpec('urgence', 'Urgence', fmt: Fmt.label, labels: _urgences),
  ColumnSpec('espece', 'Espèce'),
  ColumnSpec('details', 'Détails'),
  ColumnSpec('date_souhaitee', 'Date souhaitée', fmt: Fmt.dateTime),
  ColumnSpec('date_prevue', 'Date prévue', fmt: Fmt.dateTime),
  ColumnSpec('duree_min', 'Durée (min)', fmt: Fmt.number),
  ColumnSpec('tarif_xof', 'Tarif', fmt: Fmt.money),
  ColumnSpec('paye', 'Payée', fmt: Fmt.bool),
  ColumnSpec('message_veto', 'Message du vétérinaire'),
  ColumnSpec('raison', 'Motif du refus ou de l\'annulation'),
  ColumnSpec('compte_rendu', 'Compte rendu'),
  ColumnSpec('debut_reel', 'Début', fmt: Fmt.dateTime),
  ColumnSpec('fin_reel', 'Fin', fmt: Fmt.dateTime),
];

final _photos = SectionSpec('photos', 'Photos échangées', (r) {
  final legende = '${r['legende'] ?? ''}';
  return legende.isNotEmpty ? legende : 'Photo n° ${r['id']}';
}, itemSubtitle: (r) => _join([r['auteur'], fmtDateTime(r['created_at'])]));

const _champRaison = FieldSpec('raison', 'Raison (facultatif)', type: FieldType.multiline);

/// Ouvre la salle de visio : le serveur renvoie l'adresse seulement si le créneau est ouvert (15 minutes avant l'heure prévue).
class TeleconsultJoinPage extends ConsumerWidget {
  const TeleconsultJoinPage({super.key, required this.base, required this.id});

  /// `/vets/teleconsultations` (ferme) ou `/vet/teleconsultations` (vétérinaire).
  final String base;
  final Object? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Visioconférence')),
      body: AsyncView<Map>(
        load: () => api.post<Map>('$base/$id/join'),
        builder: (c, d) {
          final url = '${d['url'] ?? ''}';
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Icon(Icons.videocam, size: 56),
            const SizedBox(height: 12),
            const Text('La salle est ouverte. L\'appel s\'ouvre dans votre navigateur ou dans l\'application de visio.', textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: const Text('Rejoindre la visio'),
              onPressed: url.isEmpty
                  ? null
                  : () async {
                      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                      if (!ok && c.mounted) showInfo(c, 'Impossible d\'ouvrir la visio. Adresse : $url');
                    },
            ),
          ]);
        },
      ),
    );
  }
}

// ══ Côté ferme ═══════════════════════════════════════════════════════
final farmTeleconsultModule = ModuleSpec(
  id: 'farm_teleconsult',
  title: 'Téléconsultations',
  icon: Icons.video_call_outlined,
  plan: 'veterinaire',
  roles: const {'admin', 'siege', 'responsable'},
  listPath: '/vets/teleconsultations',
  listIsPlain: true,
  filters: _filtres,
  itemTitle: (r) => '${r['motif']}',
  itemSubtitle: (r) => _join([_nomDe(r['veterinaire']), _quand(r), if (r['urgence'] == 'urgente') 'urgent']),
  itemTrailing: _libelleStatut,
  detailPath: '/vets/teleconsultations/{id}',
  detailTitle: (r) => '${r['motif']}',
  detailHeader: (c, r) {
    final v = r['veterinaire'];
    final cabinet = v is Map ? '${v['cabinet'] ?? ''}' : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(_join(['Dr ${_nomDe(v)}', cabinet])),
    );
  },
  detail: _colonnes,
  sections: [_photos],
  actions: [
    ActionSpec('Rejoindre la visio', '',
        needs: 'POST /vets/teleconsultations/{id}/join',
        icon: Icons.videocam,
        visible: (r) => r['salle_ouverte'] == true,
        page: (id) => TeleconsultJoinPage(base: '/vets/teleconsultations', id: id)),
    ActionSpec('Annuler le rendez-vous', '/vets/teleconsultations/{id}/cancel',
        icon: Icons.event_busy,
        fields: const [_champRaison],
        visible: teleconsultationOuverte,
        destructive: true,
        successMessage: 'Téléconsultation annulée.'),
  ],
  create: const CreateSpec('Demander une téléconsultation', '/vets/teleconsultations', [
    FieldSpec('veterinaire_id', 'Vétérinaire', type: FieldType.select, required: true, optionsPath: '/vets', optionValue: 'veterinaire_id', optionLabel: 'nom'),
    FieldSpec('motif', 'Motif', required: true, hint: 'Ex. mortalité inhabituelle dans le lot 3'),
    FieldSpec('espece', 'Espèce concernée'),
    FieldSpec('urgence', 'Urgence', type: FieldType.select, initial: 'normale', options: _urgences),
    FieldSpec('details', 'Détails', type: FieldType.multiline),
    FieldSpec('date_souhaitee', 'Date et heure souhaitées', type: FieldType.datetime),
  ], roles: {'admin', 'siege', 'responsable'}, successMessage: 'Demande envoyée.'),
  emptyText: 'Aucune téléconsultation.',
);

// ══ Côté vétérinaire ═════════════════════════════════════════════════
final vetTeleconsultModule = ModuleSpec(
  id: 'vet_teleconsult',
  title: 'Téléconsultations',
  icon: Icons.video_call_outlined,
  listPath: '/vet/teleconsultations',
  listIsPlain: true,
  filters: _filtres,
  itemTitle: (r) => '${r['motif']}',
  itemSubtitle: (r) => _join([_nomDe(r['ferme']), _quand(r), if (r['urgence'] == 'urgente') 'urgent']),
  itemTrailing: _libelleStatut,
  detailPath: '/vet/teleconsultations/{id}',
  detailTitle: (r) => '${r['motif']}',
  detailHeader: (c, r) {
    final f = r['ferme'];
    final tel = f is Map ? '${f['telephone'] ?? ''}' : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(_join([_nomDe(f), tel])),
    );
  },
  detail: _colonnes,
  sections: [_photos],
  actions: [
    ActionSpec('Rejoindre la visio', '',
        needs: 'POST /vet/teleconsultations/{id}/join',
        icon: Icons.videocam,
        visible: (r) => r['salle_ouverte'] == true,
        page: (id) => TeleconsultJoinPage(base: '/vet/teleconsultations', id: id)),
    ActionSpec('Planifier', '/vet/teleconsultations/{id}/schedule',
        icon: Icons.event_available,
        prefill: true,
        visible: (r) => r['statut'] == 'demandee' || r['statut'] == 'planifiee',
        fields: const [
          FieldSpec('date_prevue', 'Date et heure', type: FieldType.datetime, required: true),
          FieldSpec('duree_min', 'Durée', type: FieldType.integer, initial: 20, suffix: 'min', min: 5),
          FieldSpec('tarif_xof', 'Tarif', type: FieldType.number, suffix: 'F', min: 0, hint: 'Laisser vide si gratuit'),
          FieldSpec('message', 'Message à la ferme', type: FieldType.multiline),
        ],
        successMessage: 'Rendez-vous planifié.'),
    ActionSpec('Refuser', '/vet/teleconsultations/{id}/refuse',
        icon: Icons.block,
        fields: const [_champRaison],
        visible: (r) => r['statut'] == 'demandee',
        destructive: true,
        successMessage: 'Demande refusée.'),
    ActionSpec('Terminer', '/vet/teleconsultations/{id}/finish',
        icon: Icons.task_alt,
        fields: const [
          FieldSpec('compte_rendu', 'Compte rendu', type: FieldType.multiline),
          FieldSpec('paye', 'Consultation déjà réglée', type: FieldType.bool),
        ],
        visible: (r) => r['statut'] == 'planifiee' || r['statut'] == 'en_cours',
        successMessage: 'Téléconsultation terminée.'),
    ActionSpec('Marquer comme payée', '/vet/teleconsultations/{id}/paid',
        icon: Icons.payments_outlined,
        body: const {'paye': true},
        visible: (r) => r['statut'] == 'terminee' && r['paye'] != true,
        successMessage: 'Paiement enregistré.'),
    ActionSpec('Annuler le rendez-vous', '/vet/teleconsultations/{id}/cancel',
        icon: Icons.event_busy,
        fields: const [_champRaison],
        visible: teleconsultationOuverte,
        destructive: true,
        successMessage: 'Téléconsultation annulée.'),
  ],
  create: const CreateSpec('Programmer une téléconsultation', '/vet/teleconsultations', [
    FieldSpec('societe_id', 'Ferme', type: FieldType.select, required: true, optionsPath: '/vet/farms', optionValue: 'societe_id', optionLabel: 'societe_nom'),
    FieldSpec('motif', 'Motif', required: true),
    FieldSpec('date_prevue', 'Date et heure', type: FieldType.datetime, required: true),
    FieldSpec('duree_min', 'Durée', type: FieldType.integer, initial: 20, suffix: 'min', min: 5),
    FieldSpec('tarif_xof', 'Tarif', type: FieldType.number, suffix: 'F', min: 0, hint: 'Laisser vide si gratuit'),
    FieldSpec('details', 'Détails', type: FieldType.multiline),
    FieldSpec('message', 'Message à la ferme', type: FieldType.multiline),
  ], successMessage: 'Rendez-vous proposé à la ferme.'),
  emptyText: 'Aucune téléconsultation.',
);
