import 'package:drift/drift.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/database/like_pattern.dart';
import 'package:nahpu/services/database/record_sort_terms.dart';
import 'package:nahpu/services/types/record_sort.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/services/types/associated_data.dart';
import 'package:nahpu/services/common/utility_services.dart';

part 'specimen_queries.g.dart';

@DriftAccessor(include: {'tables.drift'})
class SpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  SpecimenQuery(super.db);

  // Specimen General table
  Future<int> createSpecimen(SpecimenCompanion form) =>
      into(specimen).insert(form);

  /// Returns specimens in [sort] order. The default keeps insertion order, so
  /// new records are the final form page.
  ///
  /// [fieldIdMode] picks which column [RecordSortField.fieldId] reads —
  /// coalescing the two would silently interleave two numbering schemes.
  Future<List<SpecimenData>> getAllSpecimens(
    String projectUuid, {
    RecordSort sort = RecordSort.defaultSort,
    FieldIdMode fieldIdMode = FieldIdMode.personnel,
  }) async {
    if (sort.isDefault) {
      return (select(specimen)
            ..where((t) => t.projectUuid.equals(projectUuid))
            ..orderBy([(row) => OrderingTerm.asc(row.rowId)]))
          .get();
    }
    final cataloger = alias(personnel, 'cataloger');
    final query =
        select(specimen).join([
            leftOuterJoin(
              cataloger,
              specimen.catalogerID.equalsExp(cataloger.uuid),
            ),
            leftOuterJoin(taxonomy, specimen.speciesID.equalsExp(taxonomy.id)),
          ])
          ..where(specimen.projectUuid.equals(projectUuid))
          ..orderBy(_orderingTerms(sort, cataloger.name, fieldIdMode));
    final rows = await query.get();
    return rows.map((row) => row.readTable(specimen)).toList(growable: false);
  }

  List<OrderingTerm> _orderingTerms(
    RecordSort sort,
    Expression<String> catalogerName,
    FieldIdMode fieldIdMode,
  ) {
    final direction = sort.direction;
    return [
      ...switch (sort.field) {
        RecordSortField.fieldId => valueSortTerms(
          fieldIdMode == FieldIdMode.project
              ? specimen.projectFieldNumber
              : specimen.fieldNumber,
          direction,
        ),
        RecordSortField.cataloger => textSortTerms(catalogerName, direction),
        RecordSortField.species => [
          ...textSortTerms(taxonomy.genus, direction),
          ...textSortTerms(taxonomy.specificEpithet, direction),
          ...textSortTerms(taxonomy.subspecificEpithet, direction),
        ],
        // Insertion order, and any field this viewer does not offer.
        _ => [
          OrderingTerm(
            expression: specimen.rowId,
            mode: orderingModeFor(direction),
          ),
        ],
      },
      // Ties must break the same way on every refetch (see record_sort_terms).
      OrderingTerm.asc(specimen.rowId),
    ];
  }

  Future<List<SpecimenData>> searchSpecimens(
    SpecimenSearchCriteria criteria, {
    required int limit,
    required int offset,
  }) async {
    final cataloger = alias(personnel, 'cataloger');
    final preparator = alias(personnel, 'preparator');
    final query =
        select(specimen).join([
            leftOuterJoin(
              cataloger,
              specimen.catalogerID.equalsExp(cataloger.uuid),
            ),
            leftOuterJoin(
              preparator,
              specimen.preparatorID.equalsExp(preparator.uuid),
            ),
            leftOuterJoin(taxonomy, specimen.speciesID.equalsExp(taxonomy.id)),
          ])
          ..where(_searchPredicate(criteria, cataloger, preparator))
          ..orderBy([OrderingTerm.asc(specimen.fieldNumber)])
          ..limit(limit, offset: offset);

    final rows = await query.get();
    return rows.map((row) => row.readTable(specimen)).toList(growable: false);
  }

  Future<int> countSpecimens(SpecimenSearchCriteria criteria) async {
    final cataloger = alias(personnel, 'cataloger');
    final preparator = alias(personnel, 'preparator');
    final count = specimen.uuid.count();
    final query =
        selectOnly(specimen).join([
            leftOuterJoin(
              cataloger,
              specimen.catalogerID.equalsExp(cataloger.uuid),
            ),
            leftOuterJoin(
              preparator,
              specimen.preparatorID.equalsExp(preparator.uuid),
            ),
            leftOuterJoin(taxonomy, specimen.speciesID.equalsExp(taxonomy.id)),
          ])
          ..addColumns([count])
          ..where(_searchPredicate(criteria, cataloger, preparator));

    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  Future<List<SpecimenData>> getSpecimenPerEvent(int eventID) {
    return (select(
      specimen,
    )..where((t) => t.collEventID.equals(eventID))).get();
  }

  Future<List<String>> getColumnNames() async {
    List<String> columnNames = db.specimen.$columns
        .map((e) => e.$name)
        .toList();
    return columnNames;
  }

  Future<List<String>> getAllSpecimenUuids(String projectUuid) {
    return (select(specimen, distinct: true)
          ..where((t) => t.projectUuid.equals(projectUuid)))
        .map((e) => e.uuid)
        .get();
  }

  Future<SpecimenData> getSpecimenByUuid(String uuid) async {
    return await (select(
      specimen,
    )..where((t) => t.uuid.equals(uuid))).getSingle();
  }

  Future<List<String>> getUniqueTaxonGroup(String projectUuid) async {
    final specimenData =
        await (select(specimen, distinct: true)
              ..where((t) => t.projectUuid.equals(projectUuid))
              ..where((tbl) => tbl.taxonGroup.isNotNull()))
            .get();
    return getDistinctList(specimenData.map((e) => e.taxonGroup).toList());
  }

  Future<List<String>> getDistinctConditions() async {
    final query = selectOnly(specimen)
      ..addColumns([specimen.condition])
      ..where(specimen.condition.isNotNull())
      ..groupBy([specimen.condition]);
    final result = await query.get();
    return result
        .map((row) => row.read(specimen.condition)!)
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<String>> getDistinctIdMethods() async {
    final query = selectOnly(specimen, distinct: true)
      ..addColumns([specimen.iDMethod])
      ..where(specimen.iDMethod.isNotNull());
    return (await query.get())
        .map((row) => row.read(specimen.iDMethod))
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .toList(growable: false);
  }

  Future<List<String>> getDistinctLifeStages() async {
    final values = await Future.wait([
      (selectOnly(mammalAttribute, distinct: true)
            ..addColumns([mammalAttribute.lifeStage])
            ..where(mammalAttribute.lifeStage.isNotNull()))
          .map((row) => row.read(mammalAttribute.lifeStage))
          .get(),
      (selectOnly(birdAttribute, distinct: true)
            ..addColumns([birdAttribute.lifeStage])
            ..where(birdAttribute.lifeStage.isNotNull()))
          .map((row) => row.read(birdAttribute.lifeStage))
          .get(),
      (selectOnly(herpAttribute, distinct: true)
            ..addColumns([herpAttribute.lifeStage])
            ..where(herpAttribute.lifeStage.isNotNull()))
          .map((row) => row.read(herpAttribute.lifeStage))
          .get(),
      (selectOnly(invertebrateAttribute, distinct: true)
            ..addColumns([invertebrateAttribute.lifeStage])
            ..where(invertebrateAttribute.lifeStage.isNotNull()))
          .map((row) => row.read(invertebrateAttribute.lifeStage))
          .get(),
      (selectOnly(fishAttribute, distinct: true)
            ..addColumns([fishAttribute.lifeStage])
            ..where(fishAttribute.lifeStage.isNotNull()))
          .map((row) => row.read(fishAttribute.lifeStage))
          .get(),
      (selectOnly(specimenIndividual, distinct: true)
            ..addColumns([specimenIndividual.lifeStage])
            ..where(specimenIndividual.lifeStage.isNotNull()))
          .map((row) => row.read(specimenIndividual.lifeStage))
          .get(),
    ]);
    return values
        .expand((entries) => entries)
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .toSet()
        .toList(growable: false);
  }

  Future<Set<int>> getDistinctSexCodes() async {
    final codes = <int>{};
    final mammalQuery = selectOnly(mammalAttribute, distinct: true)
      ..addColumns([mammalAttribute.sex])
      ..where(mammalAttribute.sex.isNotNull());
    final birdQuery = selectOnly(birdAttribute, distinct: true)
      ..addColumns([birdAttribute.sex])
      ..where(birdAttribute.sex.isNotNull());
    final herpQuery = selectOnly(herpAttribute, distinct: true)
      ..addColumns([herpAttribute.sex])
      ..where(herpAttribute.sex.isNotNull());
    final invertebrateQuery = selectOnly(invertebrateAttribute, distinct: true)
      ..addColumns([invertebrateAttribute.sex])
      ..where(invertebrateAttribute.sex.isNotNull());
    final fishQuery = selectOnly(fishAttribute, distinct: true)
      ..addColumns([fishAttribute.sex])
      ..where(fishAttribute.sex.isNotNull());
    final individualQuery = selectOnly(specimenIndividual, distinct: true)
      ..addColumns([specimenIndividual.sex])
      ..where(specimenIndividual.sex.isNotNull());

    final results = await Future.wait([
      mammalQuery.map((row) => row.read(mammalAttribute.sex)).get(),
      birdQuery.map((row) => row.read(birdAttribute.sex)).get(),
      herpQuery.map((row) => row.read(herpAttribute.sex)).get(),
      invertebrateQuery.map((row) => row.read(invertebrateAttribute.sex)).get(),
      fishQuery.map((row) => row.read(fishAttribute.sex)).get(),
      individualQuery.map((row) => row.read(specimenIndividual.sex)).get(),
    ]);
    codes.addAll(results.expand((values) => values).whereType<int>());
    return codes;
  }

  Future<List<SpecimenData>> getAllAvianSpecimens(String projectUuid) {
    return (select(specimen)
          ..where((t) => t.projectUuid.equals(projectUuid))
          ..where((t) => t.taxonGroup.equals('Avians')))
        .get();
  }

  /// Whether any mammal in scope has bat fields shown or a bat measurement
  /// recorded, so exports know to include the bat columns.
  ///
  /// Scope is [projectUuid], or else the [projectUuids], or else every
  /// project.
  Future<bool> hasBatMeasurements({
    String? projectUuid,
    Set<String> projectUuids = const {},
  }) async {
    final scope = projectUuid != null ? {projectUuid} : projectUuids;
    final placeholders = List.filled(scope.length, '?').join(', ');
    final row = await customSelect(
      '''
        SELECT EXISTS (
          SELECT 1 FROM mammalAttribute ma
          JOIN specimen s ON s.uuid = ma.specimenUuid
          WHERE ${scope.isEmpty ? '1' : 's.projectUuid IN ($placeholders)'}
            AND (ma.showBatFields = 1
              OR ma.forearm IS NOT NULL
              OR ma.tibia IS NOT NULL
              OR ma.echolocation IS NOT NULL
              OR ma.frequencyMax IS NOT NULL
              OR ma.frequencyMin IS NOT NULL
              OR ma.frequencyAtMaxEnergy IS NOT NULL
              OR ma.duration IS NOT NULL)
        ) AS has_bat
      ''',
      variables: [for (final uuid in scope) Variable(uuid)],
      readsFrom: {specimen, mammalAttribute},
    ).getSingle();
    return row.read<int>('has_bat') == 1;
  }

  Future<List<int?>> getAllSpecies(String uuid) {
    return (select(
      specimen,
    )..where((t) => t.projectUuid.equals(uuid))).map((e) => e.speciesID).get();
  }

  Future<int?> getSpeciesByUuid(String uuid) async {
    SpecimenData? specimenData = await (select(
      specimen,
    )..where((t) => t.uuid.equals(uuid))).getSingle();

    return specimenData.speciesID;
  }

  Future<SpecimenData?> getLastCatFieldNumber(
    String projectUuid,
    String specimenUuid,
    String catalogerUuid,
  ) async {
    try {
      return await (select(specimen)
            ..where((t) => t.projectUuid.equals(projectUuid))
            ..where((t) => t.uuid.equals(specimenUuid))
            ..where((t) => t.catalogerID.equals(catalogerUuid))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.fieldNumber,
                mode: OrderingMode.desc,
              ),
            ])
            ..limit(1))
          .getSingle();
    } catch (e) {
      return null;
    }
  }

  Future<void> createSpecimenMedia(
    SpecimenMediaCompanion specimenMediaCompanion,
  ) {
    return into(specimenMedia).insert(specimenMediaCompanion);
  }

  Future<List<SpecimenMediaData>> getSpecimenMedia(String specimenUuid) async {
    return await (select(
      specimenMedia,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).get();
  }

  Future<SpecimenMediaData> getSpecimenMediaByMediaId(int mediaId) async {
    return await (select(specimenMedia)
          ..where((t) => t.mediaId.equals(mediaId))
          ..limit(1))
        .getSingle();
  }

  Future<void> deleteSpecimenMedia(int mediaId) {
    return (delete(
      specimenMedia,
    )..where((t) => t.mediaId.equals(mediaId))).go();
  }

  Future<void> deleteAllSpecimenMedias(String specimenUuid) {
    return (delete(
      specimenMedia,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }

  Future<void> updateSpecimenMedia(
    String specimenUuid,
    SpecimenMediaCompanion specimenMediaCompanion,
  ) {
    return (update(specimenMedia)
          ..where((t) => t.specimenUuid.equals(specimenUuid)))
        .write(specimenMediaCompanion);
  }

  Future<void> deleteSpecimen(String uuid) {
    return (delete(specimen)..where((t) => t.uuid.equals(uuid))).go();
  }

  Future<void> deleteAllSpecimens(String projectUuid) {
    return (delete(
      specimen,
    )..where((t) => t.projectUuid.equals(projectUuid))).go();
  }

  Future<int> updateSpecimenEntry(String uuid, SpecimenCompanion entry) async {
    return await (update(
      specimen,
    )..where((t) => t.uuid.equals(uuid))).write(entry);
  }

  Expression<bool> _searchPredicate(
    SpecimenSearchCriteria criteria,
    Personnel cataloger,
    Personnel preparator,
  ) {
    Expression<bool> predicate = specimen.projectUuid.equals(
      criteria.projectUuid,
    );

    if (criteria.searchQuery.isNotEmpty) {
      final pattern = '%${criteria.searchQuery}%';
      final scientificName =
          taxonomy.genus +
          const Constant<String>(' ') +
          taxonomy.specificEpithet;
      predicate =
          predicate &
          (specimen.fieldNumber.cast<String>().like(pattern) |
              cataloger.name.like(pattern) |
              preparator.name.like(pattern) |
              scientificName.like(pattern));
    }

    if (criteria.hasCollectionDate) {
      predicate =
          predicate &
          specimen.collectionDate.isBiggerOrEqualValue(
            criteria.collectionStartDate,
          ) &
          specimen.collectionDate.isSmallerOrEqualValue(
            criteria.collectionEndDate,
          );
    }

    if (criteria.hasPrepDate) {
      predicate =
          predicate &
          specimen.prepDate.isBiggerOrEqualValue(criteria.prepStartDate) &
          specimen.prepDate.isSmallerOrEqualValue(criteria.prepEndDate);
    }

    return predicate;
  }
}

class SpecimenSearchCriteria {
  const SpecimenSearchCriteria({
    required this.projectUuid,
    this.searchQuery = '',
    this.hasCollectionDate = false,
    this.collectionStartDate = '',
    this.collectionEndDate = '',
    this.hasPrepDate = false,
    this.prepStartDate = '',
    this.prepEndDate = '',
  });

  final String projectUuid;
  final String searchQuery;
  final bool hasCollectionDate;
  final String collectionStartDate;
  final String collectionEndDate;
  final bool hasPrepDate;
  final String prepStartDate;
  final String prepEndDate;
}

class MammalSpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  MammalSpecimenQuery(super.db);

  Future<int> createMammalAttributes(MammalAttributeCompanion form) =>
      into(mammalAttribute).insert(form);

  /// Writes [form] to the specimen's attribute row, creating the row when
  /// it is missing so the edit is not lost.
  Future<void> updateMammalAttributes(
    String specimenUuid,
    MammalAttributeCompanion form,
  ) async {
    final updated = await (update(
      mammalAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).write(form);
    if (updated == 0) {
      await into(
        mammalAttribute,
      ).insert(form.copyWith(specimenUuid: Value(specimenUuid)));
    }
  }

  /// The specimen's attribute row, or an empty one when the row is missing,
  /// so screens and exports show blanks instead of failing.
  Future<MammalAttributeData> getMammalAttributeByUuid(
    String specimenUuid,
  ) async {
    final row =
        await (select(mammalAttribute)
              ..where((t) => t.specimenUuid.equals(specimenUuid))
              ..limit(1))
            .getSingleOrNull();
    return row ?? MammalAttributeData(specimenUuid: specimenUuid);
  }

  Future<List<MammalAttributeData>> getMammalAttributesBySpecimenUuids(
    List<String> specimenUuids,
  ) {
    if (specimenUuids.isEmpty) return Future.value([]);

    return (select(
      mammalAttribute,
    )..where((t) => t.specimenUuid.isIn(specimenUuids))).get();
  }

  Future<void> deleteMammalAttributes(String specimenUuid) {
    return (delete(
      mammalAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }
}

class BirdSpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  BirdSpecimenQuery(super.db);

  Future<int> createBirdAttributes(BirdAttributeCompanion form) =>
      into(birdAttribute).insert(form);

  /// Writes [entry] to the specimen's attribute row, creating the row when
  /// it is missing so the edit is not lost.
  Future<void> updateBirdAttributes(
    String specimenUuid,
    BirdAttributeCompanion entry,
  ) async {
    final updated = await (update(
      birdAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).write(entry);
    if (updated == 0) {
      await into(
        birdAttribute,
      ).insert(entry.copyWith(specimenUuid: Value(specimenUuid)));
    }
  }

  /// The specimen's attribute row, or an empty one when the row is missing,
  /// so screens and exports show blanks instead of failing.
  Future<BirdAttributeData> getBirdAttributeByUuid(String specimenUuid) async {
    final row =
        await (select(birdAttribute)
              ..where((t) => t.specimenUuid.equals(specimenUuid))
              ..limit(1))
            .getSingleOrNull();
    return row ?? BirdAttributeData(specimenUuid: specimenUuid);
  }

  Future<List<BirdAttributeData>> getBirdAttributesBySpecimenUuids(
    List<String> specimenUuids,
  ) {
    if (specimenUuids.isEmpty) return Future.value([]);

    return (select(
      birdAttribute,
    )..where((t) => t.specimenUuid.isIn(specimenUuids))).get();
  }

  Future<void> deleteBirdAttributes(String specimenUuid) {
    return (delete(
      birdAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }
}

class HerpSpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  HerpSpecimenQuery(super.db);

  Future<int> createHerpAttributes(HerpAttributeCompanion form) =>
      into(herpAttribute).insert(form);

  /// Writes [entry] to the specimen's attribute row, creating the row when
  /// it is missing so the edit is not lost.
  Future<void> updateHerpAttributes(
    String specimenUuid,
    HerpAttributeCompanion entry,
  ) async {
    final updated = await (update(
      herpAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).write(entry);
    if (updated == 0) {
      await into(
        herpAttribute,
      ).insert(entry.copyWith(specimenUuid: Value(specimenUuid)));
    }
  }

  /// The specimen's attribute row, or an empty one when the row is missing,
  /// so screens and exports show blanks instead of failing.
  Future<HerpAttributeData> getHerpAttributeByUuid(String specimenUuid) async {
    final row =
        await (select(herpAttribute)
              ..where((t) => t.specimenUuid.equals(specimenUuid))
              ..limit(1))
            .getSingleOrNull();
    return row ?? HerpAttributeData(specimenUuid: specimenUuid);
  }

  Future<List<HerpAttributeData>> getHerpAttributesBySpecimenUuids(
    List<String> specimenUuids,
  ) {
    if (specimenUuids.isEmpty) return Future.value([]);

    return (select(
      herpAttribute,
    )..where((t) => t.specimenUuid.isIn(specimenUuids))).get();
  }

  Future<void> deleteHerpAttributes(String specimenUuid) {
    return (delete(
      herpAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }
}

class InvertebrateSpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  InvertebrateSpecimenQuery(super.db);

  Future<int> createInvertebrateAttributes(
    InvertebrateAttributeCompanion form,
  ) => into(invertebrateAttribute).insert(form);

  /// Writes [entry] to the specimen's attribute row, creating the row when
  /// it is missing so the edit is not lost.
  Future<void> updateInvertebrateAttributes(
    String specimenUuid,
    InvertebrateAttributeCompanion entry,
  ) async {
    final updated = await (update(
      invertebrateAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).write(entry);
    if (updated == 0) {
      await into(
        invertebrateAttribute,
      ).insert(entry.copyWith(specimenUuid: Value(specimenUuid)));
    }
  }

  /// The specimen's attribute row, or an empty one when the row is missing,
  /// so screens and exports show blanks instead of failing.
  Future<InvertebrateAttributeData> getInvertebrateAttributeByUuid(
    String specimenUuid,
  ) async {
    final row =
        await (select(invertebrateAttribute)
              ..where((t) => t.specimenUuid.equals(specimenUuid))
              ..limit(1))
            .getSingleOrNull();
    return row ?? InvertebrateAttributeData(specimenUuid: specimenUuid);
  }

  Future<void> deleteInvertebrateAttributes(String specimenUuid) async {
    await (delete(
      invertebrateAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }
}

class FishSpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  FishSpecimenQuery(super.db);

  Future<int> createFishAttributes(FishAttributeCompanion form) =>
      into(fishAttribute).insert(form);

  /// Writes [entry] to the specimen's attribute row, creating the row when
  /// it is missing so the edit is not lost.
  Future<void> updateFishAttributes(
    String specimenUuid,
    FishAttributeCompanion entry,
  ) async {
    final updated = await (update(
      fishAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).write(entry);
    if (updated == 0) {
      await into(
        fishAttribute,
      ).insert(entry.copyWith(specimenUuid: Value(specimenUuid)));
    }
  }

  /// The specimen's attribute row, or an empty one when the row is missing,
  /// so screens and exports show blanks instead of failing.
  Future<FishAttributeData> getFishAttributeByUuid(String specimenUuid) async {
    final row =
        await (select(fishAttribute)
              ..where((t) => t.specimenUuid.equals(specimenUuid))
              ..limit(1))
            .getSingleOrNull();
    return row ?? FishAttributeData(specimenUuid: specimenUuid);
  }

  Future<FishAttributeData?> getFishAttributeOrNull(String specimenUuid) {
    return (select(
      fishAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).getSingleOrNull();
  }

  Future<void> deleteFishAttributes(String specimenUuid) async {
    await (delete(
      fishAttribute,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }
}

/// Individuals recorded within a specimen lot.
class SpecimenIndividualQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  SpecimenIndividualQuery(super.db);

  Future<int> createIndividual(SpecimenIndividualCompanion form) =>
      into(specimenIndividual).insert(form);

  Future<void> updateIndividual(int id, SpecimenIndividualCompanion entry) {
    return (update(
      specimenIndividual,
    )..where((t) => t.id.equals(id))).write(entry);
  }

  Future<SpecimenIndividualData> getIndividual(int id) {
    return (select(
      specimenIndividual,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<List<SpecimenIndividualData>> getIndividuals(String specimenUuid) {
    return (select(specimenIndividual)
          ..where((t) => t.specimenUuid.equals(specimenUuid))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Future<void> updateWeightUnit(String specimenUuid, String? weightUnit) {
    return (update(specimenIndividual)
          ..where((t) => t.specimenUuid.equals(specimenUuid)))
        .write(SpecimenIndividualCompanion(weightUnit: Value(weightUnit)));
  }

  Future<void> deleteIndividual(int id) {
    return (delete(specimenIndividual)..where((t) => t.id.equals(id))).go();
  }

  Future<void> deleteIndividuals(String specimenUuid) {
    return (delete(
      specimenIndividual,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }
}

/// Links between specimen parts and the individuals they were taken from.
class SpecimenPartIndividualQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  SpecimenPartIndividualQuery(super.db);

  /// Replaces every individual linked to [partId] with [individualIds].
  Future<void> setIndividualsForPart(int partId, Iterable<int> individualIds) {
    return transaction(() async {
      await (delete(
        specimenPartIndividual,
      )..where((t) => t.partID.equals(partId))).go();
      await batch((batch) {
        batch.insertAll(specimenPartIndividual, [
          for (final id in individualIds.toSet())
            SpecimenPartIndividualCompanion(
              partID: Value(partId),
              individualID: Value(id),
            ),
        ]);
      });
    });
  }

  Future<List<int>> getIndividualIdsForPart(int partId) {
    return (select(specimenPartIndividual)
          ..where((t) => t.partID.equals(partId)))
        .map((row) => row.individualID)
        .get();
  }

  /// Returns the individuals linked to [partId], in entry order.
  Future<List<SpecimenIndividualData>> getIndividualsForPart(int partId) {
    final query =
        select(specimenIndividual).join([
            innerJoin(
              specimenPartIndividual,
              specimenPartIndividual.individualID.equalsExp(
                specimenIndividual.id,
              ),
            ),
          ])
          ..where(specimenPartIndividual.partID.equals(partId))
          ..orderBy([OrderingTerm.asc(specimenIndividual.id)]);
    return query.map((row) => row.readTable(specimenIndividual)).get();
  }

  Future<List<int>> getPartIdsForIndividual(int individualId) {
    return (select(specimenPartIndividual)
          ..where((t) => t.individualID.equals(individualId)))
        .map((row) => row.partID)
        .get();
  }

  /// Returns every link for parts belonging to [specimenUuid].
  Future<List<SpecimenPartIndividualData>> getLinksForSpecimen(
    String specimenUuid,
  ) {
    final query = select(specimenPartIndividual).join([
      innerJoin(
        specimenPart,
        specimenPart.id.equalsExp(specimenPartIndividual.partID),
      ),
    ])..where(specimenPart.specimenUuid.equals(specimenUuid));
    return query.map((row) => row.readTable(specimenPartIndividual)).get();
  }

  Future<void> deleteLinksForParts(List<int> partIds) {
    return (delete(
      specimenPartIndividual,
    )..where((t) => t.partID.isIn(partIds))).go();
  }

  Future<void> deleteLinksForIndividual(int individualId) {
    return (delete(
      specimenPartIndividual,
    )..where((t) => t.individualID.equals(individualId))).go();
  }
}

/// Links between symbionts and the lot individuals they were taken from.
class SymbiontIndividualQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  SymbiontIndividualQuery(super.db);

  /// Replaces every individual linked to [symbiontId] with [individualIds].
  Future<void> setIndividualsForSymbiont(
    int symbiontId,
    Iterable<int> individualIds,
  ) {
    return transaction(() async {
      await (delete(
        symbiontIndividual,
      )..where((t) => t.symbiontID.equals(symbiontId))).go();
      await batch((batch) {
        batch.insertAll(symbiontIndividual, [
          for (final id in individualIds.toSet())
            SymbiontIndividualCompanion(
              symbiontID: Value(symbiontId),
              individualID: Value(id),
            ),
        ]);
      });
    });
  }

  Future<List<int>> getIndividualIdsForSymbiont(int symbiontId) {
    return (select(symbiontIndividual)
          ..where((t) => t.symbiontID.equals(symbiontId)))
        .map((row) => row.individualID)
        .get();
  }

  /// Returns the individuals linked to [symbiontId], in entry order.
  Future<List<SpecimenIndividualData>> getIndividualsForSymbiont(
    int symbiontId,
  ) {
    final query =
        select(specimenIndividual).join([
            innerJoin(
              symbiontIndividual,
              symbiontIndividual.individualID.equalsExp(specimenIndividual.id),
            ),
          ])
          ..where(symbiontIndividual.symbiontID.equals(symbiontId))
          ..orderBy([OrderingTerm.asc(specimenIndividual.id)]);
    return query.map((row) => row.readTable(specimenIndividual)).get();
  }

  /// Returns every link for symbionts found on [specimenUuid].
  Future<List<SymbiontIndividualData>> getLinksForSpecimen(
    String specimenUuid,
  ) {
    final query = select(symbiontIndividual).join([
      innerJoin(symbiont, symbiont.id.equalsExp(symbiontIndividual.symbiontID)),
    ])..where(symbiont.specimenUuid.equals(specimenUuid));
    return query.map((row) => row.readTable(symbiontIndividual)).get();
  }

  Future<void> deleteLinksForIndividual(int individualId) {
    return (delete(
      symbiontIndividual,
    )..where((t) => t.individualID.equals(individualId))).go();
  }
}

class FossilSpecimenQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  FossilSpecimenQuery(super.db);

  Future<FossilAttributeData?> getByUuid(String specimenUuid) {
    return (select(
      fossilAttribute,
    )..where((row) => row.specimenUuid.equals(specimenUuid))).getSingleOrNull();
  }

  Future<void> save(String specimenUuid, FossilAttributeCompanion entries) {
    return transaction(() async {
      final form = entries.copyWith(specimenUuid: Value(specimenUuid));
      final updated = await (update(
        fossilAttribute,
      )..where((row) => row.specimenUuid.equals(specimenUuid))).write(form);
      if (updated == 0) await into(fossilAttribute).insert(form);
    });
  }

  Future<void> deleteAttributes(String specimenUuid) async {
    await (delete(
      fossilAttribute,
    )..where((row) => row.specimenUuid.equals(specimenUuid))).go();
  }
}

/// Dated preparation steps of a specimen, oldest first.
class PreparationHistoryQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  PreparationHistoryQuery(super.db);

  Future<List<PreparationHistoryData>> getBySpecimenUuid(String specimenUuid) {
    return (select(preparationHistory)
          ..where((row) => row.specimenUuid.equals(specimenUuid))
          ..orderBy([
            (row) => OrderingTerm.asc(row.preparationDate),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
  }

  Future<int> insertEntry(PreparationHistoryCompanion entry) {
    return into(preparationHistory).insert(entry);
  }

  Future<void> updateEntry(int id, PreparationHistoryCompanion entry) {
    return (update(
      preparationHistory,
    )..where((row) => row.id.equals(id))).write(entry);
  }

  Future<void> deleteEntry(int id) {
    return (delete(preparationHistory)..where((row) => row.id.equals(id))).go();
  }

  Future<void> deleteBySpecimenUuid(String specimenUuid) {
    return (delete(
      preparationHistory,
    )..where((row) => row.specimenUuid.equals(specimenUuid))).go();
  }

  Future<List<String>> getDistinctMethods() async {
    final query = selectOnly(preparationHistory, distinct: true)
      ..addColumns([preparationHistory.preparationMethod])
      ..where(preparationHistory.preparationMethod.isNotNull());
    final rows = await query.get();
    return rows
        .map((row) => row.read(preparationHistory.preparationMethod)!)
        .toList();
  }
}

class SpecimenPartQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  SpecimenPartQuery(super.db);

  Future<int> createSpecimenPart(SpecimenPartCompanion form) =>
      into(specimenPart).insert(form);

  Future<List<String>> searchPrepType(String query) async {
    List<SpecimenPartData> data = await (select(
      specimenPart,
    )..where((t) => t.type.like('%$query%'))).get();

    // Get specimen uuid only
    List<String> prepType = data
        .where((element) => element.specimenUuid != null)
        .map((e) => e.specimenUuid!)
        .toList();
    return prepType;
  }

  Future<List<SpecimenPartData>> getSpecimenParts(String specimenUuid) {
    return (select(
      specimenPart,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).get();
  }

  /// Returns printable parts in a project together with their parent specimen.
  /// The inner join intentionally excludes orphaned part rows.
  Future<List<SpecimenPartProjectRecord>> getSpecimenPartsForProject(
    String projectUuid,
  ) async {
    final query =
        select(specimenPart).join([
            innerJoin(
              specimen,
              specimen.uuid.equalsExp(specimenPart.specimenUuid),
            ),
          ])
          ..where(specimen.projectUuid.equals(projectUuid))
          ..orderBy([
            OrderingTerm.asc(specimen.fieldNumber),
            OrderingTerm.asc(specimenPart.tissueID),
            OrderingTerm.asc(specimenPart.barcodeID),
            OrderingTerm.asc(specimenPart.id),
          ]);

    final rows = await query.get();
    return rows
        .map(
          (row) => SpecimenPartProjectRecord(
            part: row.readTable(specimenPart),
            specimen: row.readTable(specimen),
          ),
        )
        .toList(growable: false);
  }

  /// Returns the project's parts whose barcode ID or tissue ID is [code].
  Future<List<SpecimenPartProjectRecord>> findPartsByCode(
    String projectUuid,
    String code,
  ) async {
    final query =
        select(specimenPart).join([
            innerJoin(
              specimen,
              specimen.uuid.equalsExp(specimenPart.specimenUuid),
            ),
          ])
          ..where(
            specimen.projectUuid.equals(projectUuid) &
                (specimenPart.barcodeID.equals(code) |
                    specimenPart.tissueID.equals(code)),
          )
          ..orderBy([OrderingTerm.asc(specimenPart.id)]);

    final rows = await query.get();
    return rows
        .map(
          (row) => SpecimenPartProjectRecord(
            part: row.readTable(specimenPart),
            specimen: row.readTable(specimen),
          ),
        )
        .toList(growable: false);
  }

  /// Returns the project's parts that belong to the specimens [uuids].
  Future<List<SpecimenPartProjectRecord>> getPartsForSpecimens(
    String projectUuid,
    Iterable<String> uuids,
  ) async {
    final query =
        select(specimenPart).join([
            innerJoin(
              specimen,
              specimen.uuid.equalsExp(specimenPart.specimenUuid),
            ),
          ])
          ..where(
            specimen.projectUuid.equals(projectUuid) &
                specimen.uuid.isIn(uuids),
          )
          ..orderBy([OrderingTerm.asc(specimenPart.id)]);

    final rows = await query.get();
    return rows
        .map(
          (row) => SpecimenPartProjectRecord(
            part: row.readTable(specimenPart),
            specimen: row.readTable(specimen),
          ),
        )
        .toList(growable: false);
  }

  /// Returns the project's parts whose ids are in [ids].
  Future<List<SpecimenPartProjectRecord>> getPartsByIds(
    String projectUuid,
    Iterable<int> ids,
  ) async {
    final query =
        select(specimenPart).join([
            innerJoin(
              specimen,
              specimen.uuid.equalsExp(specimenPart.specimenUuid),
            ),
          ])
          ..where(
            specimen.projectUuid.equals(projectUuid) &
                specimenPart.id.isIn(ids),
          )
          ..orderBy([OrderingTerm.asc(specimenPart.id)]);

    final rows = await query.get();
    return rows
        .map(
          (row) => SpecimenPartProjectRecord(
            part: row.readTable(specimenPart),
            specimen: row.readTable(specimen),
          ),
        )
        .toList(growable: false);
  }

  /// Returns what each project specimen's field ID is built from.
  Future<List<SpecimenFieldIdRow>> getFieldIdRows(String projectUuid) async {
    final rows = await customSelect(
      'SELECT s.uuid, s.fieldNumber, s.projectFieldNumber, p.initial '
      'FROM specimen s LEFT JOIN personnel p ON p.uuid = s.catalogerID '
      'WHERE s.projectUuid = ?',
      variables: [Variable.withString(projectUuid)],
      readsFrom: {specimen},
    ).get();
    return [
      for (final row in rows)
        SpecimenFieldIdRow(
          uuid: row.read<String>('uuid'),
          fieldNumber: row.readNullable<int>('fieldNumber'),
          projectFieldNumber: row.readNullable<int>('projectFieldNumber'),
          catalogerInitial: row.readNullable<String>('initial'),
        ),
    ];
  }

  /// Returns the project's parts whose storage location starts with
  /// [prefix], ignoring leading spaces, such as every part in `Box 2: `.
  Future<List<SpecimenPartProjectRecord>> getPartsWithLocationPrefix(
    String projectUuid,
    String prefix,
  ) async {
    final query =
        select(specimenPart).join([
            innerJoin(
              specimen,
              specimen.uuid.equalsExp(specimenPart.specimenUuid),
            ),
          ])
          ..where(
            specimen.projectUuid.equals(projectUuid) &
                specimenPart.storageLocation.like(
                  '%${escapeLikePattern(prefix)}%',
                  escapeChar: likeEscapeChar,
                ),
          )
          ..orderBy([OrderingTerm.asc(specimenPart.id)]);
    final rows = await query.get();
    return [
      for (final row in rows)
        if ((row.readTable(specimenPart).storageLocation ?? '')
            .trimLeft()
            .startsWith(prefix))
          SpecimenPartProjectRecord(
            part: row.readTable(specimenPart),
            specimen: row.readTable(specimen),
          ),
    ];
  }

  Future<String?> getLastEnteredTissueID(String uuid) async {
    SpecimenPartData data =
        await (select(specimenPart)
              ..where((t) => t.specimenUuid.equals(uuid))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.tissueID,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(1))
            .getSingle();
    return data.tissueID;
  }

  Future<List<String>> getDistinctTypes() async {
    List<SpecimenPartData> data = await (select(specimenPart)).get();
    List<String> types = getDistinctList(data.map((e) => e.type).toList());
    List<String> sortedTypes = _sortType(types);
    return sortedTypes;
  }

  Future<List<String>> getDistinctTreatments() async {
    List<SpecimenPartData> data = await (select(specimenPart)).get();
    List<String> treatments = getDistinctList(
      data.map((e) => e.treatment).toList(),
    );
    List<String> sortedTreatments = _sortTreatment(treatments);
    return sortedTreatments;
  }

  // Sort by priority
  List<String> _sortTreatment(List<String> treatmentList) {
    List<String> mainTreatment = [];
    List<String> subTreatment = [];
    for (var treatment in treatmentList) {
      if (priorityTreatment.contains(treatment)) {
        mainTreatment = [...mainTreatment, treatment];
      } else {
        subTreatment = [...subTreatment, treatment];
      }
    }
    subTreatment.sort();
    return [...mainTreatment, ...subTreatment];
  }

  // Sort by main nature first
  List<String> _sortType(List<String> typeList) {
    List<String> mainType = [];
    List<String> subType = [];
    for (var type in typeList) {
      if (priorityType.contains(type)) {
        mainType = [...mainType, type];
      } else {
        subType = [...subType, type];
      }
    }
    subType.sort();
    return [...mainType, ...subType];
  }

  Future<void> updateSpecimenPart(int id, SpecimenPartCompanion entry) {
    return (update(specimenPart)..where((t) => t.id.equals(id))).write(entry);
  }

  Future<void> deleteSpecimenPart(int partId) async {
    await (delete(
      specimenPartIndividual,
    )..where((t) => t.partID.equals(partId))).go();
    await (delete(specimenPart)..where((t) => t.id.equals(partId))).go();
  }

  Future<void> deleteSpecimenPartsFromList(List<int> partIds) async {
    await (delete(
      specimenPartIndividual,
    )..where((t) => t.partID.isIn(partIds))).go();
    await (delete(specimenPart)..where((t) => t.id.isIn(partIds))).go();
  }

  Future<void> deleteAllSpecimenParts(String specimenUuid) async {
    final partIds = selectOnly(specimenPart)
      ..addColumns([specimenPart.id])
      ..where(specimenPart.specimenUuid.equals(specimenUuid));
    await (delete(
      specimenPartIndividual,
    )..where((t) => t.partID.isInQuery(partIds))).go();
    await (delete(
      specimenPart,
    )..where((t) => t.specimenUuid.equals(specimenUuid))).go();
  }

  Future updateSpecimenPartEntry(String uuid, SpecimenPartCompanion entry) {
    return (update(
      specimenPart,
    )..where((t) => t.specimenUuid.equals(uuid))).write(entry);
  }
}

class SpecimenPartDistinctTypes {
  SpecimenPartDistinctTypes({required this.type, required this.treatment});

  final List<String> type;
  final List<String> treatment;
}

/// The values a specimen's field ID is built from.
class SpecimenFieldIdRow {
  const SpecimenFieldIdRow({
    required this.uuid,
    this.fieldNumber,
    this.projectFieldNumber,
    this.catalogerInitial,
  });

  final String uuid;
  final int? fieldNumber;
  final int? projectFieldNumber;
  final String? catalogerInitial;
}

/// A specimen part paired with the specimen that owns it.
class SpecimenPartProjectRecord {
  const SpecimenPartProjectRecord({required this.part, required this.specimen});

  final SpecimenPartData part;
  final SpecimenData specimen;

  String? get recordId => part.id?.toString();
}

class AssociatedDataQuery extends DatabaseAccessor<Database>
    with _$SpecimenQueryMixin {
  AssociatedDataQuery(super.db);

  Future<int> createSpecimenDataAssociation(
    String specimenUuid,
    AssociatedDataCompanion form,
  ) async {
    final specimenRow = await (select(
      specimen,
    )..where((row) => row.uuid.equals(specimenUuid))).getSingle();
    final projectUuid = specimenRow.projectUuid;
    if (projectUuid == null) {
      throw StateError('Associated data requires a specimen project.');
    }

    return transaction(() async {
      final id = await into(
        associatedData,
      ).insert(form.copyWith(projectUuid: Value(projectUuid)));
      await into(specimenAssociatedData).insert(
        SpecimenAssociatedDataCompanion.insert(
          specimenUuid: specimenUuid,
          associatedDataId: id,
        ),
      );
      return id;
    });
  }

  Future<int> createSiteDataAssociation(
    int siteId,
    AssociatedDataCompanion form,
  ) async {
    final siteRow = await (select(
      site,
    )..where((row) => row.id.equals(siteId))).getSingle();
    final projectUuid = siteRow.projectUuid;
    if (projectUuid == null) {
      throw StateError('Associated data requires a site project.');
    }

    return transaction(() async {
      final id = await into(
        associatedData,
      ).insert(form.copyWith(projectUuid: Value(projectUuid)));
      await into(siteAssociatedData).insert(
        SiteAssociatedDataCompanion.insert(
          siteId: siteId,
          associatedDataId: id,
        ),
      );
      return id;
    });
  }

  Future<int> createEventDataAssociation(
    int eventId,
    AssociatedDataCompanion form,
  ) async {
    final eventRow = await (select(
      collEvent,
    )..where((row) => row.id.equals(eventId))).getSingle();
    final projectUuid = eventRow.projectUuid;
    if (projectUuid == null) {
      throw StateError('Associated data requires an event project.');
    }

    return transaction(() async {
      final id = await into(
        associatedData,
      ).insert(form.copyWith(projectUuid: Value(projectUuid)));
      await into(eventAssociatedData).insert(
        EventAssociatedDataCompanion.insert(
          eventID: eventId,
          associatedDataId: id,
        ),
      );
      return id;
    });
  }

  Future<int> createDataAssociation(
    AssociatedDataTarget target,
    AssociatedDataCompanion form,
  ) => switch (target) {
    SpecimenAssociatedDataTarget(:final specimenUuid) =>
      createSpecimenDataAssociation(specimenUuid, form),
    SiteAssociatedDataTarget(:final siteId) => createSiteDataAssociation(
      siteId,
      form,
    ),
    EventAssociatedDataTarget(:final eventId) => createEventDataAssociation(
      eventId,
      form,
    ),
  };

  Future<int> createProjectAssociatedData(AssociatedDataCompanion form) async {
    if (!form.projectUuid.present || form.projectUuid.value == null) {
      throw ArgumentError('Associated data requires a project.');
    }
    return into(associatedData).insert(form);
  }

  Future<void> linkToSpecimen(int id, String specimenUuid) {
    return into(specimenAssociatedData).insert(
      SpecimenAssociatedDataCompanion.insert(
        specimenUuid: specimenUuid,
        associatedDataId: id,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> linkToSite(int id, int siteId) {
    return into(siteAssociatedData).insert(
      SiteAssociatedDataCompanion.insert(siteId: siteId, associatedDataId: id),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> linkToEvent(int id, int eventId) {
    return into(eventAssociatedData).insert(
      EventAssociatedDataCompanion.insert(
        eventID: eventId,
        associatedDataId: id,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> linkToTarget(int id, AssociatedDataTarget target) =>
      switch (target) {
        SpecimenAssociatedDataTarget(:final specimenUuid) => linkToSpecimen(
          id,
          specimenUuid,
        ),
        SiteAssociatedDataTarget(:final siteId) => linkToSite(id, siteId),
        EventAssociatedDataTarget(:final eventId) => linkToEvent(id, eventId),
      };

  Future<int> updateAssociatedData(int id, AssociatedDataCompanion form) async {
    return (update(
      associatedData,
    )..where((t) => t.primaryId.equals(id))).write(form);
  }

  Future<List<AssociatedDataData>> getAllAssociatedData(
    String specimenUuid,
  ) async {
    final linkedIds = selectOnly(specimenAssociatedData)
      ..addColumns([specimenAssociatedData.associatedDataId])
      ..where(specimenAssociatedData.specimenUuid.equals(specimenUuid));
    return (select(
      associatedData,
    )..where((row) => row.primaryId.isInQuery(linkedIds))).get();
  }

  Future<List<AssociatedDataData>> getAssociatedDataForSite(int siteId) {
    final query = select(associatedData).join([
      innerJoin(
        siteAssociatedData,
        siteAssociatedData.associatedDataId.equalsExp(associatedData.primaryId),
      ),
    ])..where(siteAssociatedData.siteId.equals(siteId));
    return query.map((row) => row.readTable(associatedData)).get();
  }

  Future<List<AssociatedDataData>> getAssociatedDataForEvent(int eventId) {
    final query = select(associatedData).join([
      innerJoin(
        eventAssociatedData,
        eventAssociatedData.associatedDataId.equalsExp(
          associatedData.primaryId,
        ),
      ),
    ])..where(eventAssociatedData.eventID.equals(eventId));
    return query.map((row) => row.readTable(associatedData)).get();
  }

  Future<List<AssociatedDataData>> getAssociatedDataForTarget(
    AssociatedDataTarget target,
  ) => switch (target) {
    SpecimenAssociatedDataTarget(:final specimenUuid) => getAllAssociatedData(
      specimenUuid,
    ),
    SiteAssociatedDataTarget(:final siteId) => getAssociatedDataForSite(siteId),
    EventAssociatedDataTarget(:final eventId) => getAssociatedDataForEvent(
      eventId,
    ),
  };

  Future<List<AssociatedDataData>> getAssociatedDataForProject(
    String projectUuid,
  ) {
    return (select(
      associatedData,
    )..where((row) => row.projectUuid.equals(projectUuid))).get();
  }

  /// Every associated data row, across all projects.
  ///
  /// Used by the file explorer to build its reference index in one read
  /// instead of querying per file.
  Future<List<AssociatedDataData>> getAllAssociatedRows() {
    return select(associatedData).get();
  }

  Future<AssociatedDataData?> getAssociatedDataById(int id) {
    return (select(
      associatedData,
    )..where((row) => row.primaryId.equals(id))).getSingleOrNull();
  }

  Future<bool> isFileUsed(String storageKey, {String? projectUuid}) async {
    final query = select(associatedData)
      ..where((row) => row.uri.equals(storageKey));
    if (projectUuid != null) {
      query.where((row) => row.projectUuid.equals(projectUuid));
    }
    query.limit(1);
    final data = await query.getSingleOrNull();
    return data != null;
  }

  Future<void> deleteAssociatedData(int id) {
    return (delete(associatedData)..where((t) => t.primaryId.equals(id))).go();
  }

  Future<void> deleteAllAssociatedData(String specimenUuid) {
    return (delete(
      specimenAssociatedData,
    )..where((row) => row.specimenUuid.equals(specimenUuid))).go();
  }

  Future<void> unlinkFromSpecimen(int id, String specimenUuid) {
    return (delete(specimenAssociatedData)
          ..where((row) => row.associatedDataId.equals(id))
          ..where((row) => row.specimenUuid.equals(specimenUuid)))
        .go();
  }

  Future<void> unlinkFromSite(int id, int siteId) {
    return (delete(siteAssociatedData)
          ..where((row) => row.associatedDataId.equals(id))
          ..where((row) => row.siteId.equals(siteId)))
        .go();
  }

  Future<void> unlinkFromEvent(int id, int eventId) {
    return (delete(eventAssociatedData)
          ..where((row) => row.associatedDataId.equals(id))
          ..where((row) => row.eventID.equals(eventId)))
        .go();
  }

  Future<void> unlinkFromTarget(int id, AssociatedDataTarget target) =>
      switch (target) {
        SpecimenAssociatedDataTarget(:final specimenUuid) => unlinkFromSpecimen(
          id,
          specimenUuid,
        ),
        SiteAssociatedDataTarget(:final siteId) => unlinkFromSite(id, siteId),
        EventAssociatedDataTarget(:final eventId) => unlinkFromEvent(
          id,
          eventId,
        ),
      };

  Future<bool> detachFromTarget(int id, AssociatedDataTarget target) async {
    return transaction(() async {
      await unlinkFromTarget(id, target);
      final isStillLinked = await _isLinked(id);
      if (!isStillLinked) {
        await deleteAssociatedData(id);
      }
      return !isStillLinked;
    });
  }

  Future<List<int>> getAssociatedDataIdsForTarget(
    AssociatedDataTarget target,
  ) async {
    switch (target) {
      case SpecimenAssociatedDataTarget(:final specimenUuid):
        final rows = await (select(
          specimenAssociatedData,
        )..where((row) => row.specimenUuid.equals(specimenUuid))).get();
        return rows.map((row) => row.associatedDataId).toList();
      case SiteAssociatedDataTarget(:final siteId):
        final rows = await (select(
          siteAssociatedData,
        )..where((row) => row.siteId.equals(siteId))).get();
        return rows.map((row) => row.associatedDataId).toList();
      case EventAssociatedDataTarget(:final eventId):
        final rows = await (select(
          eventAssociatedData,
        )..where((row) => row.eventID.equals(eventId))).get();
        return rows.map((row) => row.associatedDataId).toList();
    }
  }

  Future<void> unlinkAllFromSite(int siteId) {
    return (delete(
      siteAssociatedData,
    )..where((row) => row.siteId.equals(siteId))).go();
  }

  Future<void> unlinkAllFromEvent(int eventId) {
    return (delete(
      eventAssociatedData,
    )..where((row) => row.eventID.equals(eventId))).go();
  }

  Future<void> deleteAllAssociatedDataForProject(String projectUuid) {
    return (delete(
      associatedData,
    )..where((row) => row.projectUuid.equals(projectUuid))).go();
  }

  Future<bool> _isLinked(int id) async {
    final specimenLink =
        await (select(specimenAssociatedData)
              ..where((row) => row.associatedDataId.equals(id))
              ..limit(1))
            .getSingleOrNull();
    if (specimenLink != null) return true;

    final siteLink =
        await (select(siteAssociatedData)
              ..where((row) => row.associatedDataId.equals(id))
              ..limit(1))
            .getSingleOrNull();
    if (siteLink != null) return true;

    final eventLink =
        await (select(eventAssociatedData)
              ..where((row) => row.associatedDataId.equals(id))
              ..limit(1))
            .getSingleOrNull();
    return eventLink != null;
  }
}
