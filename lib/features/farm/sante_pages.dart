import 'package:flutter/material.dart' hide Text;

import '../../ui/common.dart';
import '../modules/data_view.dart';
import '../modules/spec.dart';

// Carnet de santé partagé ferme ↔ vétérinaire (lecture seule).
// Routes : `/farm/sante`, `/farm/sante/actes`, `/farm/sante/actes/{id}`, `/vet/sante`.

String _join(Iterable<Object?> parts, [String sep = ' · ']) => parts.where((e) => e != null && '$e'.isNotEmpty).join(sep);

const typesActeSante = {
  'vaccination': 'Vaccination',
  'traitement': 'Traitement',
  'vermifuge': 'Déparasitage',
  'maladie': 'Maladie',
  'diagnostic': 'Diagnostic ou analyse',
  'visite': 'Visite sanitaire',
  'autre': 'Autre',
};

const statutsActeSante = {'prevu': 'Prévu', 'realise': 'Réalisé', 'annule': 'Annulé'};
const etatsMaladie = {'suspecte': 'Suspectée', 'confirmee': 'Confirmée', 'resolue': 'Résolue'};

bool _enRetard(Map<String, dynamic> r) => r['en_retard'] == true || r['en_retard'] == 1 || '${r['en_retard']}' == '1';

/// Actes de santé de la ferme : vaccins, traitements, maladies, visites (lecture seule).
final farmSanteModule = ModuleSpec(
  id: 'farm_sante',
  plan: 'sante',
  title: 'Carnet de santé',
  icon: Icons.medical_services_outlined,
  listPath: '/farm/sante/actes',
  filters: const [
    FilterSpec('type', {'': 'Tous les types', ...typesActeSante}),
    FilterSpec('statut', {'': 'À jour (sans annulés)', 'prevu': 'Prévus', 'realise': 'Réalisés', 'tous': 'Tous, annulés compris'}),
  ],
  itemTitle: (r) => '${r['libelle']}',
  itemSubtitle: (r) => _join([typesActeSante['${r['type']}'], r['lot_code'], fmtDate(r['date_acte']), if (_enRetard(r)) 'en retard']),
  itemTrailing: (r) => statutsActeSante['${r['statut']}'] ?? '${r['statut']}',
  detailPath: '/farm/sante/actes/{id}',
  detailTitle: (r) => '${r['libelle']}',
  detail: const [
    ColumnSpec('type', 'Type', fmt: Fmt.label, labels: typesActeSante),
    ColumnSpec('statut', 'Statut', fmt: Fmt.label, labels: statutsActeSante),
    ColumnSpec('etat_maladie', 'État de la maladie', fmt: Fmt.label, labels: etatsMaladie),
    ColumnSpec('lot_code', 'Lot'),
    ColumnSpec('date_acte', 'Date', fmt: Fmt.date),
    ColumnSpec('date_fin', 'Fin', fmt: Fmt.date),
    ColumnSpec('dosage', 'Dosage'),
    ColumnSpec('voie', 'Voie'),
    ColumnSpec('numero_lot_produit', 'N° de lot du produit'),
    ColumnSpec('nb_sujets', 'Sujets concernés', fmt: Fmt.number),
    ColumnSpec('symptomes', 'Symptômes'),
    ColumnSpec('diagnostic', 'Diagnostic'),
    ColumnSpec('delai_viande_jours', 'Délai d\'attente viande (jours)', fmt: Fmt.number),
    ColumnSpec('delai_oeufs_jours', 'Délai d\'attente œufs (jours)', fmt: Fmt.number),
    ColumnSpec('delai_lait_jours', 'Délai d\'attente lait (jours)', fmt: Fmt.number),
    ColumnSpec('notes', 'Notes'),
  ],
  sections: [
    SectionSpec('commentaires', 'Messages', (r) => '${r['texte']}', itemSubtitle: (r) => _join([r['auteur_nom'], fmtDateTime(r['created_at'])])),
  ],
  emptyText: 'Aucun acte de santé enregistré.',
);

/// Indicateurs, rappels, maladies en cours et délais d'attente de la ferme.
class FarmSanteSummaryPage extends StatelessWidget {
  const FarmSanteSummaryPage({super.key});

  @override
  Widget build(BuildContext context) => const DataPage(title: 'Santé : synthèse', path: '/farm/sante');
}

/// Rappels et maladies de toutes les fermes suivies par le cabinet (vétérinaire).
class VetSantePage extends StatelessWidget {
  const VetSantePage({super.key});

  @override
  Widget build(BuildContext context) => const DataPage(title: 'Santé des fermes suivies', path: '/vet/sante');
}
