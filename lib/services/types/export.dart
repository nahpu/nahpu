import 'package:nahpu/services/specimens/conditional_brackets.dart';
import 'package:nahpu/services/specimens/specimen_attribute_names.dart';
import 'package:nahpu/services/export/list_value_formatter.dart';
import 'package:nahpu/services/export/text_replacements.dart';

enum ExportFmt { csv, tsv, excel, json }

const List<String> supportedTaxonClass = [
  'Mammalia',
  'Aves',
  'Reptilia',
  'Amphibia',
  // Bony fishes
  'Osteichthyes',
  // Cartilaginous fishes
  'Chondrichthyes',
  // Jawless fishes
  'Agnatha',
];

const List<String> exportFormats = [
  'Comma-separated (.csv)',
  'Tab-separated (.tsv)',
  'Excel (.xlsx)',
  'JSON (.json)',
];

enum DbArchiveFormat { zip, tarGzip }

extension DbArchiveFormatLabel on DbArchiveFormat {
  String get label => switch (this) {
    DbArchiveFormat.zip => 'ZIP (.zip)',
    DbArchiveFormat.tarGzip => 'TAR.GZ (.tar.gz)',
  };

  String get extension => switch (this) {
    DbArchiveFormat.zip => 'zip',
    DbArchiveFormat.tarGzip => 'tar.gz',
  };
}

enum ArchiveFmt { zip }

enum PdfPageFormat { a3, a4, a5, a6, letter, legal }

Map<PdfPageFormat, String> pdfExportPageFormat = {
  PdfPageFormat.a3: 'A3 (29.7 x 42.0 cm)',
  PdfPageFormat.a4: 'A4 (21.0 x 29.7 cm)',
  PdfPageFormat.a5: 'A5 (14.8 x 21.0 cm)',
  PdfPageFormat.a6: 'A6 (10.5 x 14.8 cm)',
  PdfPageFormat.letter: 'Letter (8.5 x 11.0 in)',
  PdfPageFormat.legal: 'Legal (8.5 x 14.0 in)',
};

enum PageOrientation { landscape, portrait }

Map<PageOrientation, String> pdfExportOrientation = {
  PageOrientation.landscape: 'Landscape',
  PageOrientation.portrait: 'Portrait',
};

/// Taxon groups a specimen record export or table can be limited to.
///
/// Mammals include bats: a bat is a mammal record with bat fields shown.
enum SpecimenRecordType {
  birds,
  mammals,
  herpetofauna,
  invertebrates,
  fishes,
  allTaxa,
  fossils,
}

enum SpecimenExportFmt { standard, allFields, selectFields }

const List<String> specimenExportFmtList = [
  'Standard',
  'All fields',
  'Custom fields',
];

enum RecordType {
  narrative,
  site,
  collEvent,
  specimenRecord,
  specimenParts,
  symbionts,
  none,
}

const List<String> recordTypeList = [
  'Narrative',
  'Sites',
  'Events',
  'Specimen records',
  'Specimen parts',
  'Symbionts',
  'None',
];

const collectingRecordExportList = [
  'specimen::specimenUUID',
  'specimen::cataloger',
  'specimen::fieldNumber',
  'specimen::preparator',
  'specimen::order',
  'specimen::family',
  'specimen::genus',
  'specimen::specificEpithet',
  'specimen::condition',
  'specimen::iDConfidence',
  'specimen::iDMethod',
  'specimen::collectionTime',
  'specimen::preparationDate',
  'specimen::preparationTime',
  'specimen::specimenCoordinates',
];

const String partExportSimple = 'part::preparation';

const List<String> partExportListDelimited = [
  'part::tissueID',
  'part::barcodeID',
  'part::type',
  'part::count',
  'part::treatment',
  'part::additionalTreatment',
  'part::dateTaken',
  'part::timeTaken',
  'part::museumPermanent',
  'part::museumLoan',
  'part::remark',
];

const List<String> symbiontDetectionExportList = [
  'symbiontDetection::symbiontExamined',
  'symbiontDetection::symbiontDetected',
  'symbiontDetection::detectionRemark',
];

const List<String> symbiontExportList = [
  'symbiont::symbiontUuid',
  'symbiont::symbiontID',
  'symbiont::scientificName',
  'symbiont::speciesID',
  'symbiont::collectorID',
  'symbiont::determinerID',
  'symbiont::dateDetermined',
  'symbiont::determinationMethod',
  'symbiont::count',
  'symbiont::interactionType',
  'symbiont::category',
  'symbiont::anatomicalLocation',
  'symbiont::lifeStage',
  'symbiont::associationStatus',
  'symbiont::detectionMethod',
  'symbiont::dateCollected',
  'symbiont::timeCollected',
  'symbiont::preparationMethod',
  'symbiont::storage',
  'symbiont::treatment',
  'symbiont::datePreserved',
  'symbiont::timePreserved',
  'symbiont::museumPermanent',
  'symbiont::museumLoan',
  'symbiont::remark',
  'symbiont::individuals',
];

const siteExportList = [
  'site::site',
  'siteAttribute::habitatType',
  'siteAttribute::microhabitat',
  'siteAttribute::habitatCondition',
  'siteAttribute::habitatDescription',
  'siteAttribute::canopyCover',
  'geography::country',
  'geography::islandGroup',
  'geography::stateProvince',
  'geography::county',
  'geography::municipality',
  'geography::specificLocality',
  'site::siteNotes',
  'geography::verbatimLocality',
  'site::coordinates',
  ...fossilSiteExportList,
];

const fossilSiteExportList = [
  'fossilSite::formation',
  'fossilSite::geologicEra',
  'fossilSite::geologicPeriod',
  'fossilSite::geologicSeries',
  'fossilSite::geologicEpoch',
  'fossilSite::narrowerGeologicStage',
  'fossilSite::broaderGeologicStage',
  'fossilSite::biozone',
  'fossilSite::rockType',
  'fossilSite::depositionalEnvironmentType',
  'fossilSite::depositionalContinent',
  'fossilSite::depositionalMarine',
  'fossilSite::standardPreservationType',
  'fossilSite::stratigraphyRemark',
  'fossilSite::stratigraphicSource',
  'fossilSite::sedimentologyRemark',
];

const mammalAttributeExportList = [
  'measurement::totalLength',
  'measurement::tailLength',
  'measurement::hindFootLength',
  'measurement::earLength',
  'measurement::weight',
  'measurement::accuracy',
  'measurement::accuracySpecify',
  'measurement::sex',
  'measurement::lifeStage',
  'measurement::testisPosition',
  'measurement::testisLength',
  'measurement::testisWidth',
  'measurement::epididymisAppearance',
  'measurement::reproductiveStage',
  'measurement::leftPlacentalScars',
  'measurement::rightPlacentalScars',
  'measurement::mammaeCondition',
  'measurement::mammaeInguinalCount',
  'measurement::mammaeAxillaryCount',
  'measurement::mammaeAbdominalCount',
  'measurement::vaginaOpening',
  'measurement::pubicSymphysis',
  'measurement::embryoLeftCount',
  'measurement::embryoRightCount',
  'measurement::embryoCR',
  'measurement::remark',
];

const batAttributeExportList = [
  'measurement::totalLength',
  'measurement::tailLength',
  'measurement::hindFootLength',
  'measurement::earLength',
  'measurement::forearm',
  'measurement::tibia',
  'measurement::echolocation',
  'measurement::frequencyMax',
  'measurement::frequencyMin',
  'measurement::frequencyAtMaxEnergy',
  'measurement::duration',
  'measurement::weight',
  'measurement::accuracy',
  'measurement::accuracySpecify',
  'measurement::sex',
  'measurement::lifeStage',
  'measurement::testisPosition',
  'measurement::testisLength',
  'measurement::testisWidth',
  'measurement::epididymisAppearance',
  'measurement::reproductiveStage',
  'measurement::leftPlacentalScars',
  'measurement::rightPlacentalScars',
  'measurement::mammaeCondition',
  'measurement::mammaeInguinalCount',
  'measurement::mammaeAxillaryCount',
  'measurement::mammaeAbdominalCount',
  'measurement::vaginaOpening',
  'measurement::pubicSymphysis',
  'measurement::embryoLeftCount',
  'measurement::embryoRightCount',
  'measurement::embryoCR',
  'measurement::remark',
];

const birdAttributeExportList = [
  'measurement::weight',
  'measurement::wingspan',
  'measurement::irisColor',
  'measurement::irisHex',
  'measurement::billColor',
  'measurement::billHex',
  'measurement::maxillaColor',
  'measurement::maxillaHex',
  'measurement::mandibleColor',
  'measurement::mandibleHex',
  'measurement::toeColor',
  'measurement::toeHex',
  'measurement::tarsusColor',
  'measurement::tarsusHex',
  'measurement::sex',
  'measurement::lifeStage',
  'measurement::broodPatch',
  'measurement::skullOssification',
  'measurement::hasBursa',
  'measurement::bursaWidth',
  'measurement::bursaLength',
  'measurement::fat',
  'measurement::stomachContent',
  'measurement::testisLength',
  'measurement::testisWidth',
  'measurement::testisRemark',
  'measurement::ovaryLength',
  'measurement::ovaryWidth',
  'measurement::oviductWidth',
  'measurement::ovaryAppearance',
  'measurement::firstOvaSize',
  'measurement::secondOvaSize',
  'measurement::thirdOvaSize',
  'measurement::oviductAppearance',
  'measurement::ovaryRemark',
  'measurement::wingIsMolt',
  'measurement::wingMolt',
  'measurement::tailIsMolt',
  'measurement::tailMolt',
  'measurement::bodyMolt',
  'measurement::moltRemark',
  'measurement::specimenRemark',
  'measurement::habitatRemark',
];

const herpAttributeExportList = [
  'measurement::sex',
  'measurement::lifeStage',
  'measurement::weight',
  'measurement::svl',
  'measurement::remark',
];

const invertebrateAttributeExportList = [
  'measurement::headWidth',
  'measurement::bodyLength',
  'measurement::wingspanUpper',
  'measurement::wingspanLower',
  'measurement::sex',
  'measurement::lifeStage',
  'measurement::caste',
  'measurement::hostOrganism',
  'measurement::hostPart',
  'measurement::remark',
];

const fishAttributeExportList = [
  'measurement::specimenType',
  'measurement::individualCount',
  'measurement::sex',
  'measurement::lifeStage',
  'measurement::standardLength',
  'measurement::totalLength',
  'measurement::weight',
  'measurement::weightUnit',
  'measurement::minStandardLength',
  'measurement::maxStandardLength',
  'measurement::minTotalLength',
  'measurement::maxTotalLength',
  'measurement::minWeight',
  'measurement::maxWeight',
  'measurement::remark',
];

/// Lot individuals, one `|`-separated entry per individual.
const String individualExportSimple = 'individual::individuals';

const fossilAttributeExportList = [
  'measurement::fossilType',
  'measurement::specimenDescription',
  'measurement::sex',
  'measurement::ontogeneticStage',
  'measurement::weight',
  'measurement::weightUnit',
  'measurement::remark',
];

const narrativeExportList = [
  'narrative::date',
  'narrative::verbatimLocality',
  'narrative::narrative',
  'media::media',
];

const collEventExportList = [
  'event::collEventID',
  'event::Activity',
  'event::startDate',
  'event::endDate',
  'event::startTime',
  'event::endTime',
  'event::methods',
  'event::personnel',
  ...environmentalDataExportList,
];

const environmentalDataExportList = [
  'environment::lowestDayTempC',
  'environment::highestDayTempC',
  'environment::lowestNightTempC',
  'environment::highestNightTempC',
  'environment::averageHumidity',
  'environment::dewPointTemp',
  'environment::sunriseTime',
  'environment::sunsetTime',
  'environment::moonPhase',
  'environment::cloudCover',
  'environment::rainfallInMm',
  'environment::ambientTemperature',
  'environment::ambientHumidity',
  'environment::waterTemperature',
  'environment::pH',
  'environment::dissolvedOxygen',
  'environment::flowVelocity',
  'environment::notes',
  'environment::conductivity',
  'environment::dissolvedOxygenPercent',
];

const allMediaExportList = [
  'media::category',
  'media::linkedData',
  'media::caption',
  'media::photographer',
  'media::tag',
  'media::dateTaken',
  'media::camera',
  'media::lenseModel',
  'media::additionalExifData',
  'media::fileName',
];

/// How automatically generated export headers identify a source field.
enum ExportHeaderFormat {
  tableFieldName,
  fieldName,
  darwinCore,
  nahpuNamespace,
}

/// The way a related, repeated record is represented in a flat export.
enum NestedExportMode { concatenate, spreadColumns, expandRows }

/// How a scalar field containing repeated values is flattened for export.
enum ListExportMode { concatenate, spreadColumns }

/// How a one-based index is added to an exported column name.
enum IndexedHeaderStyle { underscore, compact, brackets }

const int recordExportPresetSchemaVersion = 11;
const Set<int> _supportedRecordExportPresetSchemaVersions = {
  2,
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
};

/// Scalar export format that conditionally wraps a populated value in brackets.
const String kConditionalBracketExportTextType = 'conditionalBrackets';

/// Scalar export formats that replace a matching populated value with text.
const String kConditionalFieldExportTextType = 'conditionalField';
const String kConditionalValueExportTextType = 'conditionalValue';

bool isConditionalReplacementExportTextType(String textType) =>
    textType == kConditionalFieldExportTextType ||
    textType == kConditionalValueExportTextType;

/// One visual segment of a scalar export expression.
///
/// The persisted representation remains the established template expression,
/// such as `[personnel::initial]-[specimen::fieldNumber]`. Segments exist only
/// to make that expression editable without requiring users to type brackets.
class ExportExpressionSegment {
  const ExportExpressionSegment.field(this.value)
    : kind = ExportExpressionSegmentKind.field;
  const ExportExpressionSegment.text(this.value)
    : kind = ExportExpressionSegmentKind.text;

  /// A complete `[[…]]` conditional expression, kept verbatim.
  const ExportExpressionSegment.conditional(this.value)
    : kind = ExportExpressionSegmentKind.conditional;

  final String value;
  final ExportExpressionSegmentKind kind;

  bool get isField => kind == ExportExpressionSegmentKind.field;
  bool get isConditional => kind == ExportExpressionSegmentKind.conditional;
}

/// What an [ExportExpressionSegment] holds.
enum ExportExpressionSegmentKind { field, text, conditional }

/// Splits an export expression into ordered field and literal-text segments.
///
/// An unmatched `[` is treated as literal text so existing advanced
/// expressions are not discarded by the visual composer. A valid `[[…]]`
/// conditional stays one segment so it is never split into broken fields.
List<ExportExpressionSegment> parseExportExpression(String expression) {
  final segments = <ExportExpressionSegment>[];
  var cursor = 0;
  while (cursor < expression.length) {
    final start = expression.indexOf('[', cursor);
    if (start == -1) {
      if (cursor < expression.length) {
        segments.add(
          ExportExpressionSegment.text(expression.substring(cursor)),
        );
      }
      break;
    }
    if (start > cursor) {
      segments.add(
        ExportExpressionSegment.text(expression.substring(cursor, start)),
      );
    }
    final conditional = parseConditionalBracketExpression(expression, start);
    if (conditional != null) {
      segments.add(
        ExportExpressionSegment.conditional(
          expression.substring(start, conditional.end),
        ),
      );
      cursor = conditional.end;
      continue;
    }
    final end = expression.indexOf(']', start + 1);
    if (end == -1) {
      segments.add(ExportExpressionSegment.text(expression.substring(start)));
      break;
    }
    final field = expression.substring(start + 1, end).trim();
    if (field.isEmpty) {
      segments.add(
        ExportExpressionSegment.text(expression.substring(start, end + 1)),
      );
    } else {
      segments.add(ExportExpressionSegment.field(field));
    }
    cursor = end + 1;
  }
  return segments;
}

/// Serializes visual expression segments into the backwards-compatible
/// template expression used by the exporter.
String serializeExportExpression(Iterable<ExportExpressionSegment> segments) =>
    segments
        .map(
          (segment) => segment.isField ? '[${segment.value}]' : segment.value,
        )
        .join();

bool isDirectExportSourceExpression(String expression) {
  return RegExp(r'^\s*\[[^\]]+\]\s*$').hasMatch(expression);
}

/// A single ordered output mapping in a record export preset.
///
/// Scalar mappings use [expression] exactly like a document text element: it
/// can contain full or short bracket placeholders and literal text. Nested
/// mappings use [nestedNamespace] and [nestedFields] to map repeated child
/// records.
class ExportFieldMapping {
  const ExportFieldMapping({
    required this.expression,
    this.headerOverride,
    this.textType = 'normal',
    this.formatOption = 'normal',
    this.caseFormat = 'normal',
    this.nullFallbackOption = 'blank',
    this.customNullFallbackText = '',
    this.nestedNamespace,
    this.nestedFields = const [],
    this.nestedFieldHeaders = const {},
    this.nestedMode = NestedExportMode.concatenate,
    this.listMode = ListExportMode.concatenate,
    this.indexedHeaderStyle = IndexedHeaderStyle.underscore,
    this.fieldSeparator = '|',
    this.recordSeparator = ';',
    this.bracketConditions = const [],
    this.bracketConditionMode = ConditionalMatchMode.any,
    this.conditionalText = '',
    this.replacementRules = const [],
  });

  final String expression;
  final String? headerOverride;
  final String textType;
  final String formatOption;
  final String caseFormat;
  final String nullFallbackOption;
  final String customNullFallbackText;
  final String? nestedNamespace;
  final List<String> nestedFields;

  /// Column names for nested child fields in repeated or indexed output.
  ///
  /// Keyed by child field. `{n}` in a name is replaced by the record number,
  /// so `PrepType{n}Count` writes `PrepType1Count`, `PrepType2Count`, and so
  /// on. A field without a name keeps the generated header.
  final Map<String, String> nestedFieldHeaders;
  final NestedExportMode nestedMode;
  final ListExportMode listMode;
  final IndexedHeaderStyle indexedHeaderStyle;
  final String fieldSeparator;
  final String recordSeparator;

  /// Comparisons used by bracket and conditional replacement formats.
  final List<ConditionalBracketCondition> bracketConditions;

  /// Whether [bracketConditions] are combined with OR or AND semantics.
  final ConditionalMatchMode bracketConditionMode;

  /// Literal replacement emitted by conditional field and value formats.
  final String conditionalText;

  /// Ordered text replacements applied after all mapping transformations.
  final List<TextReplacementRule> replacementRules;

  bool get isNested => nestedNamespace != null;

  ExportFieldMapping copyWith({
    String? expression,
    String? headerOverride,
    bool clearHeaderOverride = false,
    String? textType,
    String? formatOption,
    String? caseFormat,
    String? nullFallbackOption,
    String? customNullFallbackText,
    String? nestedNamespace,
    bool clearNestedNamespace = false,
    List<String>? nestedFields,
    Map<String, String>? nestedFieldHeaders,
    NestedExportMode? nestedMode,
    ListExportMode? listMode,
    IndexedHeaderStyle? indexedHeaderStyle,
    String? fieldSeparator,
    String? recordSeparator,
    List<ConditionalBracketCondition>? bracketConditions,
    ConditionalMatchMode? bracketConditionMode,
    String? conditionalText,
    List<TextReplacementRule>? replacementRules,
  }) {
    return ExportFieldMapping(
      expression: expression ?? this.expression,
      headerOverride: clearHeaderOverride
          ? null
          : (headerOverride ?? this.headerOverride),
      textType: textType ?? this.textType,
      formatOption: formatOption ?? this.formatOption,
      caseFormat: caseFormat ?? this.caseFormat,
      nullFallbackOption: nullFallbackOption ?? this.nullFallbackOption,
      customNullFallbackText:
          customNullFallbackText ?? this.customNullFallbackText,
      nestedNamespace: clearNestedNamespace
          ? null
          : (nestedNamespace ?? this.nestedNamespace),
      nestedFields: nestedFields ?? this.nestedFields,
      nestedFieldHeaders: nestedFieldHeaders ?? this.nestedFieldHeaders,
      nestedMode: nestedMode ?? this.nestedMode,
      listMode: listMode ?? this.listMode,
      indexedHeaderStyle: indexedHeaderStyle ?? this.indexedHeaderStyle,
      fieldSeparator: fieldSeparator ?? this.fieldSeparator,
      recordSeparator: recordSeparator ?? this.recordSeparator,
      bracketConditions: bracketConditions ?? this.bracketConditions,
      bracketConditionMode: bracketConditionMode ?? this.bracketConditionMode,
      conditionalText: conditionalText ?? this.conditionalText,
      replacementRules: replacementRules ?? this.replacementRules,
    );
  }

  factory ExportFieldMapping.fromJson(Map<String, dynamic> json) {
    final textType = json['textType'] as String? ?? 'normal';
    final rawFormatOption = json['formatOption'] as String? ?? 'normal';
    return ExportFieldMapping(
      expression: canonicalizeSpecimenAttributeExpression(
        json['expression'] as String? ?? '',
      ),
      headerOverride: json['headerOverride'] as String?,
      textType: textType,
      formatOption: textType == 'list'
          ? normalizeTemplateListFormatOption(rawFormatOption)
          : rawFormatOption,
      caseFormat: json['caseFormat'] as String? ?? 'normal',
      nullFallbackOption: json['nullFallbackOption'] as String? ?? 'blank',
      customNullFallbackText: json['customNullFallbackText'] as String? ?? '',
      nestedNamespace: switch (json['nestedNamespace']) {
        final String value => canonicalizeSpecimenAttributeTableName(value),
        _ => null,
      },
      nestedFields: List<String>.from(
        json['nestedFields'] as List? ?? [],
      ).map(canonicalizeSpecimenAttributeSourceKey).toList(growable: false),
      nestedFieldHeaders: {
        for (final MapEntry(:key, :value)
            in (json['nestedFieldHeaders'] as Map? ?? const {}).entries)
          if (value is String && value.trim().isNotEmpty)
            canonicalizeSpecimenAttributeSourceKey(key as String): value,
      },
      nestedMode: NestedExportMode.values.byName(
        json['nestedMode'] as String? ?? NestedExportMode.concatenate.name,
      ),
      listMode: ListExportMode.values.byName(
        json['listMode'] as String? ?? ListExportMode.concatenate.name,
      ),
      indexedHeaderStyle: IndexedHeaderStyle.values.byName(
        json['indexedHeaderStyle'] as String? ??
            IndexedHeaderStyle.underscore.name,
      ),
      fieldSeparator: json['fieldSeparator'] as String? ?? '|',
      recordSeparator: json['recordSeparator'] as String? ?? ';',
      bracketConditions: (json['bracketConditions'] as List? ?? [])
          .whereType<Map>()
          .map(
            (value) => ConditionalBracketCondition.fromJson(
              Map<String, dynamic>.from(value),
            ),
          )
          .toList(growable: false),
      bracketConditionMode: ConditionalMatchMode.values.byName(
        json['bracketConditionMode'] as String? ??
            ConditionalMatchMode.any.name,
      ),
      conditionalText: json['conditionalText'] as String? ?? '',
      replacementRules: (json['replacementRules'] as List? ?? [])
          .whereType<Map>()
          .map(
            (value) =>
                TextReplacementRule.fromJson(Map<String, dynamic>.from(value)),
          )
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
    'expression': expression,
    if (headerOverride != null) 'headerOverride': headerOverride,
    'textType': textType,
    'formatOption': formatOption,
    'caseFormat': caseFormat,
    'nullFallbackOption': nullFallbackOption,
    'customNullFallbackText': customNullFallbackText,
    if (nestedNamespace != null) 'nestedNamespace': nestedNamespace,
    'nestedFields': nestedFields,
    if (nestedFieldHeaders.isNotEmpty) 'nestedFieldHeaders': nestedFieldHeaders,
    'nestedMode': nestedMode.name,
    'listMode': listMode.name,
    'indexedHeaderStyle': indexedHeaderStyle.name,
    'fieldSeparator': fieldSeparator,
    'recordSeparator': recordSeparator,
    'bracketConditions': bracketConditions
        .map((condition) => condition.toJson())
        .toList(),
    'bracketConditionMode': bracketConditionMode.name,
    if (conditionalText.isNotEmpty) 'conditionalText': conditionalText,
    if (replacementRules.isNotEmpty)
      'replacementRules': replacementRules
          .map((rule) => rule.toJson())
          .toList(),
  };
}

/// A complete, versioned configuration for one record export.
/// Maximum length, in characters, of a preset or template description.
const int kDescriptionMaxLength = 80;

class ExportPresetModel {
  const ExportPresetModel({
    required this.recordType,
    required this.specimenRecordType,
    required this.headerFormat,
    required this.mappings,
    this.description = '',
    this.schemaVersion = recordExportPresetSchemaVersion,
  });

  final int schemaVersion;
  final RecordType recordType;
  final SpecimenRecordType specimenRecordType;
  final ExportHeaderFormat headerFormat;
  final List<ExportFieldMapping> mappings;

  /// Optional short note shown in the preset list; blank when never set.
  final String description;

  factory ExportPresetModel.empty() => const ExportPresetModel(
    recordType: RecordType.specimenRecord,
    specimenRecordType: SpecimenRecordType.allTaxa,
    headerFormat: ExportHeaderFormat.tableFieldName,
    mappings: [],
  );

  factory ExportPresetModel.fromJson(Map<String, dynamic> json) {
    final schemaVersion = json['schemaVersion'] as int?;
    if (!_supportedRecordExportPresetSchemaVersions.contains(schemaVersion)) {
      throw const FormatException('Unsupported record export preset schema.');
    }
    return ExportPresetModel(
      schemaVersion: recordExportPresetSchemaVersion,
      recordType: parseRecordType(json['recordType'] as String?),
      specimenRecordType: parseSpecimenRecordType(
        json['specimenRecordType'] as String?,
      ),
      headerFormat: ExportHeaderFormat.values.byName(
        json['headerFormat'] as String? ??
            ExportHeaderFormat.tableFieldName.name,
      ),
      mappings: (json['mappings'] as List? ?? [])
          .map(
            (value) => ExportFieldMapping.fromJson(
              Map<String, dynamic>.from(value as Map),
            ),
          )
          .toList(growable: false),
      description: json['description'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'recordType': recordTypeToString(recordType),
    'specimenRecordType': specimenRecordType.name,
    'headerFormat': headerFormat.name,
    'mappings': mappings.map((mapping) => mapping.toJson()).toList(),
    if (description.isNotEmpty) 'description': description,
  };
}

/// [SpecimenRecordType] for a persisted enum name.
///
/// v22 renamed `arthropods` to `invertebrates`, and the separate mammal
/// choices (`generalMammals`, `bats`, `allMammals`) became `mammals`. Parsing
/// rather than `values.byName` keeps an older preset loading instead of
/// throwing, which would discard the whole preset rather than one field.
SpecimenRecordType parseSpecimenRecordType(String? value) {
  if (value == null) return SpecimenRecordType.allTaxa;
  if (value == 'arthropods') return SpecimenRecordType.invertebrates;
  if (const {'generalMammals', 'bats', 'allMammals'}.contains(value)) {
    return SpecimenRecordType.mammals;
  }
  for (final type in SpecimenRecordType.values) {
    if (type.name == value) return type;
  }
  return SpecimenRecordType.allTaxa;
}

RecordType parseRecordType(String? value) {
  if (value == null) return RecordType.specimenRecord;
  if (value == 'specimen') return RecordType.specimenRecord;
  // v26 renamed parasites to symbionts.
  if (value == 'parasites') return RecordType.symbionts;
  for (final val in RecordType.values) {
    if (val.name == value) return val;
  }
  return RecordType.specimenRecord;
}

String recordTypeToString(RecordType type) {
  if (type == RecordType.specimenRecord) {
    return 'specimen';
  }
  return type.name;
}
