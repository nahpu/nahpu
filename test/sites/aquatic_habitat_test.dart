import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nahpu/screens/sites/components/habitats.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/providers/database.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/types/controllers.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Database database;
  late SiteFormCtrModel controller;

  setUp(() async {
    database = Database.forTesting(DatabaseConnection(NativeDatabase.memory()));
    await database
        .into(database.project)
        .insert(const ProjectCompanion(uuid: Value('p'), name: Value('P')));
    await database
        .into(database.site)
        .insert(const SiteCompanion(id: Value(1), projectUuid: Value('p')));
    await database
        .into(database.siteAttribute)
        .insert(const SiteAttributeCompanion(siteID: Value(1)));
    controller = SiteFormCtrModel.empty();
  });

  tearDown(() async {
    controller.dispose();
    await database.close();
  });

  Future<void> pumpHabitat(WidgetTester tester, CatalogFmt catalogFmt) async {
    SharedPreferences.setMockInitialValues({
      catalogFmtPrefKey: matchCatFmtToTaxonGroup(catalogFmt),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          settingProvider.overrideWithValue(preferences),
          userDefinedFieldProvider.overrideWith(
            (ref, prefKey) async => getDefaultOptionsList(prefKey),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Habitat(
                id: 1,
                useHorizontalLayout: false,
                siteFormCtr: controller,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('aquatic sites record macrohabitat and microhabitat', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHabitat(tester, CatalogFmt.aquaticInvertebrates);

    expect(find.text('Macrohabitat'), findsOneWidget);
    expect(find.text('Microhabitat'), findsOneWidget);
    expect(find.text('Habitat Type'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Macrohabitat'),
      'Sandy bottom with rocks',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Microhabitat'),
      'Under a rock',
    );
    await tester.pumpAndSettle();

    final attribute = await tester.runAsync(
      () => database.select(database.siteAttribute).getSingle(),
    );
    expect(attribute!.habitatType, 'Sandy bottom with rocks');
    expect(attribute.microhabitat, 'Under a rock');
  });

  testWidgets('other catalogs keep the habitat type list', (tester) async {
    await pumpHabitat(tester, CatalogFmt.mammalogy);

    expect(find.text('Habitat Type'), findsOneWidget);
    expect(find.text('Macrohabitat'), findsNothing);
    expect(find.text('Microhabitat'), findsNothing);
  });
}
