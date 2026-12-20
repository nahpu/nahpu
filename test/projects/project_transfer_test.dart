import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nahpu/screens/home/components/menu_drawer.dart';
import 'package:nahpu/screens/home/home.dart';
import 'package:nahpu/screens/projects/components/menu_drawer.dart';
import 'package:nahpu/screens/projects/project_transfer/import_project.dart';
import 'package:nahpu/services/custom_fields/custom_field_service.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/database/specimen_queries.dart';
import 'package:nahpu/services/projects/project_transfer_service.dart';
import 'package:nahpu/services/providers/database.dart';
import 'package:nahpu/services/providers/projects.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/types/custom_field.dart';
import 'package:nahpu/styles/design_tokens.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempAppDirectory;

  setUp(() {
    tempAppDirectory = Directory.systemTemp.createTempSync(
      'nahpu-project-transfer-test-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return tempAppDirectory.path;
          }
          if (call.method == 'getTemporaryDirectory') {
            return Directory.systemTemp.path;
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (tempAppDirectory.existsSync()) {
      await tempAppDirectory.delete(recursive: true);
    }
  });

  group('ProjectTransferPayload', () {
    test('round-trips the versioned project envelope', () {
      final payload = _payload(
        records: {
          'site': [
            {'id': 1, 'siteID': 'Camp A', 'projectUuid': 'project-a'},
          ],
          'mammalAttribute': [
            {
              'specimenUuid': 'specimen-a',
              'accuracy': 'inaccurate:earLength,weight',
              'accuracySpecify': 'Ear damaged',
            },
          ],
        },
      );

      final decoded = ProjectTransferPayload.parse(payload.encoded);

      expect(decoded.sourceProjectUuid, 'project-a');
      expect(decoded.projectName, 'Project A');
      expect(decoded.rows('site'), hasLength(1));
      expect(
        decoded.rows('mammalAttribute').single['accuracy'],
        'inaccurate:earLength,weight',
      );
      expect(
        decoded.rows('mammalAttribute').single['accuracySpecify'],
        'Ear damaged',
      );
      expect(decoded.version, projectTransferVersion);
    });

    test('normalizes version 1 measurement collections', () {
      final decoded = ProjectTransferPayload.parse(
        jsonEncode({
          'nahpu_project': 'project',
          'version': 1,
          'project': {'uuid': 'project-a', 'name': 'Project A'},
          'records': {
            'mammalMeasurement': [
              {'specimenUuid': 'mammal', 'weight': 12.5},
            ],
            'avianMeasurement': [
              {'specimenUuid': 'bird', 'wingspan': 42.0},
            ],
            'herpMeasurement': [
              {'specimenUuid': 'herp', 'svl': 7.5},
            ],
          },
        }),
      );

      expect(decoded.rows('mammalAttribute').single['weight'], 12.5);
      expect(decoded.rows('birdAttribute').single['wingspan'], 42.0);
      expect(decoded.rows('herpAttribute').single['svl'], 7.5);
      expect(decoded.records, isNot(contains('mammalMeasurement')));
      expect(decoded.records, isNot(contains('avianMeasurement')));
      expect(decoded.records, isNot(contains('herpMeasurement')));
    });

    test('reads a pre-v25 parasite identifier as its determiner', () {
      final decoded = ProjectTransferPayload.parse(
        jsonEncode({
          'nahpu_project': 'project',
          'version': 1,
          'project': {'uuid': 'project-a', 'name': 'Project A'},
          'records': {
            'parasite': [
              {
                'specimenUuid': 'host',
                'parasiteUuid': 'parasite',
                'identifierID': 'person',
              },
            ],
          },
        }),
      );

      final symbiont = decoded.rows('symbiont').single;
      expect(symbiont['determinerID'], 'person');
      expect(symbiont, isNot(contains('identifierID')));
    });

    test('reads pre-v26 parasite collections as symbionts', () {
      final decoded = ProjectTransferPayload.parse(
        jsonEncode({
          'nahpu_project': 'project',
          'version': 11,
          'project': {'uuid': 'project-a', 'name': 'Project A'},
          'records': {
            'parasite': [
              {'id': 5, 'parasiteID': 'P-1', 'parasiteUuid': 'uuid-1'},
            ],
            'parasiteDetection': [
              {
                'specimenUuid': 'host',
                'parasiteExamined': 1,
                'parasiteDetected': 0,
              },
            ],
            'parasiteIndividual': [
              {'parasiteID': 5, 'individualID': 3},
            ],
            'customFieldDefinition': [
              {'id': 9, 'uiSection': 'parasite'},
            ],
            'customFieldValue': [
              {'fieldDefinitionId': 9, 'parasiteId': 5},
            ],
          },
        }),
      );

      expect(decoded.records.keys, isNot(contains('parasite')));
      expect(decoded.rows('symbiont').single, {
        'id': 5,
        'symbiontID': 'P-1',
        'symbiontUuid': 'uuid-1',
      });
      expect(decoded.rows('symbiontDetection').single, {
        'specimenUuid': 'host',
        'symbiontExamined': 1,
        'symbiontDetected': 0,
      });
      expect(decoded.rows('symbiontIndividual').single, {
        'symbiontID': 5,
        'individualID': 3,
      });
      expect(
        decoded.rows('customFieldDefinition').single['uiSection'],
        'symbiont',
      );
      expect(decoded.rows('customFieldValue').single, {
        'fieldDefinitionId': 9,
        'symbiontId': 5,
      });
    });

    test('normalizes legacy bird foot colors to toe colors', () {
      final decoded = ProjectTransferPayload.parse(
        jsonEncode({
          'nahpu_project': 'project',
          'version': 1,
          'project': {'uuid': 'project-a', 'name': 'Project A'},
          'records': {
            'avianMeasurement': [
              {
                'specimenUuid': 'bird',
                'footColor': 'Gray',
                'footHex': '#808080',
              },
            ],
          },
        }),
      );

      final bird = decoded.rows('birdAttribute').single;
      expect(bird['toeColor'], 'Gray');
      expect(bird['toeHex'], '#808080');
      expect(bird, isNot(contains('footColor')));
      expect(bird, isNot(contains('footHex')));
    });

    test('normalizes legacy associated-data URL fields', () {
      final decoded = ProjectTransferPayload.parse(
        jsonEncode({
          'nahpu_project': 'project',
          'version': 3,
          'project': {'uuid': 'project-a', 'name': 'Project A'},
          'records': {
            'associatedData': [
              {
                'primaryId': 1,
                'specimenUuid': 'specimen-a',
                'url': 'https://example.org/record',
              },
            ],
          },
        }),
      );

      final data = decoded.rows('associatedData').single;
      expect(data['uri'], 'https://example.org/record');
      expect(data, isNot(contains('url')));
      expect(data['specimenUuid'], 'specimen-a');
    });

    test('normalizes v6 site, weather, age, and invertebrate fields', () {
      final decoded = ProjectTransferPayload.parse(
        jsonEncode({
          'nahpu_project': 'project',
          'version': 6,
          'project': {'uuid': 'project-a', 'name': 'Project A'},
          'records': {
            'site': [
              {
                'id': 7,
                'siteID': 'Camp A',
                'habitatType': 'Forest',
                'habitatCondition': 'Intact',
                'habitatDescription': 'Lowland rainforest',
              },
            ],
            'weather': [
              {'eventID': 9, 'averageHumidity': 80.0},
            ],
            'collEffort': [
              {'id': 4, 'eventID': 9, 'method': 'Pitfall trap', 'count': 20},
            ],
            'mammalAttribute': [
              {'specimenUuid': 'mammal', 'age': 1},
            ],
            'herpAttribute': [
              {'specimenUuid': 'herp', 'age': 3},
            ],
            'arthropodAttribute': [
              {
                'specimenUuid': 'invertebrate',
                'headWidth': 2.5,
                'ambientTemperature': 26.0,
                'canopyCover': '75%',
              },
            ],
          },
        }),
      );

      final site = decoded.rows('site').single;
      expect(site, isNot(contains('habitatType')));
      final attribute = decoded.rows('siteAttribute').single;
      expect(attribute['siteID'], 7);
      expect(attribute['habitatType'], 'Forest');
      expect(attribute['habitatCondition'], 'Intact');
      expect(attribute['habitatDescription'], 'Lowland rainforest');
      expect(decoded.rows('environment').single['averageHumidity'], 80.0);
      expect(decoded.rows('collMethod').single['method'], 'Pitfall trap');
      expect(decoded.records, isNot(contains('collEffort')));
      expect(decoded.rows('mammalAttribute').single['lifeStage'], 'Subadult');
      expect(decoded.rows('herpAttribute').single['lifeStage'], 'Metamorph');
      final invertebrate = decoded.rows('invertebrateAttribute').single;
      expect(invertebrate['headWidth'], 2.5);
      expect(invertebrate, isNot(contains('ambientTemperature')));
      expect(invertebrate, isNot(contains('canopyCover')));
    });

    test('rejects conflicting legacy and canonical collections', () {
      expect(
        () => ProjectTransferPayload.parse(
          jsonEncode({
            'nahpu_project': 'project',
            'version': 2,
            'project': {'uuid': 'project-a', 'name': 'Project A'},
            'records': {
              'mammalMeasurement': [
                {'specimenUuid': 'legacy'},
              ],
              'mammalAttribute': [
                {'specimenUuid': 'canonical'},
              ],
            },
          }),
        ),
        throwsFormatException,
      );
    });

    test('light encoding excludes media and clears media references', () {
      final payload = ProjectTransferPayload(
        exportedAt: '2026-07-23T12:00:00Z',
        appVersion: '1.0.0+36',
        databaseVersion: kSchemaVersion,
        project: const {'uuid': 'project-a', 'name': 'Project A'},
        records: {
          'personnel': [
            {'uuid': 'person-1', 'photoPath': 'person.jpg'},
          ],
          'taxonomy': [
            {'id': 1, 'mediaId': 4},
          ],
          'site': [
            {'id': 1, 'mediaID': '4'},
          ],
          'narrative': [
            {'id': 1, 'mediaID': 4},
          ],
          'media': [
            {'primaryId': 4, 'fileName': 'site.jpg'},
          ],
          'siteMedia': [
            {'siteId': 1, 'mediaId': 4},
          ],
          'personnelPhoto': [
            {'personnelUuid': 'person-1'},
          ],
        },
        mediaFiles: [
          const ProjectTransferMediaFile(
            sourceId: 'media:4',
            kind: 'site',
            archivePath: 'media/4-site.jpg',
            originalFileName: 'site.jpg',
          ),
        ],
      );

      final decoded =
          jsonDecode(payload.encodedWithoutMedia) as Map<String, dynamic>;
      final records = decoded['records'] as Map<String, dynamic>;

      expect(records.keys, isNot(contains('media')));
      expect(records.keys, isNot(contains('siteMedia')));
      expect(records.keys, isNot(contains('personnelPhoto')));
      expect(decoded['media'], isEmpty);
      expect((records['personnel'] as List).single['photoPath'], isNull);
      expect((records['taxonomy'] as List).single['mediaId'], isNull);
      expect((records['site'] as List).single['mediaID'], isNull);
      expect((records['narrative'] as List).single['mediaID'], isNull);

      final parsed = ProjectTransferPayload.parse(payload.encodedWithoutMedia);
      expect(parsed.mediaFiles, isEmpty);
      expect(parsed.rows('media'), isEmpty);
    });

    test('rejects bundle records and unsupported versions', () {
      expect(
        () => ProjectTransferPayload.parse(
          jsonEncode({
            'nahpu_project': 'records',
            'version': 1,
            'project': {'uuid': 'a', 'name': 'A'},
            'records': <String, dynamic>{},
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => ProjectTransferPayload.parse(
          jsonEncode({
            'nahpu_project': 'project',
            'version': 99,
            'project': {'uuid': 'a', 'name': 'A'},
            'records': <String, dynamic>{},
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects unsafe archive paths', () {
      final json = _payload().toJson();
      json['media'] = [
        {
          'sourceId': 'media:1',
          'kind': 'site',
          'archivePath': '../outside.jpg',
          'originalFileName': 'outside.jpg',
        },
      ];

      expect(
        () => ProjectTransferPayload.parse(jsonEncode(json)),
        throwsFormatException,
      );
    });
  });

  group('ProjectTransferService', () {
    late Database database;
    late WidgetRef widgetRef;
    late ProjectTransferService service;

    setUp(() {
      PackageInfo.setMockInitialValues(
        appName: 'NAHPU',
        packageName: 'org.nahpu.app',
        version: '1.0.0',
        buildNumber: '36',
        buildSignature: '',
      );
    });

    Future<void> setUpService(WidgetTester tester) async {
      database = Database.forTesting(
        DatabaseConnection(NativeDatabase.memory()),
      );
      WidgetRef? capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, child) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      widgetRef = capturedRef!;
      widgetRef
          .read(projectUuidProvider.notifier)
          .updateProjectUuid('project-a');
      await database
          .into(database.project)
          .insert(
            const ProjectCompanion(
              uuid: Value('project-a'),
              name: Value('Project A'),
            ),
          );
      service = ProjectTransferService(ref: widgetRef);
    }

    testWidgets('exports only taxonomy referenced by active specimens', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      final usedTaxon = await database
          .into(database.taxonomy)
          .insert(
            const TaxonomyCompanion(
              genus: Value('Myotis'),
              specificEpithet: Value('lucifugus'),
            ),
          );
      await database
          .into(database.taxonomy)
          .insert(
            const TaxonomyCompanion(
              genus: Value('Unused'),
              specificEpithet: Value('taxon'),
            ),
          );
      await database
          .into(database.specimen)
          .insert(
            SpecimenCompanion(
              uuid: const Value('specimen-a'),
              projectUuid: const Value('project-a'),
              speciesID: Value(usedTaxon),
            ),
          );

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.rows('taxonomy'), hasLength(1));
      expect(payload.rows('taxonomy').single['genus'], 'Myotis');
      expect(payload.rows('specimen'), hasLength(1));
    });

    testWidgets('exports invertebrate attributes with project specimens', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('invertebrate-a'),
              projectUuid: Value('project-a'),
              taxonGroup: Value('Invertebrates'),
            ),
          );
      await database
          .into(database.invertebrateAttribute)
          .insert(
            const InvertebrateAttributeCompanion(
              specimenUuid: Value('invertebrate-a'),
              headWidth: Value(3.25),
              lifeStage: Value('Adult'),
            ),
          );

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.version, projectTransferVersion);
      expect(payload.rows('invertebrateAttribute'), hasLength(1));
      expect(payload.rows('invertebrateAttribute').single['headWidth'], 3.25);
      expect(
        payload.rows('invertebrateAttribute').single['lifeStage'],
        'Adult',
      );
    });

    testWidgets('exports native fossil site and specimen attributes', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      final siteId = await database
          .into(database.site)
          .insert(const SiteCompanion(projectUuid: Value('project-a')));
      await database
          .into(database.fossilSite)
          .insert(
            FossilSiteCompanion(
              siteID: Value(siteId),
              formation: const Value('Hell Creek'),
              rockType: const Value('Mudstone'),
              sedimentologyRemark: const Value('Cross-bedded'),
            ),
          );
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('fossil'),
              projectUuid: Value('project-a'),
              taxonGroup: Value('Fossils'),
            ),
          );
      await FossilSpecimenQuery(database).save(
        'fossil',
        const FossilAttributeCompanion(
          fossilType: Value('Body fossil'),
          ontogeneticStage: Value('Juvenile'),
        ),
      );
      await PreparationHistoryQuery(database).insertEntry(
        PreparationHistoryCompanion.insert(
          specimenUuid: 'fossil',
          preparationDate: const Value('2026-11-02'),
          preparationMethod: const Value('Gluing'),
        ),
      );

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.rows('fossilSite'), hasLength(1));
      expect(payload.rows('fossilSite').single['siteID'], siteId);
      expect(payload.rows('fossilSite').single['formation'], 'Hell Creek');
      expect(payload.rows('fossilSite').single['rockType'], 'Mudstone');
      expect(
        payload.rows('fossilSite').single['sedimentologyRemark'],
        'Cross-bedded',
      );
      expect(payload.rows('fossilAttribute').single['specimenUuid'], 'fossil');
      expect(
        payload.rows('fossilAttribute').single['fossilType'],
        'Body fossil',
      );
      final history = payload.rows('preparationHistory').single;
      expect(history['specimenUuid'], 'fossil');
      expect(history['preparationMethod'], 'Gluing');
      expect(history['preparationDate'], '2026-11-02');
    });

    testWidgets('omits media whose file is missing from disk', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      final siteId = await database
          .into(database.site)
          .insert(const SiteCompanion(projectUuid: Value('project-a')));
      final mediaId = await database
          .into(database.media)
          .insert(
            const MediaCompanion(
              projectUuid: Value('project-a'),
              category: Value('sites'),
              fileName: Value('missing.jpg'),
            ),
          );
      await database
          .into(database.siteMedia)
          .insert(
            SiteMediaCompanion(siteId: Value(siteId), mediaId: Value(mediaId)),
          );

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.rows('media'), isEmpty);
      expect(payload.rows('siteMedia'), isEmpty);
      expect(payload.mediaFiles, isEmpty);
      expect(payload.warnings, contains('Missing media omitted: missing.jpg'));
    });

    testWidgets('exports symbiont identifiers and event data links', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.personnel)
          .insert(
            const PersonnelCompanion(
              uuid: Value('identifier'),
              name: Value('Symbiont identifier'),
            ),
          );
      final symbiontTaxon = await database
          .into(database.taxonomy)
          .insert(
            const TaxonomyCompanion(
              taxonRank: Value('genus'),
              genus: Value('Ixodes'),
            ),
          );
      final eventId = await database
          .into(database.collEvent)
          .insert(const CollEventCompanion(projectUuid: Value('project-a')));
      await database
          .into(database.specimen)
          .insert(
            SpecimenCompanion(
              uuid: const Value('specimen-a'),
              projectUuid: const Value('project-a'),
              collEventID: Value(eventId),
            ),
          );
      await database
          .into(database.symbiontDetection)
          .insert(
            const SymbiontDetectionCompanion(
              specimenUuid: Value('specimen-a'),
              symbiontDetected: Value(1),
            ),
          );
      await database
          .into(database.symbiont)
          .insert(
            SymbiontCompanion(
              specimenUuid: const Value('specimen-a'),
              speciesID: Value(symbiontTaxon),
              determinerID: const Value('identifier'),
              symbiontID: const Value('P-1'),
              symbiontUuid: const Value('symbiont-uuid'),
            ),
          );
      final dataId = await database
          .into(database.associatedData)
          .insert(
            const AssociatedDataCompanion(
              projectUuid: Value('project-a'),
              name: Value('Event data'),
            ),
          );
      await database
          .into(database.eventAssociatedData)
          .insert(
            EventAssociatedDataCompanion(
              eventID: Value(eventId),
              associatedDataId: Value(dataId),
            ),
          );
      final customFieldService = CustomFieldService(database);
      final customField = await customFieldService.createDefinition(
        const CustomFieldDraft(
          name: 'Wind direction',
          type: FieldType.text,
          placement: FieldUISection.environmentalData,
          scope: FieldScope.project,
          projectUuid: 'project-a',
        ),
      );
      await customFieldService.setValue(
        CustomFieldOwner.environment(eventId),
        customField.id!,
        'Northwest',
      );

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.rows('symbiont'), hasLength(1));
      expect(payload.rows('symbiont').single['determinerID'], 'identifier');
      expect(payload.rows('personnel').single['uuid'], 'identifier');
      expect(payload.rows('taxonomy').single['genus'], 'Ixodes');
      expect(payload.rows('eventAssociatedData'), hasLength(1));
      expect(payload.rows('eventAssociatedData').single['eventID'], eventId);
      expect(payload.rows('customFieldDefinition'), hasLength(1));
      expect(payload.rows('customFieldValue'), hasLength(1));
      expect(payload.rows('customFieldValue').single['eventId'], eventId);
    });

    testWidgets('export survives disposal of its originating widget', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.sourceProjectUuid, 'project-a');
      expect(payload.projectName, 'Project A');
    });

    testWidgets('exports shared specimen and site associated-data links', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('specimen-a'),
              projectUuid: Value('project-a'),
            ),
          );
      final siteId = await database
          .into(database.site)
          .insert(const SiteCompanion(projectUuid: Value('project-a')));
      final query = AssociatedDataQuery(database);
      final dataId = await query.createSpecimenDataAssociation(
        'specimen-a',
        const AssociatedDataCompanion(name: Value('Recording')),
      );
      await query.linkToSite(dataId, siteId);

      final payload = await tester.runAsync(service.buildExport);

      expect(payload!.version, projectTransferVersion);
      expect(payload.rows('associatedData'), hasLength(1));
      expect(payload.rows('specimenAssociatedData'), hasLength(1));
      expect(payload.rows('siteAssociatedData'), hasLength(1));
    });

    testWidgets('finds normalized taxonomy and cross-project UUID conflicts', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.taxonomy)
          .insert(
            const TaxonomyCompanion(
              genus: Value('Myotis'),
              specificEpithet: Value('Lucifugus'),
            ),
          );
      await database
          .into(database.project)
          .insert(
            const ProjectCompanion(
              uuid: Value('project-b'),
              name: Value('Project B'),
            ),
          );
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('shared-specimen'),
              projectUuid: Value('project-b'),
            ),
          );
      final payload = _payload(
        records: {
          'taxonomy': [
            {'id': 10, 'genus': ' myotis ', 'specificEpithet': 'lucifugus'},
          ],
          'specimen': [
            {
              'uuid': 'shared-specimen',
              'projectUuid': 'project-a',
              'speciesID': 10,
            },
          ],
        },
      );

      final plan = await service.planImport(payload);
      final taxonConflict = plan.conflicts.singleWhere(
        (conflict) => conflict.section == ProjectTransferSection.taxonomy,
      );
      final specimenConflict = plan.conflicts.singleWhere(
        (conflict) => conflict.section == ProjectTransferSection.specimens,
      );

      expect(taxonConflict.warning, contains('shared across projects'));
      expect(specimenConflict.allowedActions, [
        ProjectTransferConflictAction.importAsNew,
        ProjectTransferConflictAction.skip,
      ]);
    });

    testWidgets('new-project import rejects an existing project UUID', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);

      await expectLater(
        service.planImport(
          _payload(),
          mode: ProjectTransferImportMode.newProject,
        ),
        throwsA(isA<ProjectTransferProjectExistsException>()),
      );
    });

    testWidgets(
      'new-project import detects normalized names and accepts a rename',
      (tester) async {
        await setUpService(tester);
        addTearDown(database.close);
        final payload = _payload(
          projectUuid: 'project-b',
          projectName: ' project a ',
        );
        final plan = await service.planImport(
          payload,
          mode: ProjectTransferImportMode.newProject,
        );
        expect(plan.nameConflict?.uuid, 'project-a');

        final extraction = Directory.systemTemp.createTempSync(
          'nahpu-transfer-test-',
        );
        addTearDown(() {
          if (extraction.existsSync()) extraction.deleteSync(recursive: true);
        });
        Object? blockedError;
        await tester.runAsync(() async {
          try {
            await service.importProject(
              plan,
              forceMerge: false,
              conflictActions: const {},
              importedProjectFields: const {},
              extractedDirectory: extraction,
            );
          } catch (error) {
            blockedError = error;
          }
        });
        expect(blockedError, isA<FormatException>());
        expect(
          await (database.select(
            database.project,
          )..where((row) => row.uuid.equals('project-b'))).get(),
          isEmpty,
        );
        await tester.runAsync(
          () => service.importProject(
            plan,
            forceMerge: false,
            conflictActions: const {},
            importedProjectFields: const {},
            extractedDirectory: extraction,
            destinationProjectName: 'Project B',
          ),
        );

        final imported = await (database.select(
          database.project,
        )..where((row) => row.uuid.equals('project-b'))).getSingle();
        expect(imported.name, 'Project B');
      },
    );

    testWidgets('new-project import creates project-scoped records', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.personnel)
          .insert(
            const PersonnelCompanion(
              uuid: Value('person-1'),
              name: Value('Current person'),
            ),
          );
      final taxonId = await database
          .into(database.taxonomy)
          .insert(
            const TaxonomyCompanion(
              genus: Value('Myotis'),
              specificEpithet: Value('lucifugus'),
            ),
          );
      final payload = _payload(
        projectUuid: 'project-b',
        projectName: 'Project B',
        records: {
          'personnel': [
            {'uuid': 'person-1', 'name': 'Imported person'},
          ],
          'taxonomy': [
            {'id': 20, 'genus': 'myotis', 'specificEpithet': 'Lucifugus'},
          ],
          'site': [
            {
              'id': 8,
              'siteID': 'Remote camp',
              'projectUuid': 'project-b',
              'leadStaffId': 'person-1',
            },
          ],
          'fossilSite': [
            {
              'siteID': 8,
              'formation': 'Hell Creek',
              'rockType': 'Sandstone',
              'sedimentologyRemark': 'Reworked',
            },
          ],
          'collEvent': [
            {'id': 9, 'projectUuid': 'project-b', 'siteID': 8},
          ],
          'customFieldDefinition': [
            {
              'id': 30,
              'uuid': 'environment-wind-direction',
              'name': 'Wind direction',
              'type': 'text',
              'uiSection': 'environmentalData',
              'scope': 'project',
              'projectUuid': 'project-b',
            },
          ],
          'customFieldValue': [
            {
              'id': 31,
              'fieldDefinitionId': 30,
              'projectUuid': 'project-b',
              'value': 'Northwest',
              'eventId': 9,
            },
          ],
          'specimen': [
            {
              'uuid': 'remote-specimen',
              'projectUuid': 'project-b',
              'collEventID': 9,
              'speciesID': 20,
            },
          ],
          'narrative': [
            {'id': 10, 'projectUuid': 'project-b', 'siteID': 8},
          ],
        },
      );
      final plan = await service.planImport(
        payload,
        mode: ProjectTransferImportMode.newProject,
      );
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      await tester.runAsync(
        () => service.importProject(
          plan,
          forceMerge: false,
          conflictActions: const {},
          importedProjectFields: const {},
          extractedDirectory: extraction,
        ),
      );

      expect(
        (await database.select(database.site).get()).single.projectUuid,
        'project-b',
      );
      expect(
        (await database.select(database.collEvent).get()).single.projectUuid,
        'project-b',
      );
      final importedEvent = await database
          .select(database.collEvent)
          .getSingle();
      final customValue = await database
          .select(database.customFieldValue)
          .getSingle();
      expect(customValue.eventId, importedEvent.id);
      expect(customValue.value, 'Northwest');
      expect(
        (await database.select(database.fossilSite).get()).single.formation,
        'Hell Creek',
      );
      final specimen = await database.select(database.specimen).getSingle();
      final fossilSite = await database.select(database.fossilSite).getSingle();
      expect(fossilSite.siteID, importedEvent.siteID);
      expect(fossilSite.rockType, 'Sandstone');
      expect(fossilSite.sedimentologyRemark, 'Reworked');
      expect(specimen.projectUuid, 'project-b');
      expect(specimen.speciesID, taxonId);
      expect(
        (await database.select(database.narrative).get()).single.projectUuid,
        'project-b',
      );
      final links = await database.select(database.personnelList).get();
      expect(
        links.any(
          (link) =>
              link.projectUuid == 'project-b' &&
              link.personnelUuid == 'person-1',
        ),
        isTrue,
      );
    });

    testWidgets('new-project import regenerates conflicting specimen UUIDs', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('shared-specimen'),
              projectUuid: Value('project-a'),
            ),
          );
      final payload = _payload(
        projectUuid: 'project-b',
        projectName: 'Project B',
        records: {
          'specimen': [
            {'uuid': 'shared-specimen', 'projectUuid': 'project-b'},
          ],
          'fossilAttribute': [
            {
              'specimenUuid': 'shared-specimen',
              'fossilType': 'Trace fossil',
              'specimenDescription': 'Trackway',
            },
          ],
          'preparationHistory': [
            {
              'id': 41,
              'specimenUuid': 'shared-specimen',
              'preparationDate': '2026-10-01',
              'preparationMethod': 'Etching',
              'preparationNotes': 'Acetic acid bath',
            },
          ],
        },
      );
      final plan = await service.planImport(
        payload,
        mode: ProjectTransferImportMode.newProject,
      );
      final conflict = plan.conflicts.single;
      expect(conflict.allowedActions, [
        ProjectTransferConflictAction.importAsNew,
        ProjectTransferConflictAction.skip,
      ]);
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      // The UUID belongs to another project, so the user has to pick an
      // action before the import will run.
      expect(conflict.requiresChoice, isTrue);
      final blocked = await tester.runAsync(() async {
        try {
          await service.importProject(
            plan,
            forceMerge: false,
            conflictActions: const {},
            importedProjectFields: const {},
            extractedDirectory: extraction,
          );
          return null;
        } on FormatException catch (error) {
          return error;
        }
      });
      expect(blocked, isA<FormatException>());

      await tester.runAsync(
        () => service.importProject(
          plan,
          forceMerge: false,
          conflictActions: {
            conflict.id: ProjectTransferConflictAction.importAsNew,
          },
          importedProjectFields: const {},
          extractedDirectory: extraction,
        ),
      );

      final imported = await (database.select(
        database.specimen,
      )..where((row) => row.projectUuid.equals('project-b'))).getSingle();
      expect(imported.uuid, isNot('shared-specimen'));
      final fossil = await database
          .select(database.fossilAttribute)
          .getSingle();
      expect(fossil.specimenUuid, imported.uuid);
      expect(fossil.fossilType, 'Trace fossil');
      expect(fossil.specimenDescription, 'Trackway');
      final history = await database
          .select(database.preparationHistory)
          .getSingle();
      expect(history.specimenUuid, imported.uuid);
      expect(history.preparationMethod, 'Etching');
      expect(history.preparationNotes, 'Acetic acid bath');
    });

    testWidgets('matches events on site, start date, and suffix', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      final siteId = await database
          .into(database.site)
          .insert(
            const SiteCompanion(
              siteID: Value('Camp A'),
              projectUuid: Value('project-a'),
            ),
          );
      await database
          .into(database.collEvent)
          .insert(
            CollEventCompanion(
              projectUuid: const Value('project-a'),
              siteID: Value(siteId),
              startDate: const Value('2026-05-01'),
              startTime: const Value('06:00'),
              idSuffix: const Value('A'),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'site': [
              {'id': 1, 'siteID': 'Camp A', 'projectUuid': 'project-a'},
            ],
            'collEvent': [
              {
                'id': 5,
                'projectUuid': 'project-a',
                'siteID': 1,
                'startDate': '2026-05-01',
                // A different start time is still the same field event.
                'startTime': '07:30',
                'idSuffix': 'A',
              },
            ],
          },
        ),
      );

      final conflict = plan.conflicts.singleWhere(
        (item) => item.section == ProjectTransferSection.events,
      );
      expect(conflict.label, 'Camp A-2026-05-01-A');
      expect(conflict.requiresChoice, isFalse);
      expect(plan.newBySection[ProjectTransferSection.events], 0);
    });

    testWidgets('blocks an event ID that matches more than one event', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      final siteId = await database
          .into(database.site)
          .insert(
            const SiteCompanion(
              siteID: Value('Camp A'),
              projectUuid: Value('project-a'),
            ),
          );
      for (var index = 0; index < 2; index++) {
        await database
            .into(database.collEvent)
            .insert(
              CollEventCompanion(
                projectUuid: const Value('project-a'),
                siteID: Value(siteId),
                startDate: const Value('2026-05-01'),
                idSuffix: const Value('A'),
              ),
            );
      }

      final plan = await service.planImport(
        _payload(
          records: {
            'site': [
              {'id': 1, 'siteID': 'Camp A', 'projectUuid': 'project-a'},
            ],
            'collEvent': [
              {
                'id': 5,
                'projectUuid': 'project-a',
                'siteID': 1,
                'startDate': '2026-05-01',
                'idSuffix': 'A',
              },
            ],
          },
        ),
      );

      final conflict = plan.conflicts.singleWhere(
        (item) => item.section == ProjectTransferSection.events,
      );
      expect(conflict.requiresChoice, isTrue);
      expect(conflict.allowedActions, [ProjectTransferConflictAction.skip]);
      expect(conflict.warning, contains('Camp A-2026-05-01-A'));
      expect(conflict.warning, contains('distinct suffixes'));
      expect(unresolvedConflicts(plan, const {}), contains(conflict));
    });

    testWidgets('blocks a duplicate personnel field ID', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.personnel)
          .insert(
            const PersonnelCompanion(
              uuid: Value('person-1'),
              name: Value('Heru Handika'),
              initial: Value('HH'),
            ),
          );
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('local-specimen'),
              projectUuid: Value('project-a'),
              catalogerID: Value('person-1'),
              fieldNumber: Value(12),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'personnel': [
              {'uuid': 'person-1', 'name': 'Heru Handika', 'initial': 'HH'},
            ],
            'specimen': [
              {
                'uuid': 'imported-specimen',
                'projectUuid': 'project-a',
                'catalogerID': 'person-1',
                'fieldNumber': 12,
              },
            ],
          },
        ),
      );

      final conflict = plan.conflicts.singleWhere(
        (item) => item.id.startsWith('specimenFieldId:'),
      );
      expect(conflict.label, 'HH12');
      expect(conflict.requiresChoice, isTrue);
      expect(conflict.allowedActions, [ProjectTransferConflictAction.skip]);
      expect(conflict.warning, contains('already in use'));
      expect(conflict.warning, contains('skip'));
    });

    testWidgets('blocks a duplicate project field ID', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .update(database.project)
          .replace(
            const ProjectCompanion(
              uuid: Value('project-a'),
              name: Value('Project A'),
              catalogNumberPrefix: Value('NAH'),
              catalogNumberSuffix: Value('-M'),
            ),
          );
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('local-specimen'),
              projectUuid: Value('project-a'),
              projectFieldNumber: Value(7),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {
                'uuid': 'imported-specimen',
                'projectUuid': 'project-a',
                'projectFieldNumber': 7,
              },
            ],
          },
        ),
      );

      final conflict = plan.conflicts.singleWhere(
        (item) => item.id.startsWith('specimenFieldId:'),
      );
      expect(conflict.label, 'NAH7-M');
      expect(conflict.requiresChoice, isTrue);
    });

    testWidgets('blocks duplicate tissue and barcode IDs', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('local-specimen'),
              projectUuid: Value('project-a'),
            ),
          );
      await database
          .into(database.specimenPart)
          .insert(
            const SpecimenPartCompanion(
              specimenUuid: Value('local-specimen'),
              tissueID: Value('T100'),
              barcodeID: Value('B200'),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {'uuid': 'imported-specimen', 'projectUuid': 'project-a'},
            ],
            'specimenPart': [
              {
                'id': 1,
                'specimenUuid': 'imported-specimen',
                'tissueID': 'T100',
                'barcodeID': 'B200',
              },
            ],
          },
        ),
      );

      final tissue = plan.conflicts.singleWhere(
        (item) => item.id == 'specimenPart.tissueID:1',
      );
      final barcode = plan.conflicts.singleWhere(
        (item) => item.id == 'specimenPart.barcodeID:1',
      );
      expect(tissue.label, 'T100');
      expect(tissue.requiresChoice, isTrue);
      expect(barcode.label, 'B200');
      expect(barcode.requiresChoice, isTrue);
    });

    testWidgets('blocks a field ID repeated inside the archive', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);

      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {
                'uuid': 'imported-one',
                'projectUuid': 'project-a',
                'projectFieldNumber': 3,
              },
              {
                'uuid': 'imported-two',
                'projectUuid': 'project-a',
                'projectFieldNumber': 3,
              },
            ],
          },
        ),
      );

      // Only the second copy conflicts; the first one claims the ID.
      final conflict = plan.conflicts.singleWhere(
        (item) => item.id.startsWith('specimenFieldId:'),
      );
      expect(conflict.id, 'specimenFieldId:imported-two');
    });

    testWidgets('does not flag a specimen against its own record', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('shared-specimen'),
              projectUuid: Value('project-a'),
              projectFieldNumber: Value(4),
            ),
          );
      await database
          .into(database.specimenPart)
          .insert(
            const SpecimenPartCompanion(
              specimenUuid: Value('shared-specimen'),
              tissueID: Value('T1'),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {
                'uuid': 'shared-specimen',
                'projectUuid': 'project-a',
                'projectFieldNumber': 4,
              },
            ],
            'specimenPart': [
              {'id': 1, 'specimenUuid': 'shared-specimen', 'tissueID': 'T1'},
            ],
          },
        ),
      );

      expect(plan.conflicts.where((item) => item.requiresChoice), isEmpty);
      expect(plan.conflicts.single.id, 'specimen:shared-specimen');
    });

    testWidgets('surfaces a symbiont UUID collision', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('local-specimen'),
              projectUuid: Value('project-a'),
            ),
          );
      await database
          .into(database.symbiont)
          .insert(
            const SymbiontCompanion(
              specimenUuid: Value('local-specimen'),
              symbiontUuid: Value('symbiont-1'),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {'uuid': 'imported-specimen', 'projectUuid': 'project-a'},
            ],
            'symbiont': [
              {
                'id': 1,
                'specimenUuid': 'imported-specimen',
                'symbiontUuid': 'symbiont-1',
                'symbiontID': 'P-1',
              },
            ],
          },
        ),
      );

      final conflict = plan.conflicts.singleWhere(
        (item) => item.id == 'symbiontUuid:1',
      );
      expect(conflict.requiresChoice, isTrue);
      expect(conflict.allowedActions, [
        ProjectTransferConflictAction.importAsNew,
        ProjectTransferConflictAction.skip,
      ]);
    });

    testWidgets('child conflicts fall away when the specimen is skipped', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('local-specimen'),
              projectUuid: Value('project-a'),
              projectFieldNumber: Value(9),
            ),
          );
      await database
          .into(database.specimenPart)
          .insert(
            const SpecimenPartCompanion(
              specimenUuid: Value('local-specimen'),
              tissueID: Value('T9'),
            ),
          );

      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {
                'uuid': 'imported-specimen',
                'projectUuid': 'project-a',
                'projectFieldNumber': 9,
              },
            ],
            'specimenPart': [
              {'id': 1, 'specimenUuid': 'imported-specimen', 'tissueID': 'T9'},
            ],
          },
        ),
      );

      expect(unresolvedConflicts(plan, const {}), hasLength(2));
      // Skipping the specimen leaves nothing for the tissue ID to clash with.
      final resolved = {
        'specimenFieldId:imported-specimen': ProjectTransferConflictAction.skip,
      };
      expect(unresolvedConflicts(plan, resolved), isEmpty);
    });

    testWidgets('skipping a duplicate field ID leaves the record out', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.specimen)
          .insert(
            const SpecimenCompanion(
              uuid: Value('local-specimen'),
              projectUuid: Value('project-a'),
              projectFieldNumber: Value(2),
            ),
          );
      final plan = await service.planImport(
        _payload(
          records: {
            'specimen': [
              {
                'uuid': 'imported-specimen',
                'projectUuid': 'project-a',
                'projectFieldNumber': 2,
              },
            ],
          },
        ),
      );
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      final blocked = await tester.runAsync(() async {
        try {
          await service.importProject(
            plan,
            forceMerge: false,
            conflictActions: const {},
            importedProjectFields: const {},
            extractedDirectory: extraction,
          );
          return null;
        } on FormatException catch (error) {
          return error;
        }
      });
      expect(blocked, isA<FormatException>());

      final result = await tester.runAsync(
        () => service.importProject(
          plan,
          forceMerge: false,
          conflictActions: const {
            'specimenFieldId:imported-specimen':
                ProjectTransferConflictAction.skip,
          },
          importedProjectFields: const {},
          extractedDirectory: extraction,
        ),
      );

      expect(result!.skippedByConflict, 1);
      expect(await database.select(database.specimen).get(), hasLength(1));
    });

    testWidgets('blocks UUID mismatch unless force merge is enabled', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      final plan = await service.planImport(
        _payload(projectUuid: 'project-from-device-b'),
      );
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      await tester.runAsync(
        () => expectLater(
          service.importProject(
            plan,
            forceMerge: false,
            conflictActions: const {},
            importedProjectFields: const {},
            extractedDirectory: extraction,
          ),
          throwsFormatException,
        ),
      );
    });

    testWidgets('force merge assigns the active project UUID', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      final payload = _payload(
        projectUuid: 'project-from-device-b',
        records: {
          'site': [
            {
              'id': 8,
              'siteID': 'Remote camp',
              'projectUuid': 'project-from-device-b',
            },
          ],
        },
      );
      final plan = await service.planImport(payload);
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      await tester.runAsync(
        () => service.importProject(
          plan,
          forceMerge: true,
          conflictActions: const {},
          importedProjectFields: const {},
          extractedDirectory: extraction,
        ),
      );

      final importedSite = await database.select(database.site).getSingle();
      expect(importedSite.siteID, 'Remote camp');
      expect(importedSite.projectUuid, 'project-a');
    });

    testWidgets('force merge remaps associated-data links', (tester) async {
      await setUpService(tester);
      addTearDown(database.close);
      final payload = _payload(
        projectUuid: 'project-from-device-b',
        records: {
          'site': [
            {
              'id': 8,
              'siteID': 'Remote camp',
              'projectUuid': 'project-from-device-b',
            },
          ],
          'specimen': [
            {'uuid': 'remote-specimen', 'projectUuid': 'project-from-device-b'},
          ],
          'associatedData': [
            {
              'primaryId': 5,
              'projectUuid': 'project-from-device-b',
              'name': 'Recording',
            },
          ],
          'specimenAssociatedData': [
            {'specimenUuid': 'remote-specimen', 'associatedDataId': 5},
          ],
          'siteAssociatedData': [
            {'siteId': 8, 'associatedDataId': 5},
          ],
        },
      );
      final plan = await service.planImport(payload);
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      await tester.runAsync(
        () => service.importProject(
          plan,
          forceMerge: true,
          conflictActions: const {},
          importedProjectFields: const {},
          extractedDirectory: extraction,
        ),
      );

      final data = await database.select(database.associatedData).getSingle();
      expect(data.projectUuid, 'project-a');
      expect(data.name, 'Recording');
      expect(
        await database.select(database.specimenAssociatedData).get(),
        hasLength(1),
      );
      expect(
        await database.select(database.siteAssociatedData).get(),
        hasLength(1),
      );
    });

    testWidgets('rolls back all database writes when final import fails', (
      tester,
    ) async {
      await setUpService(tester);
      addTearDown(database.close);
      await database
          .into(database.project)
          .insert(
            const ProjectCompanion(
              uuid: Value('project-b'),
              name: Value('Duplicate name'),
            ),
          );
      final payload = _payload(
        projectName: 'Duplicate name',
        records: {
          'site': [
            {'id': 8, 'siteID': 'Should roll back', 'projectUuid': 'project-a'},
          ],
        },
      );
      final plan = await service.planImport(payload);
      final extraction = Directory.systemTemp.createTempSync(
        'nahpu-transfer-test-',
      );
      addTearDown(() {
        if (extraction.existsSync()) extraction.deleteSync(recursive: true);
      });

      Object? importError;
      await tester.runAsync(() async {
        try {
          await service.importProject(
            plan,
            forceMerge: false,
            conflictActions: const {},
            importedProjectFields: const {'name': true},
            extractedDirectory: extraction,
          );
        } catch (error) {
          importError = error;
        }
      });
      expect(importError, isNotNull);

      final active = await (database.select(
        database.project,
      )..where((row) => row.uuid.equals('project-a'))).getSingle();
      expect(active.name, 'Project A');
      expect(await database.select(database.site).get(), isEmpty);
    });
  });

  group('conflict resolution rules', () {
    ProjectTransferConflict conflict(
      String id, {
      bool requiresChoice = false,
      List<String> parents = const [],
    }) => ProjectTransferConflict(
      id: id,
      section: ProjectTransferSection.specimens,
      label: id,
      currentSummary: 'current',
      importedSummary: 'imported',
      requiresChoice: requiresChoice,
      parentConflictIds: parents,
    );

    ProjectTransferImportPlan planWith(
      List<ProjectTransferConflict> conflicts,
    ) => ProjectTransferImportPlan(
      payload: _payload(),
      mode: ProjectTransferImportMode.merge,
      destinationProjectUuid: 'project-a',
      destinationProjectName: 'Project A',
      conflicts: conflicts,
      matchedBySection: const {},
      newBySection: const {},
      warnings: const [],
    );

    test('a conflict without parents always applies', () {
      expect(isConflictActive(conflict('a'), const {}), isTrue);
    });

    test('a child falls away when its parent is skipped or kept', () {
      final child = conflict('child', parents: const ['parent']);
      for (final action in const [
        ProjectTransferConflictAction.skip,
        ProjectTransferConflictAction.keepCurrent,
      ]) {
        expect(isConflictActive(child, {'parent': action}), isFalse);
      }
      for (final action in const [
        ProjectTransferConflictAction.useImported,
        ProjectTransferConflictAction.importAsNew,
      ]) {
        expect(isConflictActive(child, {'parent': action}), isTrue);
      }
    });

    test('any skipped parent takes the child out', () {
      final child = conflict('child', parents: const ['one', 'two']);
      expect(
        isConflictActive(child, const {
          'one': ProjectTransferConflictAction.importAsNew,
          'two': ProjectTransferConflictAction.skip,
        }),
        isFalse,
      );
    });

    test('only blocking conflicts without an action are unresolved', () {
      final plan = planWith([
        conflict('plain'),
        conflict('blocking', requiresChoice: true),
        conflict('answered', requiresChoice: true),
      ]);

      expect(
        unresolvedConflicts(plan, const {
          'answered': ProjectTransferConflictAction.skip,
        }).map((item) => item.id),
        ['blocking'],
      );
    });

    test('an inactive blocking conflict does not hold up the import', () {
      final plan = planWith([
        conflict('parent', requiresChoice: true),
        conflict('child', requiresChoice: true, parents: const ['parent']),
      ]);

      expect(
        unresolvedConflicts(plan, const {
          'parent': ProjectTransferConflictAction.skip,
        }),
        isEmpty,
      );
    });
  });

  testWidgets('project menu distinguishes transfers from record bundles', (
    tester,
  ) async {
    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);
    await database
        .into(database.project)
        .insert(
          const ProjectCompanion(
            uuid: Value('project-a'),
            name: Value('Project A'),
          ),
        );
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);
    container.read(projectUuidProvider.notifier).updateProjectUuid('project-a');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(drawer: ProjectMenuDrawer())),
      ),
    );
    await tester.pump();
    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('Merge project'), findsOneWidget);
    expect(find.text('Create project'), findsNothing);
    expect(find.text('Export project'), findsOneWidget);
    expect(find.text('Bundle records'), findsOneWidget);
    expect(find.text('Bundle project'), findsNothing);
  });

  testWidgets('import wizard requires file and backup acknowledgment', (
    tester,
  ) async {
    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);
    await database
        .into(database.project)
        .insert(
          const ProjectCompanion(
            uuid: Value('project-a'),
            name: Value('Project A'),
          ),
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: const MaterialApp(home: ImportProjectScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('Merge project'), findsOneWidget);
    expect(find.text('Back up before merging'), findsOneWidget);
    expect(find.text('Back up before importing'), findsNothing);
    expect(find.text('Back up now'), findsOneWidget);
    final continueButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Continue'),
    );
    expect(continueButton.onPressed, isNull);
  });

  testWidgets('wide transfer wizards use the rounded themed step rail', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);

    for (final screen in <Widget>[
      const ImportProjectScreen(),
      const ImportProjectScreen.newProject(),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: MaterialApp(home: screen),
        ),
      );
      await tester.pump();

      final rail = tester.widget<Container>(
        find.byKey(const ValueKey('nahpu-wizard-step-rail')),
      );
      final decoration = rail.decoration! as BoxDecoration;
      final theme = Theme.of(
        tester.element(find.byKey(const ValueKey('nahpu-wizard-step-rail'))),
      );
      final firstStep = tester.widget<ListTile>(find.byType(ListTile).first);

      expect(decoration.borderRadius, BorderRadius.circular(NahpuRadius.lg));
      // The rail carries the standard panel look: same fill and same border as
      // the file settings card.
      expect(
        decoration.color,
        theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      );
      expect(decoration.border, isA<Border>());
      expect(find.byType(VerticalDivider), findsNothing);
      expect(firstStep.selectedTileColor, theme.colorScheme.primaryContainer);
      expect(firstStep.selectedColor, theme.colorScheme.onPrimaryContainer);
    }
  });

  testWidgets('compact transfer wizard keeps horizontal step chips', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: const MaterialApp(home: ImportProjectScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(ChoiceChip), findsWidgets);
    expect(find.byKey(const ValueKey('nahpu-wizard-step-rail')), findsNothing);
  });

  testWidgets('home menu exposes project actions and Cookbook before About', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(drawer: HomeMenuDrawer())),
    );
    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('Create project'), findsOneWidget);
    expect(find.text('Import project'), findsOneWidget);
    expect(find.text('Cookbook'), findsOneWidget);
    expect(find.text('How-to recipes'), findsNothing);
    expect(find.text('Learning resources'), findsNothing);

    final drawerText = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(HomeMenuDrawer),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .toList();
    expect(
      drawerText.indexOf('Cookbook'),
      lessThan(drawerText.indexOf('About')),
    );
  });

  testWidgets('home actions expose project creation and import', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          settingProvider.overrideWithValue(preferences),
        ],
        child: const MaterialApp(home: Home()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Create project'), findsOneWidget);
    expect(find.text('Import project'), findsOneWidget);

    await tester.ensureVisible(find.text('Import project'));
    await tester.tap(find.text('Import project'));
    await tester.pumpAndSettle();

    expect(find.byType(ImportProjectScreen), findsOneWidget);
  });

  testWidgets('new-project import uses the focused conflict wizard', (
    tester,
  ) async {
    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: const MaterialApp(home: ImportProjectScreen.newProject()),
      ),
    );
    await tester.pump();

    expect(find.text('Import project'), findsOneWidget);
    expect(find.text('Back up before importing'), findsOneWidget);
    expect(find.text('Sites'), findsNothing);
    expect(find.text('Events'), findsNothing);
    expect(find.text('Narratives'), findsNothing);
  });
  test('payload JSON omits collections the project never populated', () {
    final payload = _payload(
      records: {
        'site': [
          {'id': 1, 'siteID': 'Camp A', 'projectUuid': 'project-a'},
        ],
        'mammalAttribute': [
          {'specimenUuid': 'specimen-1'},
        ],
        'birdAttribute': const [],
        'invertebrateAttribute': const [],
      },
    );

    final decoded = jsonDecode(payload.encoded) as Map<String, dynamic>;
    final records = decoded['records'] as Map<String, dynamic>;

    expect(records.keys, containsAll(<String>{'site', 'mammalAttribute'}));
    expect(records.containsKey('birdAttribute'), isFalse);
    expect(records.containsKey('invertebrateAttribute'), isFalse);

    // A pruned payload still round-trips: readers treat a missing collection
    // as empty.
    final restored = ProjectTransferPayload.parse(payload.encoded);
    expect(restored.rows('mammalAttribute'), hasLength(1));
    expect(restored.rows('birdAttribute'), isEmpty);
  });
}

ProjectTransferPayload _payload({
  String projectUuid = 'project-a',
  String projectName = 'Project A',
  Map<String, List<Map<String, dynamic>>>? records,
}) {
  return ProjectTransferPayload(
    exportedAt: '2026-07-23T12:00:00Z',
    appVersion: '1.0.0+36',
    databaseVersion: kSchemaVersion,
    project: {'uuid': projectUuid, 'name': projectName},
    records:
        records ??
        {
          'site': [
            {'id': 1, 'siteID': 'Camp A', 'projectUuid': projectUuid},
          ],
        },
  );
}
