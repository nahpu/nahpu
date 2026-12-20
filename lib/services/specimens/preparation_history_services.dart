import 'package:drift/drift.dart' as db;
import 'package:nahpu/services/common/io_services.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/database/specimen_queries.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/providers/specimens.dart';
import 'package:nahpu/services/settings/controlled_vocabulary_services.dart';

/// Saves and removes the dated preparation steps of a specimen.
class PreparationHistoryServices extends AppServices {
  const PreparationHistoryServices({required super.ref});

  Future<int> addEntry(
    String specimenUuid, {
    String? date,
    String? method,
    String? notes,
  }) async {
    final id = await PreparationHistoryQuery(dbAccess).insertEntry(
      PreparationHistoryCompanion.insert(
        specimenUuid: specimenUuid,
        preparationDate: db.Value(_clean(date)),
        preparationMethod: db.Value(_clean(method)),
        preparationNotes: db.Value(_clean(notes)),
      ),
    );
    _invalidate(specimenUuid);
    return id;
  }

  Future<void> updateEntry(
    String specimenUuid,
    int id, {
    String? date,
    String? method,
    String? notes,
  }) async {
    await PreparationHistoryQuery(dbAccess).updateEntry(
      id,
      PreparationHistoryCompanion(
        preparationDate: db.Value(_clean(date)),
        preparationMethod: db.Value(_clean(method)),
        preparationNotes: db.Value(_clean(notes)),
      ),
    );
    _invalidate(specimenUuid);
  }

  Future<void> deleteEntry(String specimenUuid, int id) async {
    await PreparationHistoryQuery(dbAccess).deleteEntry(id);
    _invalidate(specimenUuid);
  }

  void _invalidate(String specimenUuid) {
    ref.invalidate(preparationHistoryProvider(specimenUuid));
    // A new method joins the stored values the vocabulary offers.
    ref.invalidate(
      effectiveUserDefinedFieldProvider(preparationHistoryMethodPrefKey),
    );
  }

  /// Blank text is stored as null, so empty fields do not count as values.
  String? _clean(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
