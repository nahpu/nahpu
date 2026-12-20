import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/types/export.dart';

/// Returns the database fields available to a template for [recordType].
Map<String, List<String>> availableTemplateFieldGroups(
  Database db,
  RecordType recordType, {
  String selectedTaxon = 'All Taxa',
}) {
  final groups = <String, List<String>>{};
  final Set<String> allowedTables;
  switch (recordType) {
    case RecordType.none:
      allowedTables = {'personnel', 'project'};
      break;
    case RecordType.narrative:
      allowedTables = {'narrative', 'site', 'geography', 'personnel'};
      break;
    case RecordType.site:
      allowedTables = {
        'site',
        'geography',
        'siteAttribute',
        'fossilSite',
        'personnel',
        'coordinate',
      };
      break;
    case RecordType.collEvent:
      allowedTables = {
        'collEvent',
        'site',
        'geography',
        'siteAttribute',
        'fossilSite',
        'environment',
        'coordinate',
        'collMethod',
        'collPersonnel',
      };
      break;
    case RecordType.specimenRecord:
    case RecordType.specimenParts:
    case RecordType.symbionts:
      allowedTables = {
        'specimen',
        'taxonomy',
        'personnel',
        'project',
        'collEvent',
        'collMethod',
        'site',
        'geography',
        'siteAttribute',
        'fossilSite',
        'coordinate',
        'environment',
        'mammalAttribute',
        'birdAttribute',
        'herpAttribute',
        'invertebrateAttribute',
        'fishAttribute',
        'fossilAttribute',
        'specimenPart',
      };
      if (recordType == RecordType.symbionts) {
        allowedTables
          ..remove('specimenPart')
          ..addAll({'symbiont', 'symbiontDetection'});
      }
      if (selectedTaxon == 'Mammals') {
        allowedTables.remove('birdAttribute');
        allowedTables.remove('herpAttribute');
        allowedTables.remove('invertebrateAttribute');
        allowedTables.remove('fishAttribute');
      } else if (selectedTaxon == 'Birds') {
        allowedTables.remove('mammalAttribute');
        allowedTables.remove('herpAttribute');
        allowedTables.remove('invertebrateAttribute');
        allowedTables.remove('fishAttribute');
      } else if (selectedTaxon == 'Herpetofauna') {
        allowedTables.remove('mammalAttribute');
        allowedTables.remove('birdAttribute');
        allowedTables.remove('invertebrateAttribute');
        allowedTables.remove('fishAttribute');
      } else if (selectedTaxon == 'Fossils') {
        allowedTables.removeAll({
          'mammalAttribute',
          'birdAttribute',
          'herpAttribute',
          'invertebrateAttribute',
          'fishAttribute',
        });
        // 'Arthropods' is the pre-v22 label, still stored on templates
        // saved before the rename.
      } else if (selectedTaxon == 'Invertebrates' ||
          selectedTaxon == 'Arthropods' ||
          selectedTaxon == 'Aquatic invertebrates') {
        allowedTables.remove('mammalAttribute');
        allowedTables.remove('birdAttribute');
        allowedTables.remove('herpAttribute');
        allowedTables.remove('fishAttribute');
      } else if (selectedTaxon == 'Fishes') {
        allowedTables.remove('mammalAttribute');
        allowedTables.remove('birdAttribute');
        allowedTables.remove('herpAttribute');
        allowedTables.remove('invertebrateAttribute');
      }
      break;
  }

  for (final table in db.allTables) {
    final tableName = table.actualTableName;
    if (allowedTables.contains(tableName)) {
      groups[tableName] = table.$columns
          .map((column) => '$tableName::${column.name}')
          .toList(growable: false);
    }
  }
  if (recordType != RecordType.none) {
    groups['media'] = const ['media::media'];
  }
  return groups;
}
