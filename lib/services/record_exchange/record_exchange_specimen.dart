import 'dart:io';

import 'package:drift/drift.dart' as db;
import 'package:path/path.dart' as path;
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/database/media_queries.dart';
import 'package:nahpu/services/database/specimen_queries.dart';
import 'package:nahpu/services/common/io_services.dart';
import 'package:nahpu/services/media/media_services.dart';
import 'package:nahpu/services/record_exchange/record_exchange_database.dart';
import 'package:nahpu/services/record_exchange/record_exchange_custom_fields.dart';
import 'package:nahpu/services/record_exchange/record_exchange_models.dart';
import 'package:nahpu/services/record_exchange/record_exchange_site_event.dart';
import 'package:nahpu/services/types/import.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/services/types/associated_data.dart';
import 'package:nahpu/services/associated_data/associated_data_services.dart';
import 'package:nahpu/services/settings/controlled_vocabulary_services.dart';
import 'package:uuid/uuid.dart';

/// Exchanges a specimen and its related attributes using the portable wire
/// format.
///
/// The wire key remains `measurements` for compatibility even though records
/// are persisted in taxon-specific attribute tables.
class RecordExchangeSpecimen extends AppServices {
  const RecordExchangeSpecimen({required super.ref});

  RecordExchangeDatabase get support => RecordExchangeDatabase(ref: ref);

  Future<RecordExchangePayload> exportSpecimen(
    String specimenUuid, {
    required bool includeMedia,
  }) async {
    final specimen =
        await (dbAccess.select(dbAccess.specimen)
              ..where((row) => row.uuid.equals(specimenUuid))
              ..where((row) => row.projectUuid.equals(currentProjectUuid)))
            .getSingleOrNull();
    if (specimen == null) {
      throw const FormatException('Specimen could not be found.');
    }

    final parts = await SpecimenPartQuery(
      dbAccess,
    ).getSpecimenParts(specimenUuid);
    final symbionts = await (dbAccess.select(
      dbAccess.symbiont,
    )..where((row) => row.specimenUuid.equals(specimenUuid))).get();
    final symbiontDetection = await (dbAccess.select(
      dbAccess.symbiontDetection,
    )..where((row) => row.specimenUuid.equals(specimenUuid))).getSingleOrNull();
    final individuals = await SpecimenIndividualQuery(
      dbAccess,
    ).getIndividuals(specimenUuid);
    final preparationHistory = await PreparationHistoryQuery(
      dbAccess,
    ).getBySpecimenUuid(specimenUuid);
    final partIndividuals = await SpecimenPartIndividualQuery(
      dbAccess,
    ).getLinksForSpecimen(specimenUuid);
    final symbiontIndividuals = await SymbiontIndividualQuery(
      dbAccess,
    ).getLinksForSpecimen(specimenUuid);

    final data = <String, dynamic>{
      'specimen':
          RecordExchangeDatabase.without(specimen.toJson(), {
            'projectUuid',
            'coordinateID',
            'collEventID',
            'speciesID',
          })..addAll({
            'sourceCoordinateID': specimen.coordinateID,
            'sourceCollEventID': specimen.collEventID,
            'sourceSpeciesID': specimen.speciesID,
          }),
      'measurements': await _exportAttributes(specimenUuid),
      'parts': parts
          .map(
            (value) => {
              ...RecordExchangeDatabase.without(value.toJson(), {
                'id',
                'specimenUuid',
              }),
              'sourcePartId': value.id,
            },
          )
          .toList(growable: false),
      'preparationHistory': preparationHistory
          .map(
            (value) => RecordExchangeDatabase.without(value.toJson(), {
              'id',
              'specimenUuid',
            }),
          )
          .toList(growable: false),
      'individuals': individuals
          .map(
            (value) => {
              ...RecordExchangeDatabase.without(value.toJson(), {
                'id',
                'specimenUuid',
              }),
              'sourceIndividualId': value.id,
            },
          )
          .toList(growable: false),
      'partIndividuals': partIndividuals
          .map(
            (value) => {
              'sourcePartId': value.partID,
              'sourceIndividualId': value.individualID,
            },
          )
          .toList(growable: false),
      'symbiontIndividuals': symbiontIndividuals
          .map(
            (value) => {
              'sourceSymbiontId': value.symbiontID,
              'sourceIndividualId': value.individualID,
            },
          )
          .toList(growable: false),
      'symbiontDetection': symbiontDetection == null
          ? null
          : RecordExchangeDatabase.without(symbiontDetection.toJson(), {
              'specimenUuid',
            }),
      'symbionts': symbionts
          .map(
            (value) => {
              ...RecordExchangeDatabase.without(value.toJson(), {
                'id',
                'specimenUuid',
              }),
              'sourceSymbiontId': value.id,
            },
          )
          .toList(growable: false),
      'symbiontTaxonomy': await _exportSymbiontTaxonomy(symbionts),
      'associatedData':
          (await AssociatedDataQuery(dbAccess).getAllAssociatedData(
            specimenUuid,
          )).map(support.portableAssociatedData).toList(growable: false),
      'coordinates': await _exportCoordinate(specimen.coordinateID),
      'taxonomy': await _exportTaxonomy(specimen.speciesID),
      'event': await _exportEvent(specimen.collEventID),
      'personnel': <Map<String, dynamic>>[],
      'customFields': await RecordExchangeCustomFields(ref: ref).export(
        specimenUuid: specimenUuid,
        specimenPartIds: parts.map((part) => part.id!).toList(growable: false),
        symbiontIds: symbionts
            .map((symbiont) => symbiont.id!)
            .toList(growable: false),
      ),
    };

    final personnel = <String, Map<String, dynamic>>{};
    await _addPersonnel(personnel, specimen.catalogerID);
    await _addPersonnel(personnel, specimen.determinerID);
    await _addPersonnel(personnel, specimen.preparatorID);
    for (final part in parts) {
      await _addPersonnel(personnel, part.personnelId);
    }
    for (final symbiont in symbionts) {
      await _addPersonnel(personnel, symbiont.determinerID);
      await _addPersonnel(personnel, symbiont.collectorID);
    }
    final event = data['event'];
    if (event is Map) {
      for (final person in RecordExchangePayload.mapList(event['personnel'])) {
        final uuid = person['uuid'];
        if (uuid is String) personnel[uuid] = person;
      }
    }

    final mediaFiles = <RecordExchangeMediaFile>[];
    if (includeMedia) {
      final media = await _exportMedia(specimenUuid, mediaFiles);
      data['media'] = media;
    }
    data['personnel'] = personnel.values.toList(growable: false);

    return RecordExchangePayload(
      type: RecordExchangeType.specimen,
      data: data,
      mediaFiles: mediaFiles,
    );
  }

  Future<RecordExchangeResult> importSpecimen(
    RecordExchangePayload payload, {
    String? targetUuid,
    SpecimenImportReferences references = const SpecimenImportReferences(),
    Directory? extractedMediaDirectory,
    List<AssociatedDataData>? deferredAssociatedDataCleanup,
  }) async {
    final specimenJson = _requiredMap(payload.data['specimen'], 'specimen');
    final personnelIds = await support.importPersonnel(
      RecordExchangePayload.mapList(payload.data['personnel']),
      references: payload.personnelRefs,
    );
    for (final key in const ['catalogerID', 'determinerID', 'preparatorID']) {
      support.validatePersonnelReference(
        _optionalString(specimenJson[key]),
        personnelIds,
      );
    }
    final resolvedEvent = await _resolveEvent(
      payload,
      references,
      personnelIds,
    );
    final eventId = resolvedEvent.eventId;
    final taxonomyId = await _resolveTaxonomy(payload, references);
    final coordinateId = await _importCoordinate(payload, references.siteId);

    final existingUuid = targetUuid ?? _optionalString(specimenJson['uuid']);
    final newUuid = targetUuid == null && await _specimenExists(existingUuid)
        ? const Uuid().v4()
        : (targetUuid ?? existingUuid ?? const Uuid().v4());
    if (await _specimenExists(targetUuid)) {
      await _deleteSpecimenChildren(
        targetUuid!,
        deferredAssociatedDataCleanup: deferredAssociatedDataCleanup,
      );
      await (dbAccess.update(
        dbAccess.specimen,
      )..where((row) => row.uuid.equals(targetUuid))).write(
        _specimenCompanion(
          specimenJson,
          targetUuid,
          eventId,
          taxonomyId,
          coordinateId,
        ),
      );
    } else {
      await dbAccess
          .into(dbAccess.specimen)
          .insert(
            _specimenCompanion(
              specimenJson,
              newUuid,
              eventId,
              taxonomyId,
              coordinateId,
            ).copyWith(projectUuid: db.Value(currentProjectUuid)),
          );
    }

    await _importAttributes(payload, newUuid);
    final partIds = await _importParts(payload, newUuid, personnelIds);
    final symbiontIds = await _importSymbionts(
      payload,
      newUuid,
      personnelIds,
      specimenTaxonomyId: taxonomyId,
      sourceSpecimenTaxonomyId: specimenJson['sourceSpeciesID'] as int?,
    );
    await _importIndividuals(payload, newUuid, partIds, symbiontIds);
    await _importPreparationHistory(payload, newUuid);
    await _importAssociatedData(payload, newUuid);
    await RecordExchangeCustomFields(ref: ref).import(
      payload.data['customFields'],
      specimenUuid: newUuid,
      specimenPartIds: partIds,
      symbiontIds: symbiontIds,
    );
    if (payload.hasMedia) {
      await _importMedia(payload, newUuid, extractedMediaDirectory);
    }

    invalidateEffectiveControlledVocabularies(ref);

    return RecordExchangeResult(
      recordUuid: newUuid,
      createdEventId: resolvedEvent.createdEventId,
      createdSiteId: resolvedEvent.createdSiteId,
    );
  }

  Future<Map<String, dynamic>> _exportAttributes(String uuid) async {
    final mammal = await (dbAccess.select(
      dbAccess.mammalAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).getSingleOrNull();
    final bird = await (dbAccess.select(
      dbAccess.birdAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).getSingleOrNull();
    final herp = await (dbAccess.select(
      dbAccess.herpAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).getSingleOrNull();
    final invertebrate = await (dbAccess.select(
      dbAccess.invertebrateAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).getSingleOrNull();
    final fossil = await (dbAccess.select(
      dbAccess.fossilAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).getSingleOrNull();
    final fish = await (dbAccess.select(
      dbAccess.fishAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).getSingleOrNull();
    return {
      'mammal': mammal?.toJson(),
      'avian': bird?.toJson(),
      'herp': herp?.toJson(),
      'invertebrate': invertebrate?.toJson(),
      'fish': fish?.toJson(),
      'fossil': fossil?.toJson(),
    };
  }

  Future<List<Map<String, dynamic>>> _exportCoordinate(
    int? coordinateId,
  ) async {
    if (coordinateId == null) return const [];
    final coordinate = await (dbAccess.select(
      dbAccess.coordinate,
    )..where((row) => row.id.equals(coordinateId))).getSingleOrNull();
    return coordinate == null
        ? const []
        : [
            RecordExchangeDatabase.without(coordinate.toJson(), {
              'id',
              'siteID',
            }),
          ];
  }

  Future<Map<String, dynamic>?> _exportTaxonomy(int? taxonomyId) async {
    if (taxonomyId == null) return null;
    final taxonomy = await (dbAccess.select(
      dbAccess.taxonomy,
    )..where((row) => row.id.equals(taxonomyId))).getSingleOrNull();
    return taxonomy == null
        ? null
        : RecordExchangeDatabase.without(taxonomy.toJson(), {'id', 'mediaId'});
  }

  Future<Map<String, dynamic>?> _exportEvent(int? eventId) async {
    if (eventId == null) return null;
    try {
      final payload = await RecordExchangeSiteEvent(
        ref: ref,
      ).exportEvent(eventId);
      return payload.data;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _exportSymbiontTaxonomy(
    List<SymbiontData> symbionts,
  ) async {
    final ids = symbionts
        .map((symbiont) => symbiont.speciesID)
        .whereType<int>()
        .toSet();
    final result = <Map<String, dynamic>>[];
    for (final id in ids) {
      final taxon = await (dbAccess.select(
        dbAccess.taxonomy,
      )..where((row) => row.id.equals(id))).getSingleOrNull();
      if (taxon != null) {
        result.add({
          'sourceId': id,
          'taxonomy': RecordExchangeDatabase.without(taxon.toJson(), {
            'id',
            'mediaId',
          }),
        });
      }
    }
    return result;
  }

  Future<void> _addPersonnel(
    Map<String, Map<String, dynamic>> target,
    String? uuid,
  ) async {
    if (uuid == null) return;
    final person = await support.getPersonnel(uuid);
    if (person != null) target[uuid] = support.portablePersonnel(person);
  }

  Future<List<Map<String, dynamic>>> _exportMedia(
    String specimenUuid,
    List<RecordExchangeMediaFile> files,
  ) async {
    final links = await SpecimenQuery(dbAccess).getSpecimenMedia(specimenUuid);
    final result = <Map<String, dynamic>>[];
    for (final link in links) {
      final mediaId = link.mediaId;
      if (mediaId == null) continue;
      final media = await MediaDbQuery(dbAccess).getMedia(mediaId);
      if (media.fileName == null || media.category == null) {
        throw FormatException('Media $mediaId has no file name or category.');
      }
      final source = await MediaFinder(ref: ref).getPathForMedia(
        media.fileName!,
        matchMediaCategoryString(media.category!),
      );
      if (!source.existsSync()) {
        throw FormatException('Media file is missing: ${media.fileName}');
      }
      final archivePath = path.posix.join(
        'media',
        '$mediaId-${path.basename(media.fileName!)}',
      );
      files.add(
        RecordExchangeMediaFile(
          sourcePath: source.path,
          archivePath: archivePath,
        ),
      );
      result.add({
        'media': RecordExchangeDatabase.without(media.toJson(), {
          'primaryId',
          'projectUuid',
        }),
        'sourceMediaId': mediaId,
        'archivePath': archivePath,
      });
    }
    return result;
  }

  Future<bool> _specimenExists(String? uuid) async {
    if (uuid == null) return false;
    return (await (dbAccess.select(
          dbAccess.specimen,
        )..where((row) => row.uuid.equals(uuid))).getSingleOrNull()) !=
        null;
  }

  Future<({int? eventId, int? createdEventId, int? createdSiteId})>
  _resolveEvent(
    RecordExchangePayload payload,
    SpecimenImportReferences references,
    Map<String, String> personnelIds,
  ) async {
    final event = payload.data['event'];
    if (event == null) {
      return (
        eventId: references.eventId,
        createdEventId: null,
        createdSiteId: null,
      );
    }
    if (references.eventId != null && !references.createEmbeddedEvent) {
      return (
        eventId: references.eventId,
        createdEventId: null,
        createdSiteId: null,
      );
    }
    if (!references.createEmbeddedEvent) {
      throw const FormatException('Select or create the specimen event.');
    }
    final eventData = Map<String, dynamic>.from(event as Map);
    final eventPayload = RecordExchangePayload(
      type: RecordExchangeType.event,
      data: eventData,
    );
    final result = await RecordExchangeSiteEvent(ref: ref).importEvent(
      eventPayload,
      linkedSiteId: references.siteId,
      createEmbeddedSite: references.createEmbeddedSite,
    );
    return (
      eventId: result.recordId,
      createdEventId: result.recordId,
      createdSiteId: result.createdSiteId,
    );
  }

  Future<int?> _resolveTaxonomy(
    RecordExchangePayload payload,
    SpecimenImportReferences references,
  ) async {
    final taxonomy = payload.data['taxonomy'];
    if (taxonomy == null) return references.taxonomyId;
    if (references.taxonomyId != null && !references.createEmbeddedTaxonomy) {
      return references.taxonomyId;
    }
    if (!references.createEmbeddedTaxonomy) {
      throw const FormatException('Select or create the specimen taxonomy.');
    }
    final json = RecordExchangeDatabase.without(
      Map<String, dynamic>.from(taxonomy as Map),
      {'id', 'mediaId'},
    );
    final taxon = TaxonomyData.fromJson({...json, 'id': 0});
    return dbAccess
        .into(dbAccess.taxonomy)
        .insert(
          TaxonomyCompanion.insert(
            taxonClass: db.Value(taxon.taxonClass),
            taxonOrder: db.Value(taxon.taxonOrder),
            taxonFamily: db.Value(taxon.taxonFamily),
            genus: db.Value(taxon.genus),
            specificEpithet: db.Value(taxon.specificEpithet),
            authors: db.Value(taxon.authors),
            commonName: db.Value(taxon.commonName),
            notes: db.Value(taxon.notes),
            citesStatus: db.Value(taxon.citesStatus),
            redListCategory: db.Value(taxon.redListCategory),
            countryStatus: db.Value(taxon.countryStatus),
            sortingOrder: db.Value(taxon.sortingOrder),
          ),
        );
  }

  Future<int?> _importCoordinate(
    RecordExchangePayload payload,
    int? siteId,
  ) async {
    final coordinates = RecordExchangePayload.mapList(
      payload.data['coordinates'],
    );
    if (coordinates.isEmpty) return null;
    return dbAccess
        .into(dbAccess.coordinate)
        .insert(support.coordinateCompanion(coordinates.first, siteId));
  }

  SpecimenCompanion _specimenCompanion(
    Map<String, dynamic> json,
    String uuid,
    int? eventId,
    int? taxonomyId,
    int? coordinateId,
  ) {
    final source = SpecimenData.fromJson({
      ...json,
      'condition': canonicalizeCondition(json['condition'] as String?),
      'taxonGroup': canonicalizeTaxonGroup(json['taxonGroup'] as String?),
      'uuid': uuid,
      'projectUuid': currentProjectUuid,
      'speciesID': taxonomyId,
      'collEventID': eventId,
      'coordinateID': coordinateId,
      'collPersonnelID': null,
    });
    return source.toCompanion(false);
  }

  Future<void> _deleteSpecimenChildren(
    String uuid, {
    List<AssociatedDataData>? deferredAssociatedDataCleanup,
  }) async {
    await SpecimenPartQuery(dbAccess).deleteAllSpecimenParts(uuid);
    await dbAccess.customStatement(
      'DELETE FROM symbiontIndividual WHERE symbiontID IN '
      '(SELECT id FROM symbiont WHERE specimenUuid = ?)',
      [uuid],
    );
    await (dbAccess.delete(
      dbAccess.symbiont,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await (dbAccess.delete(
      dbAccess.symbiontDetection,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    final orphaned = await AssociatedDataServices(ref: ref).detachAllFromTarget(
      AssociatedDataTarget.specimen(uuid),
      cleanupFiles: false,
    );
    deferredAssociatedDataCleanup?.addAll(orphaned);
    await SpecimenQuery(dbAccess).deleteAllSpecimenMedias(uuid);
    await (dbAccess.delete(
      dbAccess.mammalAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await (dbAccess.delete(
      dbAccess.birdAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await (dbAccess.delete(
      dbAccess.herpAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await (dbAccess.delete(
      dbAccess.invertebrateAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await (dbAccess.delete(
      dbAccess.fossilAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await (dbAccess.delete(
      dbAccess.fishAttribute,
    )..where((row) => row.specimenUuid.equals(uuid))).go();
    await SpecimenIndividualQuery(dbAccess).deleteIndividuals(uuid);
    await PreparationHistoryQuery(dbAccess).deleteBySpecimenUuid(uuid);
  }

  Future<void> _importAttributes(
    RecordExchangePayload payload,
    String uuid,
  ) async {
    final attributes = Map<String, dynamic>.from(
      (payload.data['measurements'] as Map?)?.cast<String, dynamic>() ??
          const {},
    );
    final mammal = attributes['mammal'];
    if (mammal is Map) {
      final mammalJson = Map<String, dynamic>.from(mammal);
      mammalJson['lifeStage'] ??= _legacyLifeStage(
        mammalJson.remove('age'),
        const ['Adult', 'Subadult', 'Juvenile', 'Unknown'],
      );
      if (mammalJson['weight'] != null && mammalJson['weightUnit'] == null) {
        mammalJson['weightUnit'] = 'g';
      }
      await dbAccess
          .into(dbAccess.mammalAttribute)
          .insert(
            MammalAttributeData.fromJson({
              ...mammalJson,
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
    final bird = attributes['avian'];
    if (bird is Map) {
      final birdJson = Map<String, dynamic>.from(bird);
      birdJson['toeColor'] ??= birdJson['footColor'];
      birdJson['toeHex'] ??= birdJson['footHex'];
      birdJson.remove('footColor');
      birdJson.remove('footHex');
      if (birdJson['weight'] != null && birdJson['weightUnit'] == null) {
        birdJson['weightUnit'] = 'g';
      }
      await dbAccess
          .into(dbAccess.birdAttribute)
          .insert(
            BirdAttributeData.fromJson({
              ...birdJson,
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
    final herp = attributes['herp'];
    if (herp is Map) {
      final herpJson = Map<String, dynamic>.from(herp);
      herpJson['lifeStage'] ??= _legacyLifeStage(herpJson.remove('age'), const [
        'Adult',
        'Juvenile',
        'Neonate',
        'Metamorph',
        'Unknown',
      ]);
      if (herpJson['weight'] != null && herpJson['weightUnit'] == null) {
        herpJson['weightUnit'] = 'g';
      }
      await dbAccess
          .into(dbAccess.herpAttribute)
          .insert(
            HerpAttributeData.fromJson({
              ...herpJson,
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
    // 'arthropod' is the pre-v6 key for the same collection.
    final invertebrate = attributes['invertebrate'] ?? attributes['arthropod'];
    if (invertebrate is Map) {
      await dbAccess
          .into(dbAccess.invertebrateAttribute)
          .insert(
            InvertebrateAttributeData.fromJson({
              ...Map<String, dynamic>.from(invertebrate),
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
    final fish = attributes['fish'];
    if (fish is Map) {
      final fishJson = Map<String, dynamic>.from(fish);
      if (fishJson['weight'] != null && fishJson['weightUnit'] == null) {
        fishJson['weightUnit'] = 'g';
      }
      await dbAccess
          .into(dbAccess.fishAttribute)
          .insert(
            FishAttributeData.fromJson({
              ...fishJson,
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
    final fossil = attributes['fossil'];
    if (fossil is Map) {
      await dbAccess
          .into(dbAccess.fossilAttribute)
          .insert(
            FossilAttributeData.fromJson({
              ...Map<String, dynamic>.from(fossil),
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
  }

  String? _legacyLifeStage(Object? value, List<String> labels) {
    final index = value is num ? value.toInt() : int.tryParse('$value');
    if (index == null || index < 0 || index >= labels.length) return null;
    return labels[index];
  }

  Future<Map<int, int>> _importParts(
    RecordExchangePayload payload,
    String uuid,
    Map<String, String> personnelIds,
  ) async {
    final idMap = <int, int>{};
    for (final json in RecordExchangePayload.mapList(payload.data['parts'])) {
      final personnelId = RecordExchangeDatabase.optionalString(
        json['personnelId'],
      );
      support.validatePersonnelReference(personnelId, personnelIds);
      final id = await dbAccess
          .into(dbAccess.specimenPart)
          .insert(
            SpecimenPartData.fromJson({
              ...json,
              'id': null,
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
      final sourceId = json['sourcePartId'] as int?;
      if (sourceId != null) idMap[sourceId] = id;
    }
    return idMap;
  }

  /// Imports the dated preparation steps. Payloads from before v27 have none.
  Future<void> _importPreparationHistory(
    RecordExchangePayload payload,
    String uuid,
  ) async {
    for (final json in RecordExchangePayload.mapList(
      payload.data['preparationHistory'],
    )) {
      await PreparationHistoryQuery(dbAccess).insertEntry(
        PreparationHistoryCompanion.insert(
          specimenUuid: uuid,
          preparationDate: db.Value(
            RecordExchangeDatabase.optionalString(json['preparationDate']),
          ),
          preparationMethod: db.Value(
            RecordExchangeDatabase.optionalString(json['preparationMethod']),
          ),
          preparationNotes: db.Value(
            RecordExchangeDatabase.optionalString(json['preparationNotes']),
          ),
        ),
      );
    }
  }

  /// Imports lot individuals and relinks them to the imported parts and
  /// symbionts.
  Future<void> _importIndividuals(
    RecordExchangePayload payload,
    String uuid,
    Map<int, int> partIds,
    Map<int, int> symbiontIds,
  ) async {
    final individualIds = <int, int>{};
    for (final json in RecordExchangePayload.mapList(
      payload.data['individuals'],
    )) {
      final id = await dbAccess
          .into(dbAccess.specimenIndividual)
          .insert(
            SpecimenIndividualData.fromJson({
              ...json,
              'id': 0,
              'specimenUuid': uuid,
            }).toCompanion(true).copyWith(id: const db.Value.absent()),
          );
      final sourceId = json['sourceIndividualId'] as int?;
      if (sourceId != null) individualIds[sourceId] = id;
    }
    for (final json in RecordExchangePayload.mapList(
      payload.data['partIndividuals'],
    )) {
      final partId = partIds[json['sourcePartId'] as int?];
      final individualId = individualIds[json['sourceIndividualId'] as int?];
      if (partId == null || individualId == null) continue;
      await dbAccess
          .into(dbAccess.specimenPartIndividual)
          .insert(
            SpecimenPartIndividualCompanion(
              partID: db.Value(partId),
              individualID: db.Value(individualId),
            ),
          );
    }
    for (final json in RecordExchangePayload.mapList(
      payload.data['symbiontIndividuals'],
    )) {
      final symbiontId = symbiontIds[json['sourceSymbiontId'] as int?];
      final individualId = individualIds[json['sourceIndividualId'] as int?];
      if (symbiontId == null || individualId == null) continue;
      await dbAccess
          .into(dbAccess.symbiontIndividual)
          .insert(
            SymbiontIndividualCompanion(
              symbiontID: db.Value(symbiontId),
              individualID: db.Value(individualId),
            ),
          );
    }
  }

  Future<Map<int, int>> _importSymbionts(
    RecordExchangePayload payload,
    String uuid,
    Map<String, String> personnelIds, {
    required int? specimenTaxonomyId,
    required int? sourceSpecimenTaxonomyId,
  }) async {
    final taxonomyMap = <int, int?>{};
    if (sourceSpecimenTaxonomyId != null) {
      taxonomyMap[sourceSpecimenTaxonomyId] = specimenTaxonomyId;
    }
    for (final entry in RecordExchangePayload.mapList(
      payload.data['symbiontTaxonomy'],
    )) {
      final sourceId = entry['sourceId'] as int?;
      final rawTaxonomy = entry['taxonomy'];
      if (sourceId == null || rawTaxonomy is! Map) continue;
      if (taxonomyMap.containsKey(sourceId)) continue;
      final taxon = TaxonomyData.fromJson({
        ...Map<String, dynamic>.from(rawTaxonomy),
        'id': 0,
        'mediaId': null,
      });
      taxonomyMap[sourceId] = await dbAccess
          .into(dbAccess.taxonomy)
          .insert(taxon.toCompanion(true));
    }
    final detection = payload.data['symbiontDetection'];
    if (detection is Map) {
      await dbAccess
          .into(dbAccess.symbiontDetection)
          .insert(
            SymbiontDetectionData.fromJson({
              ...Map<String, dynamic>.from(detection),
              'specimenUuid': uuid,
            }).toCompanion(true),
          );
    }
    final idMap = <int, int>{};
    for (final json in RecordExchangePayload.mapList(
      payload.data['symbionts'],
    )) {
      // Payloads written before v25 carry the determiner as identifierID.
      final determinerId = RecordExchangeDatabase.optionalString(
        json['determinerID'] ?? json['identifierID'],
      );
      final collectorId = RecordExchangeDatabase.optionalString(
        json['collectorID'],
      );
      support.validatePersonnelReference(determinerId, personnelIds);
      support.validatePersonnelReference(collectorId, personnelIds);
      final sourceTaxonomyId = json['speciesID'] as int?;
      final sourceUuid = json['symbiontUuid'] as String?;
      final uuidExists = sourceUuid == null
          ? false
          : (await (dbAccess.select(dbAccess.symbiont)
                      ..where((row) => row.symbiontUuid.equals(sourceUuid)))
                    .getSingleOrNull()) !=
                null;
      final symbiont = SymbiontData.fromJson({
        ...json,
        'id': null,
        'specimenUuid': uuid,
        'speciesID': taxonomyMap[sourceTaxonomyId],
        'determinerID': determinerId,
        'collectorID': collectorId,
        'symbiontUuid': sourceUuid == null || uuidExists
            ? const Uuid().v4()
            : sourceUuid,
      });
      final id = await dbAccess
          .into(dbAccess.symbiont)
          .insert(symbiont.toCompanion(true));
      final sourceId = json['sourceSymbiontId'] as int?;
      if (sourceId != null) idMap[sourceId] = id;
    }
    return idMap;
  }

  Future<void> _importAssociatedData(
    RecordExchangePayload payload,
    String uuid,
  ) async {
    for (final json in RecordExchangePayload.mapList(
      payload.data['associatedData'],
    )) {
      await AssociatedDataQuery(dbAccess).createSpecimenDataAssociation(
        uuid,
        AssociatedDataData.fromJson(
          support.associatedDataJson(json),
        ).toCompanion(true),
      );
    }
  }

  Future<void> _importMedia(
    RecordExchangePayload payload,
    String uuid,
    Directory? extractedMediaDirectory,
  ) async {
    if (extractedMediaDirectory == null) {
      throw const FormatException('Media archive contents are missing.');
    }
    for (final entry in RecordExchangePayload.mapList(payload.data['media'])) {
      final mediaJson = _requiredMap(entry['media'], 'media');
      final archivePath = RecordExchangeDatabase.optionalString(
        entry['archivePath'],
      );
      final normalizedPath = archivePath == null
          ? null
          : path.posix.normalize(archivePath);
      if (archivePath == null ||
          path.posix.isAbsolute(archivePath) ||
          normalizedPath != archivePath ||
          !archivePath.startsWith('media/')) {
        throw const FormatException('Media archive path is invalid.');
      }
      final source = File(
        path.joinAll([
          extractedMediaDirectory.path,
          ...path.posix.split(archivePath),
        ]),
      );
      if (!source.existsSync()) {
        throw FormatException('Media archive file is missing: $archivePath');
      }
      final media = MediaData.fromJson({
        ...mediaJson,
        'primaryId': 0,
        'projectUuid': currentProjectUuid,
      });
      final category = media.category == null
          ? MediaCategory.specimen
          : matchMediaCategoryString(media.category!);
      final target = await MediaFinder(ref: ref).getPathForMedia(
        _uniqueMediaName(media.fileName ?? path.basename(archivePath)),
        category,
      );
      await target.parent.create(recursive: true);
      await source.copy(target.path);
      final mediaId = await dbAccess
          .into(dbAccess.media)
          .insert(
            MediaCompanion.insert(
              projectUuid: db.Value(currentProjectUuid),
              secondaryId: db.Value(media.secondaryId),
              category: db.Value(media.category),
              tag: db.Value(media.tag),
              taken: db.Value(media.taken),
              camera: db.Value(media.camera),
              lenses: db.Value(media.lenses),
              additionalExif: db.Value(media.additionalExif),
              personnelId: db.Value(media.personnelId),
              fileName: db.Value(path.basename(target.path)),
              uri: db.Value(media.uri),
              caption: db.Value(media.caption),
            ),
          );
      await dbAccess
          .into(dbAccess.specimenMedia)
          .insert(
            SpecimenMediaCompanion(
              specimenUuid: db.Value(uuid),
              mediaId: db.Value(mediaId),
            ),
          );
    }
  }

  String _uniqueMediaName(String name) {
    final base = path
        .basename(name)
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return 'imported-${DateTime.now().microsecondsSinceEpoch}-$base';
  }

  static Map<String, dynamic> _requiredMap(dynamic value, String name) {
    if (value is! Map) throw FormatException('NAHPU $name data is invalid.');
    return Map<String, dynamic>.from(value);
  }

  static String? _optionalString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    throw const FormatException('NAHPU record contains an invalid text value.');
  }
}
