part of 'database.dart';

typedef _MigrationStep = Future<void> Function(Migrator migrator);

/// Coordinates upgrades through the canonical v11 schema before applying
/// release-specific migrations.
class _MigrationCoordinator {
  const _MigrationCoordinator(this.db);

  final Database db;

  /// Runs every step in one transaction, so a failed attempt leaves the file
  /// exactly as it was at [from] and the next launch retries from a clean
  /// state. Releases up to v1.3.0 ran the steps without one;
  /// [_PartialAttemptDetector] resumes the files those attempts left behind.
  Future<void> upgrade(Migrator migrator, int from, int to) async {
    // A no-op inside a transaction, so it is set first.
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await db.transaction(() async {
      await _upgrade(migrator, from, to);
      // Written with the schema changes, so a crash between this commit and
      // Drift's own version write cannot leave a migrated file at [from].
      await db.customStatement('PRAGMA user_version = $to');
    });
  }

  Future<void> _upgrade(Migrator migrator, int from, int to) async {
    var currentVersion = await _PartialAttemptDetector(
      db,
    ).resumeVersion(from, to);
    if (currentVersion < 11) {
      await _LegacyMigration(db).upgradeToV11(migrator, currentVersion);
      currentVersion = 11;
    }

    final releaseSteps = <int, _MigrationStep>{
      11: (m) => _Version12Migration(db).upgrade(m),
      12: (m) => _Version13Migration(db).upgrade(m),
      13: (m) => _Version14Migration(db).upgrade(m),
      14: (m) => _Version15Migration(db).upgrade(m),
      15: (m) => _Version16Migration(db).upgrade(m),
      16: (m) => _Version17Migration(db).upgrade(m),
      17: (m) => _Version18Migration(db).upgrade(m),
      18: (m) => _Version19Migration(db).upgrade(m),
      19: (m) => _Version20Migration(db).upgrade(m),
      20: (m) => _Version21Migration(db).upgrade(m),
      21: (m) => _Version22Migration(db).upgrade(m),
      22: (m) => _Version23Migration(db).upgrade(m),
      23: (m) => _Version24Migration(db).upgrade(m),
      24: (m) => _Version25Migration(db).upgrade(m),
      25: (m) => _Version26Migration(db).upgrade(m),
      26: (m) => _Version27Migration(db).upgrade(m),
    };
    while (currentVersion < to) {
      final step = releaseSteps[currentVersion];
      if (step == null) {
        throw StateError(
          'No database migration from v$currentVersion to '
          'v${currentVersion + 1}.',
        );
      }
      await step(migrator);
      currentVersion++;
    }
  }
}

/// Adds `preparationHistory`, the aquatic coordinate and habitat columns, and
/// custom-field triggers that know the aquatic and paleontology formats.
class _Version27Migration {
  const _Version27Migration(this.db);

  final Database db;

  /// Columns added in v27, as (table, column, definition).
  static const List<(String, String, String)> _columns = [
    ('coordinate', 'endDecimalLatitude', 'endDecimalLatitude REAL'),
    ('coordinate', 'endDecimalLongitude', 'endDecimalLongitude REAL'),
    ('coordinate', 'minimumDepthInMeters', 'minimumDepthInMeters REAL'),
    ('coordinate', 'maximumDepthInMeters', 'maximumDepthInMeters REAL'),
    ('siteAttribute', 'microhabitat', 'microhabitat TEXT'),
  ];

  Future<void> upgrade(Migrator migrator) async {
    // Raw SQL so later schema changes to the generated table do not change
    // what this step creates. `IF NOT EXISTS` lets an interrupted attempt rerun.
    await db.customStatement(_v27PreparationHistoryTable);
    await db.customStatement(_v27PreparationHistorySpecimenIdx);
    for (final (table, name, definition) in _columns) {
      if (!(await _columnNames(table)).contains(name)) {
        await db.customStatement('ALTER TABLE "$table" ADD COLUMN $definition');
      }
    }
    // Recreated so custom fields scoped to `aquaticInvertebrates` and
    // `paleontology` match their specimens.
    for (final name in const [
      'custom_field_value_validate_insert',
      'custom_field_value_validate_update',
    ]) {
      await db.customStatement('DROP TRIGGER IF EXISTS $name');
    }
    await migrator.create(db.customFieldValueValidateInsert);
    await migrator.create(db.customFieldValueValidateUpdate);
    await _validate();
  }

  Future<void> _validate() async {
    await db._requireTable('preparationHistory');
    for (final (table, name, _) in _columns) {
      if (!(await _columnNames(table)).contains(name)) {
        throw StateError('Database migration is missing $table.$name.');
      }
    }
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info("$table")', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }
}

const String _v27PreparationHistoryTable = '''
CREATE TABLE IF NOT EXISTS preparationHistory (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  specimenUuid TEXT NOT NULL,
  preparationDate TEXT,
  preparationMethod TEXT,
  preparationNotes TEXT,
  FOREIGN KEY(specimenUuid) REFERENCES specimen(uuid) ON DELETE CASCADE
)''';

const String _v27PreparationHistorySpecimenIdx = '''
CREATE INDEX IF NOT EXISTS preparation_history_specimen_idx
ON preparationHistory(specimenUuid)''';

class _Version26Migration {
  const _Version26Migration(this.db);

  final Database db;

  /// Tables renamed in v26, keyed by their v25 name.
  static const Map<String, String> _tables = {
    'parasite': 'symbiont',
    'parasiteDetection': 'symbiontDetection',
    'parasiteIndividual': 'symbiontIndividual',
  };

  /// Columns renamed in v26 as (table, v25 name, v26 name), using the v26
  /// table names.
  static const List<(String, String, String)> _columns = [
    ('symbiont', 'parasiteID', 'symbiontID'),
    ('symbiont', 'parasiteUuid', 'symbiontUuid'),
    ('symbiontDetection', 'parasiteExamined', 'symbiontExamined'),
    ('symbiontDetection', 'parasiteDetected', 'symbiontDetected'),
    ('symbiontIndividual', 'parasiteID', 'symbiontID'),
    ('customFieldValue', 'parasiteId', 'symbiontId'),
  ];

  static const List<String> _legacyIndexes = [
    'parasite_uuid_idx',
    'parasite_specimen_idx',
    'parasite_detection_specimen_idx',
    'parasite_individual_individual_idx',
    'custom_field_parasite_value_idx',
  ];

  Future<void> upgrade(Migrator migrator) async {
    // Before the counts, which would otherwise read the leftover.
    await db._dropStrayParasiteIndividual();
    final counts = <String, int>{};
    for (final entry in _tables.entries) {
      counts[entry.value] = await _rowCount(await _currentName(entry));
    }

    // Dropped first: the triggers join `parasite` and read
    // `customFieldValue.parasiteId`, and SQLite rejects a rename while any
    // trigger fails to resolve.
    for (final name in const [
      'custom_field_value_validate_insert',
      'custom_field_value_validate_update',
    ]) {
      await db.customStatement('DROP TRIGGER IF EXISTS $name');
    }
    for (final name in _legacyIndexes) {
      await db.customStatement('DROP INDEX IF EXISTS $name');
    }

    // `legacy_alter_table` stays off, so SQLite also rewrites the foreign keys
    // that point at the renamed tables.
    for (final entry in _tables.entries) {
      await db._renameTableIfPresent(entry.key, entry.value);
    }
    // Drift does not run `onUpgrade` in a transaction, so an interrupted
    // attempt can leave some columns renamed while the version stays at v25.
    for (final (table, legacy, name) in _columns) {
      final columns = await _columnNames(table);
      if (columns.contains(legacy) && columns.contains(name)) {
        throw StateError('Expected exactly one of $table.$legacy or $name.');
      }
      if (columns.contains(legacy)) {
        await db.customStatement(
          'ALTER TABLE "$table" RENAME COLUMN "$legacy" TO "$name"',
        );
      }
    }
    if (!(await _columnNames('symbiont')).contains('interactionType')) {
      await migrator.addColumn(db.symbiont, db.symbiont.interactionType);
      // Every record kept before v26 was a parasite.
      await db.customStatement(
        "UPDATE symbiont SET interactionType = 'Parasitic'",
      );
    }
    await db.customStatement(
      "UPDATE customFieldDefinition SET uiSection = 'symbiont' "
      "WHERE uiSection = 'parasite'",
    );

    for (final name in const [
      'symbiont_uuid_idx',
      'symbiont_specimen_idx',
      'symbiont_detection_specimen_idx',
      'symbiont_individual_individual_idx',
      'custom_field_symbiont_value_idx',
    ]) {
      await db.customStatement('DROP INDEX IF EXISTS $name');
    }
    await migrator.create(db.symbiontUuidIdx);
    await migrator.create(db.symbiontSpecimenIdx);
    await migrator.create(db.symbiontDetectionSpecimenIdx);
    await migrator.create(db.symbiontIndividualIndividualIdx);
    await migrator.create(db.customFieldSymbiontValueIdx);
    await migrator.create(db.customFieldValueValidateInsert);
    await migrator.create(db.customFieldValueValidateUpdate);
    await _validate(counts);
  }

  /// Returns the name a renamed table has before this step finishes.
  Future<String> _currentName(MapEntry<String, String> table) async {
    if (await db._tableExists(table.key)) return table.key;
    await db._requireTable(table.value);
    return table.value;
  }

  Future<void> _validate(Map<String, int> expectedCounts) async {
    for (final entry in _tables.entries) {
      if (await db._tableExists(entry.key)) {
        throw StateError('Database migration retained the ${entry.key} table.');
      }
      if (await _rowCount(entry.value) != expectedCounts[entry.value]) {
        throw StateError('Database migration lost ${entry.value} records.');
      }
    }
    for (final (table, legacy, name) in _columns) {
      final columns = await _columnNames(table);
      if (columns.contains(legacy) || !columns.contains(name)) {
        throw StateError('Database migration did not rename $table.$legacy.');
      }
    }
    final legacySections = await db
        .customSelect(
          "SELECT 1 FROM customFieldDefinition WHERE uiSection = 'parasite'",
          readsFrom: const {},
        )
        .get();
    if (legacySections.isNotEmpty) {
      throw StateError('Database migration retained parasite custom fields.');
    }
    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
  }

  Future<int> _rowCount(String table) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS count FROM "$table"',
          readsFrom: const {},
        )
        .getSingle();
    return row.read<int>('count');
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info("$table")', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }
}

class _Version25Migration {
  const _Version25Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    final table = await _currentTable();
    final parasiteCount = await _rowCount(table);
    final columns = await _columnNames(table);
    final hasIdentifier = columns.contains('identifierID');
    final hasDeterminer = columns.contains('determinerID');
    // Drift does not run `onUpgrade` in a transaction, so an interrupted
    // attempt can leave the column renamed while the version stays at v24.
    if (hasIdentifier && hasDeterminer) {
      throw StateError(
        'Expected exactly one of parasite.identifierID or determinerID.',
      );
    }
    // Raw SQL because the generated `symbiont` table is the v26 shape.
    if (hasIdentifier) {
      await db.customStatement(
        'ALTER TABLE "$table" RENAME COLUMN identifierID TO determinerID',
      );
    } else if (!hasDeterminer) {
      await _addColumn(table, 'determinerID TEXT REFERENCES personnel(uuid)');
    }
    await _addColumnIfMissing(
      table,
      'collectorID',
      'collectorID TEXT REFERENCES personnel(uuid)',
    );
    await _addColumnIfMissing(table, 'dateDetermined', 'dateDetermined TEXT');
    await _addColumnIfMissing(
      table,
      'determinationMethod',
      'determinationMethod TEXT',
    );
    await _validate(table, parasiteCount);
  }

  /// Returns `parasite`, or `symbiont` when an earlier attempt that reached
  /// v26 already renamed it.
  Future<String> _currentTable() async {
    if (await db._tableExists('parasite')) return 'parasite';
    await db._requireTable('symbiont');
    return 'symbiont';
  }

  Future<void> _addColumnIfMissing(
    String table,
    String name,
    String definition,
  ) async {
    if ((await _columnNames(table)).contains(name)) return;
    await _addColumn(table, definition);
  }

  Future<void> _addColumn(String table, String definition) {
    return db.customStatement('ALTER TABLE "$table" ADD COLUMN $definition');
  }

  Future<void> _validate(String table, int expectedParasites) async {
    final columns = await _columnNames(table);
    if (columns.contains('identifierID')) {
      throw StateError('Database migration retained parasite.identifierID.');
    }
    if (!columns.containsAll({
      'determinerID',
      'collectorID',
      'dateDetermined',
      'determinationMethod',
    })) {
      throw StateError('Database migration did not add the v25 columns.');
    }
    if (await _rowCount(table) != expectedParasites) {
      throw StateError('Database migration lost parasite records.');
    }
    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
  }

  Future<int> _rowCount(String table) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS count FROM "$table"',
          readsFrom: const {},
        )
        .getSingle();
    return row.read<int>('count');
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info("$table")', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }
}

class _Version24Migration {
  const _Version24Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    final methodCount = await _rowCount(await _methodTable());
    // `legacy_alter_table` stays off, so SQLite also rewrites the
    // `specimen.collMethodID` foreign key to the renamed table.
    await db._renameCollMethodTable();
    await _validate(methodCount);
  }

  /// Returns the collection method table present before the rename.
  ///
  /// Drift does not run `onUpgrade` in a transaction, so an interrupted
  /// attempt can leave the table renamed while the schema version stays at
  /// v23.
  Future<String> _methodTable() async {
    if (await db._tableExists('collEffort')) {
      return 'collEffort';
    }
    await db._requireTable('collMethod');
    return 'collMethod';
  }

  Future<int> _rowCount(String table) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS count FROM $table',
          readsFrom: const {},
        )
        .getSingle();
    return row.read<int>('count');
  }

  Future<void> _validate(int expectedMethods) async {
    await db._requireTable('collMethod');
    if (await db._tableExists('collEffort')) {
      throw StateError('Database migration retained the collEffort table.');
    }
    if (await _rowCount('collMethod') != expectedMethods) {
      throw StateError('Database migration lost collection method records.');
    }
    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
  }
}

class _Version23Migration {
  const _Version23Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    // Drift does not run `onUpgrade` in a transaction, so each step checks for
    // work an interrupted attempt already finished.
    final environmentColumns = await _columnNames('environment');
    if (!environmentColumns.contains('conductivity')) {
      await migrator.addColumn(db.environment, db.environment.conductivity);
    }
    if (!environmentColumns.contains('dissolvedOxygenPercent')) {
      await migrator.addColumn(
        db.environment,
        db.environment.dissolvedOxygenPercent,
      );
    }

    for (final table in <TableInfo<Table, Object?>>[
      db.fishAttribute,
      db.specimenIndividual,
      db.specimenPartIndividual,
    ]) {
      if (!await db._tableExists(table.actualTableName)) {
        await migrator.createTable(table);
      }
    }
    // After an attempt that reached v26, `parasiteIndividual` is already
    // `symbiontIndividual`, and the v26 step recreates its index and the
    // custom-field triggers.
    final symbiontRenamed = await db._symbiontRenameStarted();
    if (symbiontRenamed) {
      await db._dropStrayParasiteIndividual();
    } else if (!await db._tableExists('parasiteIndividual')) {
      await db.customStatement(_v25ParasiteIndividualTable);
    }
    for (final name in const [
      'specimen_individual_specimen_idx',
      'specimen_part_individual_individual_idx',
      'parasite_individual_individual_idx',
    ]) {
      await db.customStatement('DROP INDEX IF EXISTS $name');
    }
    await migrator.create(db.specimenIndividualSpecimenIdx);
    await migrator.create(db.specimenPartIndividualIndividualIdx);
    if (!symbiontRenamed) {
      await db.customStatement(_v25ParasiteIndividualIndividualIdx);
    }

    // Recreated so custom fields scoped to `ichthyology` match `Fishes`
    // specimens.
    for (final name in const [
      'custom_field_value_validate_insert',
      'custom_field_value_validate_update',
    ]) {
      await db.customStatement('DROP TRIGGER IF EXISTS $name');
    }
    // The v25 triggers join `parasite`. With the tables renamed they would not
    // resolve, and SQLite then rejects the later renames.
    if (!symbiontRenamed) {
      await db._createV25CustomFieldValueTriggers();
    }
    await _validate(symbiontRenamed);
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }

  Future<void> _validate(bool symbiontRenamed) async {
    final environmentColumns = await _columnNames('environment');
    if (!environmentColumns.containsAll({
      'conductivity',
      'dissolvedOxygenPercent',
    })) {
      throw StateError(
        'Database migration is missing environmental data columns.',
      );
    }
    for (final name in [
      'fishAttribute',
      'specimenIndividual',
      'specimenPartIndividual',
      symbiontRenamed ? 'symbiontIndividual' : 'parasiteIndividual',
    ]) {
      await db._requireTable(name);
    }
    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
  }
}

class _Version22Migration {
  const _Version22Migration(this.db);

  final Database db;

  /// Persisted `CatalogFmt.name` values, keyed by the taxon-based name they
  /// replace. Catalog formats are stored as disciplines from v22 on.
  static const Map<String, String> _catalogFormats = {
    'mammals': 'mammalogy',
    'birds': 'ornithology',
    'herpetofauna': 'herpetology',
    'arthropods': 'invertebrateZoology',
  };

  Future<void> upgrade(Migrator migrator) async {
    // Dropped first: both triggers compare customFieldDefinition.catalogFormat
    // against specimen.taxonGroup, and the backfills below rewrite both.
    for (final name in const [
      'custom_field_value_validate_insert',
      'custom_field_value_validate_update',
    ]) {
      await db.customStatement('DROP TRIGGER IF EXISTS $name');
    }

    final attributeCount = await _rowCount(await _attributeTable());
    await db._renameTableIfPresent(
      'arthropodAttribute',
      'invertebrateAttribute',
    );

    await db.customStatement(
      "UPDATE specimen SET taxonGroup = 'Invertebrates' "
      "WHERE taxonGroup = 'Arthropods'",
    );
    for (final entry in _catalogFormats.entries) {
      await db.customStatement(
        'UPDATE customFieldDefinition SET catalogFormat = ? '
        'WHERE catalogFormat = ?',
        [entry.value, entry.key],
      );
    }

    await db._createV25CustomFieldValueTriggers();
    await _validate(attributeCount);
  }

  /// Returns the attribute table present before the rename.
  ///
  /// Drift does not run `onUpgrade` in a transaction, so an interrupted
  /// attempt can leave the table renamed while the schema version stays at
  /// v21. Resolving the name here lets the step resume instead of failing on
  /// every later launch.
  Future<String> _attributeTable() async {
    if (await db._tableExists('arthropodAttribute')) {
      return 'arthropodAttribute';
    }
    await db._requireTable('invertebrateAttribute');
    return 'invertebrateAttribute';
  }

  Future<int> _rowCount(String table) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS count FROM $table',
          readsFrom: const {},
        )
        .getSingle();
    return row.read<int>('count');
  }

  Future<int> _count(String sql) async {
    final row = await db.customSelect(sql, readsFrom: const {}).getSingle();
    return row.read<int>('count');
  }

  Future<void> _validate(int expectedAttributes) async {
    await db._requireTable('invertebrateAttribute');
    if (await db._tableExists('arthropodAttribute')) {
      throw StateError(
        'Database migration retained the arthropodAttribute table.',
      );
    }
    if (await _rowCount('invertebrateAttribute') != expectedAttributes) {
      throw StateError(
        'Database migration lost invertebrate attribute records.',
      );
    }

    final staleTaxonGroups = await _count(
      "SELECT COUNT(*) AS count FROM specimen WHERE taxonGroup = 'Arthropods'",
    );
    if (staleTaxonGroups != 0) {
      throw StateError(
        "Database migration retained $staleTaxonGroups 'Arthropods' "
        'specimen(s).',
      );
    }

    final staleFormats = await _count(
      'SELECT COUNT(*) AS count FROM customFieldDefinition '
      'WHERE catalogFormat IS NOT NULL AND catalogFormat NOT IN '
      "('mammalogy', 'ornithology', 'herpetology', 'invertebrateZoology')",
    );
    if (staleFormats != 0) {
      throw StateError(
        'Database migration left $staleFormats unknown custom-field catalog '
        'format(s).',
      );
    }

    // The recreated triggers reject any later edit of a value whose definition
    // no longer matches its specimen. Fail here rather than at the user's next
    // edit. The CASE must stay identical to the one in tables.drift.
    final mismatched = await _count('''
      SELECT COUNT(*) AS count
      FROM customFieldValue v
      JOIN customFieldDefinition d ON d.id = v.fieldDefinitionId
      JOIN specimen s ON s.uuid = v.specimenUuid
      WHERE v.isLegacy = 0
        AND v.specimenUuid IS NOT NULL
        AND d.catalogFormat IS NOT NULL
        AND d.catalogFormat <> CASE lower(s.taxonGroup)
          WHEN 'birds' THEN 'ornithology'
          WHEN 'herpetofauna' THEN 'herpetology'
          WHEN 'invertebrates' THEN 'invertebrateZoology'
          WHEN 'arthropods' THEN 'invertebrateZoology'
          ELSE 'mammalogy' END
    ''');
    if (mismatched != 0) {
      throw StateError(
        'Database migration left $mismatched custom-field value(s) whose '
        'catalog no longer matches their specimen.',
      );
    }

    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v22 migration.');
    }
  }
}

class _Version21Migration {
  const _Version21Migration(this.db);

  final Database db;

  /// Columns moved off `site` and onto the shared `geography` table.
  static const List<String> _geographyColumns = [
    'country',
    'islandGroup',
    'stateProvince',
    'county',
    'municipality',
    'locality',
  ];

  Future<void> upgrade(Migrator migrator) async {
    await migrator.createTable(db.geography);
    final geographyBySite = await _createGeography();
    await _migrateSite(migrator, geographyBySite);
    await _validate();
  }

  /// Inserts one geography row per distinct locality and returns the site to
  /// geography mapping.
  ///
  /// The match keys are built in Dart rather than SQL so migration-time
  /// deduplication folds case exactly the way the running app does. SQLite's
  /// `lower()` only folds ASCII, which would leave accented duplicates behind.
  Future<Map<int, int>> _createGeography() async {
    final rows = await db
        .customSelect(
          'SELECT id, ${_geographyColumns.join(', ')} FROM site ORDER BY id',
          readsFrom: const {},
        )
        .get();

    final idsByMatchKey = <String, int>{};
    final geographyBySite = <int, int>{};
    for (final row in rows) {
      final draft = GeographyDraft(
        country: row.readNullable<String>('country'),
        islandGroup: row.readNullable<String>('islandGroup'),
        stateProvince: row.readNullable<String>('stateProvince'),
        county: row.readNullable<String>('county'),
        municipality: row.readNullable<String>('municipality'),
        locality: row.readNullable<String>('locality'),
      );
      if (draft.isEmpty) continue;

      final siteId = row.read<int>('id');
      final existing = idsByMatchKey[draft.matchKey];
      if (existing != null) {
        geographyBySite[siteId] = existing;
        continue;
      }
      final geographyId = await db
          .into(db.geography)
          .insert(draft.toCompanion());
      idsByMatchKey[draft.matchKey] = geographyId;
      geographyBySite[siteId] = geographyId;
    }
    return geographyBySite;
  }

  Future<void> _migrateSite(
    Migrator migrator,
    Map<int, int> geographyBySite,
  ) async {
    await db.customStatement('PRAGMA legacy_alter_table = ON');
    try {
      await db.customStatement('DROP INDEX IF EXISTS site_project_idx');
      await db.customStatement('ALTER TABLE site RENAME TO siteV20');
      await migrator.createTable(db.site);
      await db.customStatement('''
        INSERT INTO site (
          id,
          siteID,
          projectUuid,
          leadStaffId,
          siteType,
          mediaID,
          remark
        )
        SELECT
          id,
          siteID,
          projectUuid,
          leadStaffId,
          siteType,
          mediaID,
          remark
        FROM siteV20
      ''');
      for (final entry in geographyBySite.entries) {
        await db.customStatement(
          'UPDATE site SET geographyId = ? WHERE id = ?',
          [entry.value, entry.key],
        );
      }
      await db.customStatement('DROP TABLE siteV20');
      await db.customStatement(
        'CREATE INDEX IF NOT EXISTS site_project_idx ON site(projectUuid)',
      );
      await db.customStatement(
        'CREATE INDEX IF NOT EXISTS site_geography_idx ON site(geographyId)',
      );
    } finally {
      await db.customStatement('PRAGMA legacy_alter_table = OFF');
    }
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }

  Future<void> _validate() async {
    await db._requireTable('geography');

    final siteColumns = await _columnNames('site');
    if (!siteColumns.contains('geographyId')) {
      throw StateError('Database migration did not add site.geographyId.');
    }
    final retained = siteColumns.intersection(_geographyColumns.toSet());
    if (retained.isNotEmpty) {
      throw StateError(
        'Database migration retained site geography column(s): '
        '${retained.join(', ')}.',
      );
    }

    final duplicates = await db.customSelect('''
      SELECT COUNT(*) AS count FROM (
        SELECT matchKey FROM geography GROUP BY matchKey HAVING COUNT(*) > 1
      )
    ''', readsFrom: const {}).getSingle();
    if (duplicates.read<int>('count') != 0) {
      throw StateError('Database migration left duplicate geography records.');
    }

    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v21 migration.');
    }
  }
}

class _Version20Migration {
  const _Version20Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    for (final name in const [
      'custom_field_value_validate_insert',
      'custom_field_value_validate_update',
    ]) {
      await db.customStatement('DROP TRIGGER IF EXISTS $name');
    }
    for (final name in const [
      'custom_field_site_value_idx',
      'custom_field_specimen_value_idx',
      'custom_field_part_value_idx',
      'custom_field_parasite_value_idx',
    ]) {
      await db.customStatement('DROP INDEX IF EXISTS $name');
    }

    await db.customStatement(
      'ALTER TABLE customFieldValue RENAME TO customFieldValueV19',
    );
    await db.customStatement(_v25CustomFieldValueTable);
    await db.customStatement('''
      INSERT INTO customFieldValue (
        id,
        fieldDefinitionId,
        projectUuid,
        value,
        unit,
        siteId,
        specimenUuid,
        specimenPartId,
        parasiteId,
        isLegacy
      )
      SELECT
        id,
        fieldDefinitionId,
        projectUuid,
        value,
        unit,
        siteId,
        specimenUuid,
        specimenPartId,
        parasiteId,
        isLegacy
      FROM customFieldValueV19
    ''');
    await db.customStatement('DROP TABLE customFieldValueV19');

    for (final statement in const [
      'CREATE UNIQUE INDEX custom_field_event_value_idx '
          'ON customFieldValue(fieldDefinitionId, eventId) '
          'WHERE eventId IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_site_value_idx '
          'ON customFieldValue(fieldDefinitionId, siteId) '
          'WHERE siteId IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_specimen_value_idx '
          'ON customFieldValue(fieldDefinitionId, specimenUuid) '
          'WHERE specimenUuid IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_part_value_idx '
          'ON customFieldValue(fieldDefinitionId, specimenPartId) '
          'WHERE specimenPartId IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_parasite_value_idx '
          'ON customFieldValue(fieldDefinitionId, parasiteId) '
          'WHERE parasiteId IS NOT NULL',
    ]) {
      await db.customStatement(statement);
    }
    await db._createV25CustomFieldValueTriggers();
    await _validate();
  }

  Future<void> _validate() async {
    final columns = await db
        .customSelect(
          'PRAGMA table_info(customFieldValue)',
          readsFrom: const {},
        )
        .get();
    if (!columns.map((row) => row.read<String>('name')).contains('eventId')) {
      throw StateError(
        'Database migration did not add event custom-field ownership.',
      );
    }
    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError('Database migration introduced foreign-key violations.');
    }
  }
}

class _Version19Migration {
  const _Version19Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    await _migrateSite(migrator);
    await _migrateEnvironment();
    await _migrateMammalAttributes(migrator);
    await _migrateBirdAttributes(migrator);
    await _migrateHerpAttributes(migrator);
    await _migrateArthropodAttributes(migrator);
    await _migrateFossilAttributes(migrator);
    await _validate();
  }

  Future<void> _migrateSite(Migrator migrator) async {
    await db.customStatement('PRAGMA legacy_alter_table = ON');
    try {
      await db.customStatement('ALTER TABLE site RENAME TO siteV18');
      // Spelled out rather than `migrator.createTable(db.site)` so this step
      // keeps producing the v19 shape. The generated table has since moved
      // geography to its own table, and v21 performs that move in turn.
      await db.customStatement('''
        CREATE TABLE site (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          siteID TEXT,
          projectUuid TEXT,
          leadStaffId TEXT,
          siteType TEXT,
          country TEXT,
          islandGroup TEXT,
          stateProvince TEXT,
          county TEXT,
          municipality TEXT,
          mediaID TEXT,
          locality TEXT,
          remark TEXT,
          FOREIGN KEY(mediaID) REFERENCES media(primaryId),
          FOREIGN KEY(leadStaffId) REFERENCES personnel(uuid)
        )
      ''');
      await db.customStatement('''
        INSERT INTO site (
          id,
          siteID,
          projectUuid,
          leadStaffId,
          siteType,
          country,
          stateProvince,
          county,
          municipality,
          mediaID,
          locality,
          remark
        )
        SELECT
          id,
          siteID,
          projectUuid,
          leadStaffId,
          siteType,
          country,
          stateProvince,
          county,
          municipality,
          mediaID,
          locality,
          remark
        FROM siteV18
      ''');
      await migrator.createTable(db.siteAttribute);
      await db.customStatement('''
        INSERT INTO siteAttribute (
          siteID,
          habitatType,
          habitatCondition,
          habitatDescription,
          canopyCover
        )
        SELECT
          id,
          habitatType,
          habitatCondition,
          habitatDescription,
          NULL
        FROM siteV18
      ''');
      await db.customStatement('DROP TABLE siteV18');
      await db.customStatement(
        'CREATE INDEX IF NOT EXISTS site_project_idx ON site(projectUuid)',
      );
    } finally {
      await db.customStatement('PRAGMA legacy_alter_table = OFF');
    }
  }

  Future<void> _migrateEnvironment() async {
    if (await db._tableExists('weather')) {
      await db.customStatement('ALTER TABLE weather RENAME TO environment');
    } else {
      await db._requireTable('environment');
    }
    final columns = await _columnNames('environment');
    for (final definition in const [
      'cloudCover TEXT',
      'rainfallInMm REAL',
      'ambientTemperature REAL',
      'ambientHumidity REAL',
      'waterTemperature REAL',
      'pH REAL',
      'dissolvedOxygen REAL',
      'flowVelocity REAL',
    ]) {
      final name = definition.split(' ').first;
      if (!columns.contains(name)) {
        await db.customStatement(
          'ALTER TABLE environment ADD COLUMN $definition',
        );
      }
    }
  }

  Future<void> _migrateMammalAttributes(Migrator migrator) async {
    final columns = await _columnNames('mammalAttribute');
    final lifeStageExpression = columns.contains('age')
        ? '''CASE age
          WHEN 0 THEN 'Adult'
          WHEN 1 THEN 'Subadult'
          WHEN 2 THEN 'Juvenile'
          WHEN 3 THEN 'Unknown'
          ELSE NULL
        END'''
        : columns.contains('lifeStage')
        ? 'lifeStage'
        : 'NULL';
    await db.customStatement(
      'ALTER TABLE mammalAttribute RENAME TO mammalAttributeV18',
    );
    await migrator.createTable(db.mammalAttribute);
    await db.customStatement('''
      INSERT INTO mammalAttribute (
        specimenUuid,
        showBatFields,
        totalLength,
        tailLength,
        hindFootLength,
        earLength,
        forearm,
        tibia,
        showEchoFields,
        echolocation,
        frequencyMax,
        frequencyMin,
        frequencyAtMaxEnergy,
        duration,
        weight,
        weightUnit,
        accuracy,
        accuracySpecify,
        sex,
        lifeStage,
        testisPosition,
        testisLength,
        testisWidth,
        epididymisAppearance,
        reproductiveStage,
        leftPlacentalScars,
        rightPlacentalScars,
        mammaeCondition,
        mammaeInguinalCount,
        mammaeAxillaryCount,
        mammaeAbdominalCount,
        vaginaOpening,
        pubicSymphysis,
        embryoLeftCount,
        embryoRightCount,
        embryoCR,
        remark
      )
      SELECT
        specimenUuid,
        showBatFields,
        totalLength,
        tailLength,
        hindFootLength,
        earLength,
        forearm,
        tibia,
        showEchoFields,
        echolocation,
        frequencyMax,
        frequencyMin,
        frequencyAtMaxEnergy,
        duration,
        weight,
        weightUnit,
        accuracy,
        accuracySpecify,
        sex,
        $lifeStageExpression,
        testisPosition,
        testisLength,
        testisWidth,
        epididymisAppearance,
        reproductiveStage,
        leftPlacentalScars,
        rightPlacentalScars,
        mammaeCondition,
        mammaeInguinalCount,
        mammaeAxillaryCount,
        mammaeAbdominalCount,
        vaginaOpening,
        pubicSymphysis,
        embryoLeftCount,
        embryoRightCount,
        embryoCR,
        remark
      FROM mammalAttributeV18
    ''');
    await db.customStatement('DROP TABLE mammalAttributeV18');
  }

  Future<void> _migrateBirdAttributes(Migrator migrator) async {
    if (!(await _columnNames('birdAttribute')).contains('lifeStage')) {
      await migrator.addColumn(db.birdAttribute, db.birdAttribute.lifeStage);
    }
  }

  Future<void> _migrateHerpAttributes(Migrator migrator) async {
    final columns = await _columnNames('herpAttribute');
    final lifeStageExpression = columns.contains('age')
        ? '''CASE age
          WHEN 0 THEN 'Adult'
          WHEN 1 THEN 'Juvenile'
          WHEN 2 THEN 'Neonate'
          WHEN 3 THEN 'Metamorph'
          WHEN 4 THEN 'Unknown'
          ELSE NULL
        END'''
        : columns.contains('lifeStage')
        ? 'lifeStage'
        : 'NULL';
    await db.customStatement(
      'ALTER TABLE herpAttribute RENAME TO herpAttributeV18',
    );
    await migrator.createTable(db.herpAttribute);
    await db.customStatement('''
      INSERT INTO herpAttribute (
        specimenUuid,
        sex,
        lifeStage,
        weight,
        weightUnit,
        svl,
        remark
      )
      SELECT
        specimenUuid,
        sex,
        $lifeStageExpression,
        weight,
        weightUnit,
        svl,
        remark
      FROM herpAttributeV18
    ''');
    await db.customStatement('DROP TABLE herpAttributeV18');
  }

  Future<void> _migrateArthropodAttributes(Migrator migrator) async {
    final columns = await _columnNames('arthropodAttribute');
    final lifeStageExpression = columns.contains('lifeStage')
        ? 'lifeStage'
        : 'NULL';
    final casteExpression = columns.contains('caste') ? 'caste' : 'NULL';
    await db.customStatement(
      'ALTER TABLE arthropodAttribute RENAME TO arthropodAttributeV18',
    );
    // Spelled out rather than `migrator.createTable(db.arthropodAttribute)` so
    // this step keeps producing the v19 shape. v22 renamed the generated table
    // to `invertebrateAttribute`.
    await db.customStatement('''
      CREATE TABLE arthropodAttribute (
        specimenUuid TEXT NOT NULL,
        headWidth REAL,
        bodyLength REAL,
        wingspanUpper REAL,
        wingspanLower REAL,
        sex INT,
        lifeStage TEXT,
        caste INT,
        hostOrganism TEXT,
        hostPart TEXT,
        remark TEXT,
        FOREIGN KEY(specimenUuid) REFERENCES specimen(uuid)
      )
    ''');
    await db.customStatement('''
      INSERT INTO arthropodAttribute (
        specimenUuid,
        headWidth,
        bodyLength,
        wingspanUpper,
        wingspanLower,
        sex,
        hostOrganism,
        hostPart,
        lifeStage,
        caste,
        remark
      )
      SELECT
        specimenUuid,
        headWidth,
        bodyLength,
        wingspanUpper,
        wingspanLower,
        sex,
        hostOrganism,
        hostPart,
        $lifeStageExpression,
        $casteExpression,
        remark
      FROM arthropodAttributeV18
    ''');
    await db.customStatement('DROP TABLE arthropodAttributeV18');
  }

  Future<void> _migrateFossilAttributes(Migrator migrator) async {
    final columns = await _columnNames('fossilAttribute');
    for (final column in [
      db.fossilAttribute.sex,
      db.fossilAttribute.ontogeneticStage,
      db.fossilAttribute.weight,
      db.fossilAttribute.weightUnit,
      db.fossilAttribute.remark,
    ]) {
      if (!columns.contains(column.name)) {
        await migrator.addColumn(db.fossilAttribute, column);
      }
    }
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }

  Future<void> _validate() async {
    for (final table in const [
      'siteAttribute',
      'environment',
      'mammalAttribute',
      'birdAttribute',
      'herpAttribute',
      'arthropodAttribute',
      'fossilAttribute',
    ]) {
      await db._requireTable(table);
    }
    if (await db._tableExists('weather')) {
      throw StateError('Database migration retained the weather table.');
    }

    final expectedColumns = {
      'site': {'islandGroup'},
      'siteAttribute': {
        'siteID',
        'habitatType',
        'habitatCondition',
        'habitatDescription',
        'canopyCover',
      },
      'environment': {
        'cloudCover',
        'rainfallInMm',
        'ambientTemperature',
        'ambientHumidity',
        'waterTemperature',
        'pH',
        'dissolvedOxygen',
        'flowVelocity',
      },
      'mammalAttribute': {'lifeStage'},
      'birdAttribute': {'lifeStage'},
      'herpAttribute': {'lifeStage'},
      'arthropodAttribute': {'lifeStage', 'caste'},
      'fossilAttribute': {
        'sex',
        'ontogeneticStage',
        'weight',
        'weightUnit',
        'remark',
      },
    };
    for (final entry in expectedColumns.entries) {
      final columns = await db
          .customSelect('PRAGMA table_info(${entry.key})', readsFrom: const {})
          .get();
      final names = columns.map((row) => row.read<String>('name')).toSet();
      if (!names.containsAll(entry.value)) {
        throw StateError(
          'Database migration did not add the v19 columns to ${entry.key}.',
        );
      }
    }

    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v19 migration.');
    }
  }
}

class _Version18Migration {
  const _Version18Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    await db.customStatement(
      'ALTER TABLE customFieldValue RENAME TO customFieldValueV17',
    );
    await db.customStatement(
      'ALTER TABLE customFieldDefinition RENAME TO customFieldDefinitionV17',
    );
    await migrator.createTable(db.customFieldDefinition);
    await db.customStatement(_v25CustomFieldValueTable);

    final definitions = await db
        .customSelect(
          'SELECT * FROM customFieldDefinitionV17 ORDER BY id',
          readsFrom: const {},
        )
        .get();
    for (final row in definitions) {
      final id = row.read<int>('id');
      final hasLegacyValues = await db
          .customSelect(
            'SELECT 1 FROM customFieldValueV17 '
            'WHERE fieldDefinitionId = ? LIMIT 1',
            variables: [Variable.withInt(id)],
            readsFrom: const {},
          )
          .getSingleOrNull();
      final rawType = row.readNullable<String>('type') ?? 'text';
      final rawSection =
          row.readNullable<String>('uiSection') ?? 'specimenAttribute';
      await db
          .into(db.customFieldDefinition)
          .insert(
            CustomFieldDefinitionCompanion.insert(
              id: Value(id),
              uuid: const Uuid().v4(),
              name: row.readNullable<String>('name')?.trim().isNotEmpty == true
                  ? row.read<String>('name').trim()
                  : 'Legacy custom field $id',
              type: switch (rawType.split('.').last) {
                'numeric' => 'number',
                'boolean' => 'boolean',
                'dropdown' => 'dropdown',
                _ => 'text',
              },
              uiSection: switch (rawSection.split('.').last) {
                'siteHabitat' => 'siteAttribute',
                'siteAttribute' => 'siteAttribute',
                _ => 'specimenAttribute',
              },
              scope: 'global',
              options: Value(row.readNullable<String>('options')),
              isArchived: Value(hasLegacyValues != null ? 1 : 0),
              createdAt: Value(row.readNullable<String>('createdAt')),
              updatedAt: Value(row.readNullable<String>('updatedAt')),
            ),
          );
    }

    final values = await db
        .customSelect(
          'SELECT * FROM customFieldValueV17 ORDER BY id',
          readsFrom: const {},
        )
        .get();
    for (final row in values) {
      await db
          .into(db.customFieldValue)
          .insert(
            CustomFieldValueCompanion.insert(
              id: Value(row.read<int>('id')),
              fieldDefinitionId: row.read<int>('fieldDefinitionId'),
              projectUuid: Value(row.readNullable<String>('projectUuid')),
              value: row.readNullable<String>('value') ?? '',
              unit: Value(row.readNullable<String>('unit')),
              isLegacy: const Value(1),
            ),
          );
    }

    await db.customStatement('DROP TABLE customFieldValueV17');
    await db.customStatement('DROP TABLE customFieldDefinitionV17');
    await _createIndexesAndTriggers(migrator);
    await _validate();
  }

  Future<void> _createIndexesAndTriggers(Migrator migrator) async {
    for (final statement in const [
      'CREATE UNIQUE INDEX custom_field_site_value_idx '
          'ON customFieldValue(fieldDefinitionId, siteId) '
          'WHERE siteId IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_specimen_value_idx '
          'ON customFieldValue(fieldDefinitionId, specimenUuid) '
          'WHERE specimenUuid IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_part_value_idx '
          'ON customFieldValue(fieldDefinitionId, specimenPartId) '
          'WHERE specimenPartId IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_parasite_value_idx '
          'ON customFieldValue(fieldDefinitionId, parasiteId) '
          'WHERE parasiteId IS NOT NULL',
      'CREATE UNIQUE INDEX custom_field_template_target_idx '
          "ON customFieldDefinition(sourceTemplateUuid, scope, ifnull(projectUuid, '')) "
          'WHERE sourceTemplateUuid IS NOT NULL',
    ]) {
      await db.customStatement(statement);
    }

    // Created in their v25 shape; the v26 step recreates them.
    await db._createV25CustomFieldValueTriggers();
  }

  Future<void> _validate() async {
    final definitionColumns = await _columnNames('customFieldDefinition');
    final valueColumns = await _columnNames('customFieldValue');
    if (!definitionColumns.containsAll({
          'uuid',
          'projectUuid',
          'catalogFormat',
          'isArchived',
          'dwcField',
        }) ||
        !valueColumns.containsAll({
          'siteId',
          'specimenUuid',
          'specimenPartId',
          'parasiteId',
          'isLegacy',
        })) {
      throw StateError(
        'Database migration did not create the v18 custom fields.',
      );
    }
    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v18 migration.');
    }
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }
}

class _Version17Migration {
  const _Version17Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    final specimenColumns = await _columnNames('specimen');
    final hasIdentifier = specimenColumns.contains('identifierID');
    final hasDeterminer = specimenColumns.contains('determinerID');
    if (hasIdentifier == hasDeterminer) {
      throw StateError(
        'Expected exactly one of specimen.identifierID or determinerID.',
      );
    }
    if (hasIdentifier) {
      await migrator.renameColumn(
        db.specimen,
        'identifierID',
        db.specimen.determinerID,
      );
    }

    await _addColumnIfMissing(
      migrator,
      'specimen',
      'coordinateExtentMeters',
      db.specimen.coordinateExtentMeters,
    );
    await _addColumnIfMissing(
      migrator,
      'personnel',
      'orcid',
      db.personnel.orcid,
    );
    await _addColumnIfMissing(
      migrator,
      'coordinate',
      'verbatimLatitude',
      db.coordinate.verbatimLatitude,
    );
    await _addColumnIfMissing(
      migrator,
      'coordinate',
      'verbatimLongitude',
      db.coordinate.verbatimLongitude,
    );
    await _addColumnIfMissing(
      migrator,
      'coordinate',
      'verbatimCoordinates',
      db.coordinate.verbatimCoordinates,
    );
    await _addColumnIfMissing(
      migrator,
      'coordinate',
      'verbatimCoordinateSystem',
      db.coordinate.verbatimCoordinateSystem,
    );

    for (final entry in [
      (table: 'mammalAttribute', column: db.mammalAttribute.weightUnit),
      (table: 'birdAttribute', column: db.birdAttribute.weightUnit),
      (table: 'herpAttribute', column: db.herpAttribute.weightUnit),
    ]) {
      await _addColumnIfMissing(
        migrator,
        entry.table,
        'weightUnit',
        entry.column,
      );
      await db.customStatement(
        'UPDATE ${entry.table} SET weightUnit = ? '
        "WHERE weight IS NOT NULL AND (weightUnit IS NULL OR TRIM(weightUnit) = '')",
        ['g'],
      );
    }

    await _validate();
  }

  Future<void> _addColumnIfMissing(
    Migrator migrator,
    String table,
    String name,
    GeneratedColumn<Object> column,
  ) async {
    if (!(await _columnNames(table)).contains(name)) {
      await migrator.addColumn(
        db.allTables.firstWhere((t) => t.actualTableName == table),
        column,
      );
    }
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }

  Future<void> _validate() async {
    final expectedColumns = {
      'specimen': {'coordinateExtentMeters', 'determinerID'},
      'personnel': {'orcid'},
      'coordinate': {
        'verbatimLatitude',
        'verbatimLongitude',
        'verbatimCoordinates',
        'verbatimCoordinateSystem',
      },
      'mammalAttribute': {'weightUnit'},
      'birdAttribute': {'weightUnit'},
      'herpAttribute': {'weightUnit'},
    };
    for (final entry in expectedColumns.entries) {
      if (!(await _columnNames(entry.key)).containsAll(entry.value)) {
        throw StateError(
          'Database migration did not add the v17 columns to ${entry.key}.',
        );
      }
    }
    if ((await _columnNames('specimen')).contains('identifierID')) {
      throw StateError('Database migration retained specimen.identifierID.');
    }

    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError('Database migration introduced foreign-key violations.');
    }
    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v17 migration.');
    }
  }
}

class _Version16Migration {
  const _Version16Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    final projectColumns = await _columnNames('project');
    if (!projectColumns.contains('currentCatalogNumber')) {
      await migrator.addColumn(db.project, db.project.currentCatalogNumber);
    }

    final parasiteColumns = await _columnNames('parasite');
    if (!parasiteColumns.contains('storageLocation')) {
      await db.customStatement(
        'ALTER TABLE parasite ADD COLUMN storageLocation TEXT',
      );
    }

    final specimenPartColumns = await _columnNames('specimenPart');
    if (!specimenPartColumns.contains('storageLocation')) {
      await migrator.addColumn(
        db.specimenPart,
        db.specimenPart.storageLocation,
      );
    }

    await _validate();
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }

  Future<void> _validate() async {
    final expectedColumns = {
      'project': {'currentCatalogNumber'},
      'parasite': {'storageLocation'},
      'specimenPart': {'storageLocation'},
    };
    for (final entry in expectedColumns.entries) {
      final columns = await db
          .customSelect('PRAGMA table_info(${entry.key})', readsFrom: const {})
          .get();
      final names = columns.map((row) => row.read<String>('name')).toSet();
      if (!names.containsAll(entry.value)) {
        throw StateError(
          'Database migration did not add the v16 columns to ${entry.key}.',
        );
      }
    }

    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v16 migration.');
    }
  }
}

class _Version15Migration {
  const _Version15Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    await migrator.addColumn(db.project, db.project.accession);
    await migrator.addColumn(db.project, db.project.catalogNumberPrefix);
    await migrator.addColumn(db.project, db.project.catalogNumberSuffix);
    await migrator.addColumn(db.taxonomy, db.taxonomy.kingdom);
    await migrator.addColumn(db.taxonomy, db.taxonomy.phylum);
    final detectionColumns = await _columnNames('parasiteDetection');
    if (detectionColumns.contains('parasiteRemark') &&
        !detectionColumns.contains('detectionRemark')) {
      await db.customStatement(
        'ALTER TABLE parasiteDetection '
        'RENAME COLUMN parasiteRemark TO detectionRemark',
      );
    }

    final parasiteColumns = await _columnNames('parasite');
    if (!parasiteColumns.contains('parasiteUuid')) {
      await db.customStatement(
        'ALTER TABLE parasite ADD COLUMN parasiteUuid TEXT NOT NULL',
      );
    }
    if (!parasiteColumns.contains('parasiteID')) {
      await db.customStatement(
        'ALTER TABLE parasite ADD COLUMN parasiteID TEXT',
      );
    }
    // v25 renamed this column to determinerID, so add the v15 shape by name.
    // Tables created from the current schema already carry determinerID.
    if (!parasiteColumns.contains('identifierID') &&
        !parasiteColumns.contains('determinerID')) {
      await db.customStatement(
        'ALTER TABLE parasite ADD COLUMN identifierID TEXT '
        'REFERENCES personnel(uuid)',
      );
    }

    await migrator.createTable(db.eventMedia);
    await migrator.createTable(db.eventAssociatedData);
    await migrator.create(db.eventAssociatedDataSameProject);
    await migrator.createIndex(db.eventAssociatedDataDataIdx);
    await db.customStatement('''
      DELETE FROM parasiteDetection
      WHERE rowid NOT IN (
        SELECT max(rowid)
        FROM parasiteDetection
        GROUP BY specimenUuid
      )
    ''');
    for (final name in const [
      'parasite_detection_specimen_idx',
      'parasite_specimen_idx',
      'parasite_uuid_idx',
    ]) {
      await db.customStatement('DROP INDEX IF EXISTS $name');
    }
    await db.customStatement(_v25ParasiteDetectionSpecimenIdx);
    await db.customStatement(_v25ParasiteSpecimenIdx);
    await db.customStatement(_v25ParasiteUuidIdx);

    await _backfillTaxonomy();
    await _validate();
  }

  Future<void> _backfillTaxonomy() async {
    await db.customStatement('''
      UPDATE taxonomy
      SET kingdom = 'Animalia'
      WHERE kingdom IS NULL OR trim(kingdom) = ''
    ''');
    await db.customStatement('''
      UPDATE taxonomy
      SET phylum = CASE lower(coalesce(taxonClass, ''))
        WHEN 'insecta' THEN 'Arthropoda'
        WHEN 'arachnida' THEN 'Arthropoda'
        WHEN 'chilopoda' THEN 'Arthropoda'
        WHEN 'diplopoda' THEN 'Arthropoda'
        WHEN 'gastropoda' THEN 'Mollusca'
        WHEN 'bivalvia' THEN 'Mollusca'
        WHEN 'cephalopoda' THEN 'Mollusca'
        ELSE 'Chordata'
      END
      WHERE phylum IS NULL OR trim(phylum) = ''
    ''');
    await db.customStatement('''
      UPDATE taxonomy
      SET taxonRank = CASE
        WHEN coalesce(trim(subspecificEpithet), '') != '' THEN 'subspecies'
        WHEN coalesce(trim(specificEpithet), '') != '' THEN 'species'
        WHEN coalesce(trim(genus), '') != '' THEN 'genus'
        WHEN coalesce(trim(taxonFamily), '') != '' THEN 'family'
        WHEN coalesce(trim(taxonOrder), '') != '' THEN 'order'
        ELSE 'class'
      END
      WHERE taxonRank IS NULL OR trim(taxonRank) = ''
    ''');
  }

  Future<Set<String>> _columnNames(String table) async {
    final columns = await db
        .customSelect('PRAGMA table_info($table)', readsFrom: const {})
        .get();
    return columns.map((row) => row.read<String>('name')).toSet();
  }

  Future<void> _validate() async {
    for (final table in const ['eventMedia', 'eventAssociatedData']) {
      await db._requireTable(table);
    }
    final parasiteColumns = await db
        .customSelect('PRAGMA table_info(parasite)', readsFrom: const {})
        .get();
    final parasiteColumnNames = parasiteColumns
        .map((row) => row.read<String>('name'))
        .toSet();
    final hasPersonColumn =
        parasiteColumnNames.contains('identifierID') ||
        parasiteColumnNames.contains('determinerID');
    if (!hasPersonColumn ||
        !parasiteColumnNames.containsAll({'parasiteID', 'parasiteUuid'})) {
      throw StateError('Database migration did not add parasite identifiers.');
    }
    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }
    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v15 migration.');
    }
  }
}

class _Version14Migration {
  const _Version14Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    await migrator.renameColumn(
      db.birdAttribute,
      'footColor',
      db.birdAttribute.toeColor,
    );
    await migrator.renameColumn(
      db.birdAttribute,
      'footHex',
      db.birdAttribute.toeHex,
    );
    await migrator.addColumn(db.birdAttribute, db.birdAttribute.maxillaColor);
    await migrator.addColumn(db.birdAttribute, db.birdAttribute.maxillaHex);
    await migrator.addColumn(db.birdAttribute, db.birdAttribute.mandibleColor);
    await migrator.addColumn(db.birdAttribute, db.birdAttribute.mandibleHex);
    await db.customStatement('''
      UPDATE specimen
      SET condition = 'Freshly euthanized'
      WHERE condition = 'Freshly Euthanized'
    ''');
  }
}

/// Preserves the historical migration order while keeping it out of the main
/// database upgrade callback.
class _LegacyMigration {
  const _LegacyMigration(this.db);

  final Database db;

  Future<void> upgradeToV11(Migrator migrator, int from) async {
    await db._renameSpecimenAttributeTables(from);
    await db._renameCollMethodTable();

    final steps = <int, _MigrationStep>{
      1: (m) => m.addColumn(db.specimen, db.specimen.taxonGroup),
      2: db._migrateFromVersion2,
      3: (m) async {
        await db._migrateV3only(m);
        await db._migrateFromVersion3(m);
      },
      4: db._migrateFromVersion4,
      5: db._migrateFromVersion5,
      6: db._migrateFromVersion6,
      7: db._migrateFromVersion7,
      8: db._migrateFromVersion8,
      9: db._migrateFromVersion9,
      10: (_) => db._validateSpecimenAttributeTables(),
    };

    for (var version = from; version < 11; version++) {
      final step = steps[version];
      if (step == null) {
        throw StateError(
          'No legacy database migration from v$version to v${version + 1}.',
        );
      }
      await step(migrator);
    }
  }
}

class _Version12Migration {
  const _Version12Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    await migrator.addColumn(db.taxonomy, db.taxonomy.taxonRank);
    await migrator.addColumn(db.taxonomy, db.taxonomy.subspecificEpithet);
    await db.customStatement(
      'ALTER TABLE specimen ADD COLUMN identifierID TEXT '
      'REFERENCES personnel(uuid)',
    );
    await migrator.addColumn(db.specimenPart, db.specimenPart.storage);
    await migrator.addColumn(db.associatedData, db.associatedData.projectUuid);

    await _createPaleontologySite();
    await _createArthropodAttribute();
    await migrator.createTable(db.fossilAttribute);
    await db.customStatement(_v25ParasiteDetectionTable);
    await db.customStatement(_v25ParasiteTable);
    await migrator.createTable(db.customFieldDefinition);
    await _createCustomFieldValue();
    await migrator.createTable(db.specimenAssociatedData);
    await migrator.createTable(db.siteAssociatedData);

    await db.customStatement('''
      UPDATE associatedData
      SET projectUuid = (
        SELECT specimen.projectUuid
        FROM specimen
        WHERE specimen.uuid = associatedData.specimenUuid
      )
      WHERE projectUuid IS NULL
        AND specimenUuid IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM specimen
          WHERE specimen.uuid = associatedData.specimenUuid
            AND specimen.projectUuid IS NOT NULL
        )
    ''');
    await db.customStatement('''
      INSERT OR IGNORE INTO specimenAssociatedData (
        specimenUuid,
        associatedDataId
      )
      SELECT associatedData.specimenUuid, associatedData.primaryId
      FROM associatedData
      INNER JOIN specimen
        ON specimen.uuid = associatedData.specimenUuid
       AND specimen.projectUuid = associatedData.projectUuid
      WHERE associatedData.specimenUuid IS NOT NULL
        AND associatedData.projectUuid IS NOT NULL
    ''');

    await migrator.create(db.specimenAssociatedDataSameProject);
    await migrator.create(db.siteAssociatedDataSameProject);
    await migrator.createIndex(db.associatedDataProjectIdx);
    await migrator.createIndex(db.specimenAssociatedDataDataIdx);
    await migrator.createIndex(db.siteAssociatedDataDataIdx);
    await _validate();
  }

  Future<void> _validate() async {
    for (final table in const [
      'paleontologySite',
      'arthropodAttribute',
      'fossilAttribute',
      'parasiteDetection',
      'parasite',
      'customFieldDefinition',
      'customFieldValue',
      'specimenAssociatedData',
      'siteAssociatedData',
    ]) {
      await db._requireTable(table);
    }

    final missingLinks = await db.customSelect('''
        SELECT COUNT(*) AS count
        FROM associatedData
        INNER JOIN specimen
          ON specimen.uuid = associatedData.specimenUuid
         AND specimen.projectUuid = associatedData.projectUuid
        LEFT JOIN specimenAssociatedData AS link
          ON link.specimenUuid = associatedData.specimenUuid
         AND link.associatedDataId = associatedData.primaryId
        WHERE associatedData.projectUuid IS NOT NULL
          AND link.associatedDataId IS NULL
      ''', readsFrom: const {}).getSingle();
    if (missingLinks.read<int>('count') != 0) {
      throw StateError('Database migration did not preserve specimen data.');
    }

    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }

    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v12 migration.');
    }
  }

  /// Spelled out rather than `migrator.createTable(db.arthropodAttribute)` so
  /// this step keeps producing the v12 shape. The generated table has since
  /// dropped the site and environmental columns and, in v22, was renamed to
  /// `invertebrateAttribute`.
  Future<void> _createArthropodAttribute() {
    return db.customStatement('''
      CREATE TABLE arthropodAttribute (
        specimenUuid TEXT NOT NULL,
        headWidth REAL,
        bodyLength REAL,
        wingspanUpper REAL,
        wingspanLower REAL,
        sex INT,
        hostOrganism TEXT,
        hostPart TEXT,
        canopyAffinity TEXT,
        canopyCover TEXT,
        ambientTemperature REAL,
        ambientHumidity REAL,
        waterTemperature REAL,
        pH REAL,
        dissolvedOxygen REAL,
        flowVelocity REAL,
        remark TEXT,
        FOREIGN KEY(specimenUuid) REFERENCES specimen(uuid)
      )
    ''');
  }

  Future<void> _createPaleontologySite() {
    return db.customStatement('''
      CREATE TABLE paleontologySite (
        siteID INT,
        formation TEXT,
        geologicEra INT,
        geologicPeriod INT,
        geologicSeries INT,
        geologicEpoch INT,
        narrowerGeologicStage TEXT,
        broaderGeologicStage TEXT,
        biozone TEXT,
        rockType TEXT,
        depositionalEnvironmentType INT,
        depositionalContinent TEXT,
        depositionalMarine TEXT,
        standardPreservationType TEXT,
        stratigraphyRemark TEXT,
        stratigraphicSource TEXT,
        sedimentologyRemark TEXT,
        FOREIGN KEY(siteID) REFERENCES site(id)
      )
    ''');
  }

  Future<void> _createCustomFieldValue() {
    return db.customStatement('''
      CREATE TABLE customFieldValue (
        id INTEGER UNIQUE PRIMARY KEY AUTOINCREMENT,
        fieldDefinitionId INT,
        projectUuid TEXT,
        value TEXT,
        FOREIGN KEY(fieldDefinitionId) REFERENCES customFieldDefinition(id),
        FOREIGN KEY(projectUuid) REFERENCES project(uuid)
      )
    ''');
  }
}

class _Version13Migration {
  const _Version13Migration(this.db);

  final Database db;

  Future<void> upgrade(Migrator migrator) async {
    await db.customStatement('''
      INSERT OR IGNORE INTO specimenAssociatedData (
        specimenUuid,
        associatedDataId
      )
      SELECT associatedData.specimenUuid, associatedData.primaryId
      FROM associatedData
      INNER JOIN specimen
        ON specimen.uuid = associatedData.specimenUuid
       AND specimen.projectUuid = associatedData.projectUuid
      WHERE associatedData.specimenUuid IS NOT NULL
        AND associatedData.projectUuid IS NOT NULL
    ''');
    await _validateLegacySpecimenLinks();

    await migrator.alterTable(
      TableMigration(
        db.associatedData,
        columnTransformer: {
          db.associatedData.uri: const CustomExpression<String>('url'),
        },
      ),
    );
    await db._renameTableIfPresent('paleontologySite', 'fossilSite');
    await migrator.addColumn(db.media, db.media.uri);
    await migrator.addColumn(db.customFieldValue, db.customFieldValue.unit);

    await _validate();
  }

  Future<void> _validateLegacySpecimenLinks() async {
    final missingLinks = await db.customSelect('''
      SELECT COUNT(*) AS count
      FROM associatedData
      LEFT JOIN specimen
        ON specimen.uuid = associatedData.specimenUuid
       AND specimen.projectUuid = associatedData.projectUuid
      LEFT JOIN specimenAssociatedData AS link
        ON link.specimenUuid = associatedData.specimenUuid
       AND link.associatedDataId = associatedData.primaryId
      WHERE associatedData.specimenUuid IS NOT NULL
        AND (
          specimen.uuid IS NULL
          OR link.associatedDataId IS NULL
        )
    ''', readsFrom: const {}).getSingle();
    if (missingLinks.read<int>('count') != 0) {
      throw StateError(
        'Database migration cannot preserve a legacy specimen association.',
      );
    }
  }

  Future<void> _validate() async {
    await db._requireTable('fossilSite');
    if (await db._tableExists('paleontologySite')) {
      throw StateError('Database migration retained paleontologySite.');
    }

    final columns = await db
        .customSelect('PRAGMA table_info(associatedData)', readsFrom: const {})
        .get();
    final names = columns.map((row) => row.read<String>('name')).toSet();
    if (names.contains('specimenUuid') ||
        names.contains('url') ||
        !names.contains('uri')) {
      throw StateError('Database migration retained legacy associated data.');
    }

    final violations = await db
        .customSelect('PRAGMA foreign_key_check', readsFrom: const {})
        .get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database migration introduced ${violations.length} foreign-key '
        'violation(s).',
      );
    }

    final integrity = await db
        .customSelect('PRAGMA integrity_check', readsFrom: const {})
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw StateError('Database integrity check failed after v13 migration.');
    }
  }
}
