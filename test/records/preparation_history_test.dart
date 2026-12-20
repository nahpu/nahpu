import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nahpu/screens/specimens/shared/preparation_history.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/database/specimen_queries.dart';
import 'package:nahpu/services/providers/database.dart';
import 'package:nahpu/services/providers/settings.dart';

void main() {
  late Database database;

  setUp(() async {
    database = Database.forTesting(DatabaseConnection(NativeDatabase.memory()));
    await database
        .into(database.project)
        .insert(const ProjectCompanion(uuid: Value('p'), name: Value('P')));
    await database
        .into(database.specimen)
        .insert(
          const SpecimenCompanion(
            uuid: Value('fossil'),
            projectUuid: Value('p'),
            taxonGroup: Value('Fossils'),
          ),
        );
  });

  tearDown(() => database.close());

  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          userDefinedFieldProvider.overrideWith(
            (ref, prefKey) async => getDefaultOptionsList(prefKey),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PreparationHistoryFields(
                specimenUuid: 'fossil',
                useHorizontalLayout: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<PreparationHistoryData>> stored() =>
      PreparationHistoryQuery(database).getBySpecimenUuid('fossil');

  testWidgets('an added step is saved and listed', (tester) async {
    await pumpCard(tester);
    expect(find.text('No preparation steps yet'), findsOneWidget);

    await tester.tap(find.text('Add step'));
    await tester.pumpAndSettle();
    expect(find.text('Add Preparation Step'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Etching').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Preparation notes'),
      'Acetic acid bath',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    final rows = await tester.runAsync(stored);
    expect(rows!.single.preparationMethod, 'Etching');
    expect(rows.single.preparationNotes, 'Acetic acid bath');
    expect(find.text('Etching'), findsOneWidget);
    expect(find.textContaining('Acetic acid bath'), findsOneWidget);
    expect(find.text('No preparation steps yet'), findsNothing);
  });

  testWidgets('a step is edited and deleted from its form', (tester) async {
    await PreparationHistoryQuery(database).insertEntry(
      PreparationHistoryCompanion.insert(
        specimenUuid: 'fossil',
        preparationMethod: const Value('Gluing'),
        preparationNotes: const Value('Paraloid B-72'),
      ),
    );
    await pumpCard(tester);
    expect(find.text('Gluing'), findsOneWidget);

    await tester.tap(find.text('Gluing'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Preparation Step'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Preparation notes'),
      'Cyanoacrylate',
    );
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(
      (await tester.runAsync(stored))!.single.preparationNotes,
      'Cyanoacrylate',
    );

    await tester.tap(find.text('Gluing'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(await tester.runAsync(stored), isEmpty);
    expect(find.text('No preparation steps yet'), findsOneWidget);
  });

  testWidgets('long entries fit a phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 8; i++) {
      await PreparationHistoryQuery(database).insertEntry(
        PreparationHistoryCompanion.insert(
          specimenUuid: 'fossil',
          preparationDate: Value('2026-01-${(i + 10).toString()}'),
          preparationMethod: const Value(
            'Mechanical preparation with air scribe and pin vise',
          ),
          preparationNotes: const Value(
            'Matrix removed around the dorsal vertebrae under magnification, '
            'then consolidated with dilute Paraloid B-72 in acetone.',
          ),
        ),
      );
    }
    await pumpCard(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Add step'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
