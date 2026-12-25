import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../ui/common.dart';
import '../../ui/tr_text.dart';
import '../modules/spec.dart';

// Certificats de bonne santé (cabinet vétérinaire, rubrique « ordonnances »). Routes `/vet/certificats…`, documentées dans `docs/api/mobile-v1.md`.
// Un certificat naît en brouillon, puis est émis (numéro, QR code de vérification publique) ; il peut ensuite être annulé ou facturé.

String _join(Iterable<Object?> parts, [String sep = ' · ']) => parts.where((e) => e != null && '$e'.isNotEmpty).join(sep);

const statutsCertificat = {'brouillon': 'Brouillon', 'emis': 'Émis', 'annule': 'Annulé'};

const modelesCertificat = {
  'bonne_sante': 'Bonne santé générale',
  'transport': 'Transport / mise en vente',
  'sortie_lot': 'Sortie de lot (bande)',
  'attestation': 'Attestation (suivi, vaccination, provenance…)',
  'apres_soin': 'Après traitement / guérison',
};

const especesCertificat = {
  'poulet_chair': 'Poulets de chair',
  'pondeuse': 'Poules pondeuses',
  'poussin': 'Poussins',
  'dinde': 'Dindes',
  'pintade': 'Pintades',
  'canard': 'Canards',
  'bovin': 'Bovins',
  'ovin': 'Ovins',
  'caprin': 'Caprins',
  'porcin': 'Porcins',
  'equin': 'Équidés',
  'chien_chat': 'Chien / chat',
  'autre': 'Autre',
};

bool _brouillon(Map<String, dynamic> r) => r['statut'] == 'brouillon';
bool _emis(Map<String, dynamic> r) => r['statut'] == 'emis';

const _champsCertificat = [
  FieldSpec('client_id', 'Client', type: FieldType.pick, required: true, optionsPath: '/vet/clients', optionLabel: 'nom'),
  FieldSpec('modele', 'Type de certificat', type: FieldType.select, required: true, initial: 'bonne_sante', options: modelesCertificat),
  FieldSpec('espece', 'Espèce', type: FieldType.select, initial: 'poulet_chair', options: especesCertificat),
  FieldSpec('effectif', 'Effectif examiné', type: FieldType.integer, required: true, min: 1),
  FieldSpec('lieu_examen', 'Lieu de l\'examen'),
  FieldSpec('date_examen', 'Date de l\'examen', type: FieldType.date, initial: 'today'),
  FieldSpec('identification', 'Identification des animaux', type: FieldType.multiline, hint: 'Bague, numéro de bande, marquage…'),
  FieldSpec('constat', 'Constat', type: FieldType.multiline, hint: 'Laisser vide pour utiliser le texte du modèle'),
  FieldSpec('vaccins', 'Vaccins et traitements', type: FieldType.multiline),
  FieldSpec('destination', 'Destination'),
  FieldSpec('valide_jusqu', 'Valable jusqu\'au', type: FieldType.date, hint: 'Laisser vide pour la durée du modèle'),
];

/// Émission d'un certificat. Si un délai d'attente est en cours, le serveur répond « confirmation_requise » :
/// l'écran affiche l'avertissement et n'émet qu'après l'accord explicite du vétérinaire.
class CertificatIssuePage extends ConsumerStatefulWidget {
  const CertificatIssuePage(this.id, {super.key});
  final Object? id;

  @override
  ConsumerState<CertificatIssuePage> createState() => _CertificatIssuePageState();
}

class _CertificatIssuePageState extends ConsumerState<CertificatIssuePage> {
  bool _busy = false;
  String? _warning, _error;

  Future<void> _issue({bool confirm = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).post<Map>('/vet/certificats/${widget.id}/issue', body: confirm ? {'confirmer': true} : <String, dynamic>{});
      if (!mounted) return;
      showInfo(context, 'Certificat émis.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.code == 'confirmation_requise') {
          _warning = e.message;
        } else {
          _error = e.message;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Émettre le certificat')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Une fois émis, le certificat reçoit son numéro et son QR code de vérification : il n\'est plus modifiable (seulement annulable).'),
        const SizedBox(height: 16),
        if (_warning != null)
          Card(
            color: Colors.amber.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [const Icon(Icons.warning_amber_rounded), const SizedBox(width: 8), const Expanded(child: Text('Attention', style: TextStyle(fontWeight: FontWeight.bold)))]),
                const SizedBox(height: 6),
                Text(_warning!),
              ]),
            ),
          ),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: TextStyle(color: scheme.error))),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.verified_outlined),
          label: Text(_warning == null ? 'Émettre le certificat' : 'Émettre malgré l\'avertissement'),
          onPressed: _busy ? null : () => _issue(confirm: _warning != null),
        ),
      ]),
    );
  }
}

final vetCertificatsModule = ModuleSpec(
  id: 'vet_certificats',
  title: 'Certificats de santé',
  icon: Icons.verified_outlined,
  listPath: '/vet/certificats',
  filters: const [FilterSpec('statut', {'': 'Tous', 'brouillon': 'Brouillons', 'emis': 'Émis', 'annule': 'Annulés'})],
  itemTitle: (r) => _join([r['numero'] ?? 'Brouillon', r['client']]),
  itemSubtitle: (r) => _join([modelesCertificat['${r['modele']}'], especesCertificat['${r['espece']}'], fmtDate(r['date_examen'])]),
  itemTrailing: (r) => statutsCertificat['${r['statut']}'] ?? '${r['statut']}',
  detailPath: '/vet/certificats/{id}',
  detailTitle: (r) => _join([r['numero'] ?? 'Brouillon', modelesCertificat['${r['modele']}']]),
  detailHeader: (c, r) {
    final client = r['client'];
    final nom = client is Map ? '${client['nom'] ?? ''}' : '';
    return nom.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Client : $nom'));
  },
  detail: const [
    ColumnSpec('statut', 'Statut', fmt: Fmt.label, labels: statutsCertificat),
    ColumnSpec('modele', 'Type', fmt: Fmt.label, labels: modelesCertificat),
    ColumnSpec('espece', 'Espèce', fmt: Fmt.label, labels: especesCertificat),
    ColumnSpec('effectif', 'Effectif', fmt: Fmt.number),
    ColumnSpec('date_examen', 'Examen', fmt: Fmt.date),
    ColumnSpec('lieu_examen', 'Lieu'),
    ColumnSpec('identification', 'Identification'),
    ColumnSpec('constat', 'Constat'),
    ColumnSpec('vaccins', 'Vaccins et traitements'),
    ColumnSpec('destination', 'Destination'),
    ColumnSpec('valide_jusqu', 'Valable jusqu\'au', fmt: Fmt.date),
    ColumnSpec('url_verification', 'Vérification publique (QR code)'),
  ],
  actions: [
    ActionSpec('Modifier', '/vet/certificats',
        icon: Icons.edit_outlined, fields: _champsCertificat, prefill: true, idKey: 'id', visible: _brouillon, successMessage: 'Certificat mis à jour.'),
    ActionSpec('Émettre', '', needs: 'POST /vet/certificats/{id}/issue', icon: Icons.verified_outlined, visible: _brouillon, page: (id) => CertificatIssuePage(id)),
    ActionSpec('Facturer', '/vet/certificats/{id}/bill',
        icon: Icons.receipt_long_outlined, visible: _emis, confirm: 'Créer une facture brouillon pour ce certificat ?', successMessage: 'Facture brouillon créée : indiquez le prix puis émettez-la.'),
    ActionSpec('Annuler le certificat', '/vet/certificats/{id}/cancel',
        icon: Icons.block,
        visible: _emis,
        destructive: true,
        fields: const [FieldSpec('motif', 'Motif de l\'annulation', type: FieldType.multiline, required: true)],
        successMessage: 'Certificat annulé.'),
    ActionSpec('Supprimer le brouillon', '/vet/certificats/{id}/delete',
        icon: Icons.delete_outline, visible: _brouillon, destructive: true, confirm: 'Supprimer ce brouillon ?', successMessage: 'Brouillon supprimé.'),
  ],
  create: const CreateSpec('Certificat', '/vet/certificats', _champsCertificat, successMessage: 'Brouillon enregistré : relisez-le puis émettez-le.'),
  emptyText: 'Aucun certificat.',
);
