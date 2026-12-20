import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/database/specimen_queries.dart';

void main() {
  late Database database;
  late PreparationHistoryQuery query;

  setUp(() async {
    database = Database.forTesting(DatabaseConnection(NativeDatabase.memory()));
    await database.customStatement('PRAGMA foreign_keys = ON');
    query = PreparationHistoryQuery(database);
    await database
        .into(database.project)
        .insert(const ProjectCompanion(uuid: Value('p'), name: Value('P')));
    for (final uuid in ['fossil-1', 'fossil-2']) {
      await database
          .into(database.specimen)
          .insert(
            SpecimenCompanion(
              uuid: Value(uuid),
              projectUuid: const Value('p'),
              taxonGroup: const Value('Fossils'),
            ),
          );
    }
  });

  tearDown(() => database.close());

  Future<int> add(String uuid, String date, String method) => query.insertEntry(
    PreparationHistoryCompanion.insert(
      specimenUuid: uuid,
      preparationDate: Value(date),
      preparationMethod: Value(method),
    ),
  );

  test('lists a specimen\'s steps oldest first', () async {
    await add('fossil-1', '2026-03-01', 'Etching');
    await add('fossil-1', '2026-01-15', 'Gluing');
    await add('fossil-2', '2026-02-01', 'Cutting');

    final steps = await query.getBySpecimenUuid('fossil-1');

    expect(steps.map((step) => step.preparationMethod), ['Gluing', 'Etching']);
  });

  test('updates and deletes one step', () async {
    final id = await add('fossil-1', '2026-01-15', 'Gluing');
    final other = await add('fossil-1', '2026-02-15', 'Etching');

    await query.updateEntry(
      id,
      const PreparationHistoryCompanion(preparationNotes: Value('Paraloid')),
    );
    await query.deleteEntry(other);

    final steps = await query.getBySpecimenUuid('fossil-1');
    expect(steps.single.id, id);
    expect(steps.single.preparationNotes, 'Paraloid');
    expect(steps.single.preparationMethod, 'Gluing');
  });

  test('removing a specimen removes its steps', () async {
    await add('fossil-1', '2026-01-15', 'Gluing');
    await add('fossil-2', '2026-02-01', 'Cutting');

    await (database.delete(
      database.specimen,
    )..where((row) => row.uuid.equals('fossil-1'))).go();

    final remaining = await database.select(database.preparationHistory).get();
    expect(remaining.single.specimenUuid, 'fossil-2');
  });

  test('a step needs an existing specimen', () async {
    await expectLater(
      add('missing', '2026-01-15', 'Gluing'),
      throwsA(isA<SqliteException>()),
    );
  });

  test('distinct methods feed the controlled vocabulary', () async {
    await add('fossil-1', '2026-01-15', 'Gluing');
    await add('fossil-2', '2026-02-01', 'Gluing');
    await add('fossil-2', '2026-02-02', 'Cutting');

    expect(
      await query.getDistinctMethods(),
      unorderedEquals(['Gluing', 'Cutting']),
    );
  });
}
