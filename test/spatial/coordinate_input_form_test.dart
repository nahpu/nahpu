import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nahpu/screens/sites/components/coordinates.dart';
import 'package:nahpu/services/settings/controlled_vocabulary_services.dart';
import 'package:nahpu/services/projects/coordinate_input.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/providers/database.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/types/controllers.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/src/rust/api/gis.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/rust_library.dart';

void main() {
  setUpAll(initRustLibForTest);

  testWidgets('aquatic invertebrate projects record a depth range', (
    tester,
  ) async {
    final resources = await _pumpCoordinateForm(
      tester,
      catalogFmt: CatalogFmt.aquaticInvertebrates,
      withFormKey: true,
      settle: false,
    );
    addTearDown(resources.dispose);

    expect(find.text('Minimum depth (m)'), findsOneWidget);
    expect(find.text('Maximum depth (m)'), findsOneWidget);
    expect(find.text('End latitude'), findsOneWidget);
    expect(find.text('End longitude'), findsOneWidget);

    await tester.enterText(_field('Decimal Latitude'), '18.2');
    await tester.enterText(_field('Decimal Longitude'), '-64.7');
    await tester.enterText(_field('End latitude'), '18.4');
    await tester.enterText(_field('End longitude'), '-64.5');
    await tester.enterText(_field('Minimum depth (m)'), '12.5');
    await tester.enterText(_field('Maximum depth (m)'), '40');
    // The coordinate parser completes through the Rust bridge, which needs the
    // test binding to keep pumping while the call is in flight.
    await tester.runAsync(() => resources.formKey!.currentState!.submit());
    await tester.pump();

    final coordinate = await resources.database
        .select(resources.database.coordinate)
        .getSingle();
    expect(coordinate.minimumDepthInMeters, 12.5);
    expect(coordinate.maximumDepthInMeters, 40);
    expect(coordinate.decimalLatitude, 18.2);
    expect(coordinate.decimalLongitude, -64.7);
    expect(coordinate.endDecimalLatitude, 18.4);
    expect(coordinate.endDecimalLongitude, -64.5);
  });

  testWidgets('a scanned DMS coordinate keeps its end position and depth', (
    tester,
  ) async {
    final resources = await _pumpCoordinateForm(
      tester,
      catalogFmt: CatalogFmt.aquaticInvertebrates,
      withFormKey: true,
      settle: false,
    );
    addTearDown(resources.dispose);
    final controller = resources.controller;
    // Mirrors how the QR scanner fills the form: the start point in its stored
    // format, and the end position in decimal degrees.
    controller.setCoordinateInputData(
      decimalLatitude: 18.2,
      decimalLongitude: -64.7,
      verbatimLatitude: '18° 12\' 0" N',
      verbatimLongitude: '64° 42\' 0" W',
      verbatimCoordinates: null,
      verbatimCoordinateSystem: 'degrees minutes seconds',
    );
    controller.endLatitudeCtr.text = '18.4';
    controller.endLongitudeCtr.text = '-64.5';
    controller.minimumDepthCtr.text = '5';
    controller.maximumDepthCtr.text = '40';

    await tester.runAsync(() async {
      resources.formKey!.currentState!.syncInputFormat();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(controller.endLatitudeAngularCtr.hasInput, isTrue);
    expect(controller.endLongitudeAngularCtr.hasInput, isTrue);
    expect(controller.endLatitudeCtr.text, isEmpty);

    await tester.runAsync(() => resources.formKey!.currentState!.submit());
    await tester.pump();

    final coordinate = await resources.database
        .select(resources.database.coordinate)
        .getSingle();
    expect(coordinate.verbatimCoordinateSystem, 'degrees minutes seconds');
    expect(coordinate.endDecimalLatitude, closeTo(18.4, 0.00001));
    expect(coordinate.endDecimalLongitude, closeTo(-64.5, 0.00001));
    expect(coordinate.minimumDepthInMeters, 5);
    expect(coordinate.maximumDepthInMeters, 40);
  });

  testWidgets('other catalogs omit the depth range fields', (tester) async {
    final resources = await _pumpCoordinateForm(tester);
    addTearDown(resources.dispose);

    expect(find.text('Elevation (m)'), findsOneWidget);
    expect(find.text('Minimum depth (m)'), findsNothing);
    expect(find.text('Maximum depth (m)'), findsNothing);
    expect(find.text('End latitude'), findsNothing);
    expect(find.text('End of sample'), findsNothing);
  });

  testWidgets('DDM and DMS use numeric component fields without directions', (
    tester,
  ) async {
    final resources = await _pumpCoordinateForm(tester);
    addTearDown(resources.dispose);

    await _selectFormat(tester, 'Degrees decimal minutes (DDM)');

    expect(_fields('Degree'), findsNWidgets(2));
    expect(_fields('Minute'), findsNWidgets(2));
    expect(_fields('Second'), findsNothing);
    expect(find.text('Latitude'), findsOneWidget);
    expect(find.text('Longitude'), findsOneWidget);
    expect(find.text('Latitude degrees'), findsNothing);
    expect(find.text('Longitude decimal minutes'), findsNothing);
    expect(resources.controller.latitudeAngularCtr.direction, isNull);
    expect(resources.controller.longitudeAngularCtr.direction, isNull);

    final controlWidth = tester.getSize(_field('Degree')).width;
    expect(tester.getSize(_field('Minute')).width, controlWidth);
    final directions = find.byType(SegmentedButton<AngularCoordinateDirection>);
    expect(directions, findsNWidgets(2));
    expect(tester.getSize(directions.first).width, controlWidth);

    await _selectFormat(tester, 'Degrees minutes seconds (DMS)');

    expect(_fields('Second'), findsNWidgets(2));
    expect(_fields('Minute'), findsNWidgets(2));
  });

  testWidgets(
    'format switching can be cancelled before populated input clears',
    (tester) async {
      final resources = await _pumpCoordinateForm(tester);
      addTearDown(resources.dispose);
      await _selectFormat(tester, 'Degrees decimal minutes (DDM)');
      await tester.enterText(_field('Degree'), '41');

      await _selectFormat(tester, 'Degrees minutes seconds (DMS)');
      expect(find.text('Change coordinate format?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(_fields('Minute'), findsNWidgets(2));
      expect(resources.controller.latitudeAngularCtr.degreesCtr.text, '41');

      await _selectFormat(tester, 'Degrees minutes seconds (DMS)');
      await tester.tap(find.text('Clear and switch'));
      await tester.pumpAndSettle();

      expect(_fields('Second'), findsNWidgets(2));
      expect(resources.controller.latitudeAngularCtr.degreesCtr.text, isEmpty);
    },
  );

  testWidgets('missing DDM directions show inline errors', (tester) async {
    final resources = await _pumpCoordinateForm(tester, withFormKey: true);
    addTearDown(resources.dispose);
    await _selectFormat(tester, 'Degrees decimal minutes (DDM)');
    await tester.enterText(_field('Degree'), '41');
    await tester.enterText(_field('Minute'), '24.2');
    await tester.enterText(_field('Degree', index: 1), '123');
    await tester.enterText(_field('Minute', index: 1), '15.5');

    await tester.runAsync(resources.formKey!.currentState!.submit);
    await tester.pumpAndSettle();

    expect(_inForm('Select N or S for latitude'), findsOneWidget);
    expect(_inForm('Select E or W for longitude'), findsOneWidget);
    // The save error repeats the first inline error, without a type prefix.
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Select N or S for latitude'),
      ),
      findsOneWidget,
    );
    expect(
      await resources.database.select(resources.database.coordinate).get(),
      isEmpty,
    );
  });

  testWidgets('DDM component entry stores decimal and verbatim coordinates', (
    tester,
  ) async {
    final resources = await _pumpCoordinateForm(tester, withFormKey: true);
    addTearDown(resources.dispose);
    await _selectFormat(tester, 'Degrees decimal minutes (DDM)');
    await tester.enterText(_field('Degree'), '41');
    await tester.enterText(_field('Minute'), '24.2028');
    await tester.enterText(_field('Degree', index: 1), '123');
    await tester.enterText(_field('Minute', index: 1), '15.500');
    await _selectDirection(tester, 'N');
    await _selectDirection(tester, 'W');

    await tester.runAsync(resources.formKey!.currentState!.submit);
    await tester.pumpAndSettle();

    final coordinate = await resources.database
        .select(resources.database.coordinate)
        .getSingle();
    expect(coordinate.verbatimLatitude, "41° 24.2028' N");
    expect(coordinate.verbatimLongitude, "123° 15.500' W");
    expect(coordinate.verbatimCoordinateSystem, 'degrees decimal minutes');
    expect(coordinate.decimalLatitude, closeTo(41.40338, 0.0000001));
    expect(coordinate.decimalLongitude, closeTo(-123.258333, 0.000001));
  });

  testWidgets('DMS component entry stores southern and western coordinates', (
    tester,
  ) async {
    final resources = await _pumpCoordinateForm(tester, withFormKey: true);
    addTearDown(resources.dispose);
    await _selectFormat(tester, 'Degrees minutes seconds (DMS)');
    await tester.enterText(_field('Degree'), '12');
    await tester.enterText(_field('Minute'), '03');
    await tester.enterText(_field('Second'), '04.250');
    await tester.enterText(_field('Degree', index: 1), '45');
    await tester.enterText(_field('Minute', index: 1), '30');
    await tester.enterText(_field('Second', index: 1), '0');
    await _selectDirection(tester, 'S');
    await _selectDirection(tester, 'W');

    await tester.runAsync(resources.formKey!.currentState!.submit);
    await tester.pumpAndSettle();

    final coordinate = await resources.database
        .select(resources.database.coordinate)
        .getSingle();
    expect(coordinate.verbatimLatitude, '12° 03\' 04.250" S');
    expect(coordinate.verbatimLongitude, '45° 30\' 0" W');
    expect(coordinate.verbatimCoordinateSystem, 'degrees minutes seconds');
    expect(coordinate.decimalLatitude, closeTo(-12.0511805, 0.000001));
    expect(coordinate.decimalLongitude, closeTo(-45.5, 0.000001));
  });

  testWidgets('altered verbatim data warns and requires re-entry', (
    tester,
  ) async {
    final controller = CoordinateCtrModel.fromData(
      const CoordinateData(
        id: 1,
        siteID: 1,
        decimalLatitude: 41.4,
        decimalLongitude: -123.2,
        verbatimLatitude: 'externally changed latitude',
        verbatimLongitude: "123° 12' W",
        verbatimCoordinateSystem: 'degrees decimal minutes',
      ),
    );
    final resources = await _pumpCoordinateForm(
      tester,
      controller: controller,
      isEditing: true,
    );
    addTearDown(resources.dispose);

    expect(find.textContaining('changed outside NAHPU'), findsOneWidget);
    expect(find.textContaining('externally changed latitude'), findsOneWidget);
    expect(_fields('Degree'), findsNWidgets(2));
    expect(controller.latitudeAngularCtr.degreesCtr.text, isEmpty);
  });

  testWidgets('Import shows supported formats above the initial actions', (
    tester,
  ) async {
    final resources = await _pumpNewCoordinate(tester);
    addTearDown(resources.dispose);

    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(find.text('Supported files:'), findsOneWidget);
    expect(
      find.text(
        'CSV, TSV, Excel, GeoJSON/JSON, KML, zipped Shapefile, and GPX.',
      ),
      findsOneWidget,
    );
    expect(find.text('Scan QR'), findsOneWidget);
    expect(find.text('Select coordinate file'), findsOneWidget);
  });
}

Finder _fields(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
  description: 'TextField with label $label',
);

Finder _field(String label, {int index = 0}) => _fields(label).at(index);

Finder _inForm(String text) => find.descendant(
  of: find.byType(CoordinateForms),
  matching: find.text(text),
);

Future<void> _selectFormat(WidgetTester tester, String label) async {
  await tester.tap(
    find.byType(DropdownButtonFormField<CoordinateInputFormat>).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _selectDirection(WidgetTester tester, String direction) async {
  final finder = find.text(direction);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<_CoordinateTestResources> _pumpCoordinateForm(
  WidgetTester tester, {
  CoordinateCtrModel? controller,
  bool isEditing = false,
  bool withFormKey = false,
  CatalogFmt? catalogFmt,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final coordinateController = controller ?? CoordinateCtrModel.empty();
  final database = Database.forTesting(
    DatabaseConnection(NativeDatabase.memory()),
  );
  await database.into(database.site).insert(const SiteCompanion());
  final formKey = withFormKey ? GlobalKey<CoordinateFormsState>() : null;
  final preferences = await _catalogPreferences(catalogFmt);
  await tester.pumpWidget(
    _harness(
      database: database,
      preferences: preferences,
      child: Scaffold(
        body: CoordinateForms(
          key: formKey,
          coordinateId: isEditing ? 1 : null,
          siteId: 1,
          coordCtr: coordinateController,
          isEditing: isEditing,
          disposeController: false,
          showActions: false,
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
  return _CoordinateTestResources(
    controller: coordinateController,
    database: database,
    formKey: formKey,
  );
}

Future<_CoordinateTestResources> _pumpNewCoordinate(WidgetTester tester) async {
  tester.view.physicalSize = const Size(500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = CoordinateCtrModel.empty();
  final database = Database.forTesting(
    DatabaseConnection(NativeDatabase.memory()),
  );
  await database.into(database.site).insert(const SiteCompanion());
  final preferences = await _catalogPreferences(null);
  await tester.pumpWidget(
    _harness(
      database: database,
      preferences: preferences,
      child: NewCoordinate(siteId: 1, coordCtr: controller),
    ),
  );
  await tester.pumpAndSettle();
  return _CoordinateTestResources(
    controller: controller,
    database: database,
    disposeController: false,
  );
}

Future<SharedPreferences> _catalogPreferences(CatalogFmt? catalogFmt) async {
  SharedPreferences.setMockInitialValues(
    catalogFmt == null
        ? const {}
        : {catalogFmtPrefKey: matchCatFmtToTaxonGroup(catalogFmt)},
  );
  return SharedPreferences.getInstance();
}

Widget _harness({
  required Database database,
  required SharedPreferences preferences,
  required Widget child,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(database),
      settingProvider.overrideWithValue(preferences),
      userDefinedFieldProvider.overrideWith(
        (ref, prefKey) async => const ['WGS84'],
      ),
      effectiveUserDefinedFieldProvider(
        datumPrefKey,
      ).overrideWith((ref) async => const ['WGS84']),
    ],
    child: MaterialApp(home: child),
  );
}

class _CoordinateTestResources {
  const _CoordinateTestResources({
    required this.controller,
    required this.database,
    this.formKey,
    this.disposeController = true,
  });

  final CoordinateCtrModel controller;
  final Database database;
  final GlobalKey<CoordinateFormsState>? formKey;
  final bool disposeController;

  Future<void> dispose() async {
    if (disposeController) controller.dispose();
    await database.close();
  }
}
