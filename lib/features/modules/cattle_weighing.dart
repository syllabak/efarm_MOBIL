import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session.dart';
import '../../ui/common.dart';
import '../../ui/tr_text.dart';

/// Pesée groupée du troupeau : un poids (kg) par animal présent, enregistré en une fois (`POST /cattle/weighing`).
/// Les animaux sans poids saisi sont ignorés ; chaque pesée devient un événement de la fiche de l'animal (gain moyen quotidien recalculé).
class CattleWeighingPage extends ConsumerStatefulWidget {
  const CattleWeighingPage({super.key});

  @override
  ConsumerState<CattleWeighingPage> createState() => _CattleWeighingPageState();
}

class _CattleWeighingPageState extends ConsumerState<CattleWeighingPage> {
  DateTime _jour = DateTime.now();
  List<Map<String, dynamic>> _animaux = [];
  final _poids = <int, TextEditingController>{};
  bool _loading = true, _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _poids.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tous = await ref.read(apiProvider).listAll('/cattle', query: {'statut': 'present'});
      _animaux = tous;
      for (final a in _animaux) {
        _poids.putIfAbsent(_id(a), () => TextEditingController());
      }
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _loading = false);
  }

  int _id(Map<String, dynamic> a) => int.parse('${a['id']}');

  /// Poids saisis (kg) par identifiant d'animal ; une valeur illisible ou négative est ignorée.
  Map<String, num> _saisies() {
    final out = <String, num>{};
    for (final e in _poids.entries) {
      final v = num.tryParse(e.value.text.trim().replaceAll(',', '.'));
      if (v != null && v > 0) out['${e.key}'] = v;
    }
    return out;
  }

  Future<void> _save() async {
    final poids = _saisies();
    if (poids.isEmpty) {
      showInfo(context, 'Aucun poids saisi.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).post('/cattle/weighing', body: {'jour': isoDate(_jour), 'poids': poids});
      if (!mounted) return;
      showInfo(context, '${poids.length} pesée${poids.length > 1 ? 's' : ''} enregistrée${poids.length > 1 ? 's' : ''}.');
      for (final c in _poids.values) {
        c.clear();
      }
      setState(() {});
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saisis = _saisies().length;
    return Scaffold(
      appBar: AppBar(title: const Text('Pesée du troupeau')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorView(_error!, onRetry: _load)
              : Column(children: [
                  ListTile(
                    leading: const Icon(Icons.event),
                    title: Text(fmtDate(isoDate(_jour))),
                    trailing: const Icon(Icons.edit_calendar_outlined),
                    onTap: () async {
                      final d = await showDatePicker(context: context, initialDate: _jour, firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now());
                      if (d != null) setState(() => _jour = d);
                    },
                  ),
                  Expanded(
                    child: _animaux.isEmpty
                        ? const EmptyView('Aucun animal présent.')
                        : ListView.builder(
                            itemCount: _animaux.length,
                            itemBuilder: (c, i) {
                              final a = _animaux[i];
                              final dernier = a['poids'];
                              return ListTile(
                                title: Text('${a['numero']}${a['nom'] != null && '${a['nom']}'.isNotEmpty ? ' · ${a['nom']}' : ''}'),
                                subtitle: Text(dernier != null ? 'Dernier poids : ${fmtNum(dernier, digits: 1)} kg' : 'Aucun poids enregistré'),
                                trailing: SizedBox(
                                  width: 110,
                                  child: TextField(
                                    controller: _poids[_id(a)],
                                    onChanged: (_) => setState(() {}),
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    textAlign: TextAlign.end,
                                    decoration: const InputDecoration(suffixText: 'kg', isDense: true),
                                  ),
                                ),
                              );
                            }),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Expanded(child: Text('$saisis ${saisis > 1 ? 'animaux pesés' : 'animal pesé'}', style: Theme.of(context).textTheme.titleMedium)),
                      FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save), label: const Text('Enregistrer')),
                    ]),
                  ),
                ]),
    );
  }
}
