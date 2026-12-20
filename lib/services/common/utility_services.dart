import 'package:nahpu/services/database/collevent_queries.dart';
import 'package:nahpu/services/database/coordinate_queries.dart';
import 'package:nahpu/services/database/specimen_queries.dart';
import 'package:nahpu/services/common/io_services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/database/site_queries.dart';
import 'package:nahpu/services/database/symbiont_queries.dart';
import 'package:nahpu/services/settings/controlled_vocabulary_services.dart';
import 'package:nahpu/services/localization/invariant_formats.dart';

enum DatabaseMatchMode { appendMissing, overrideAll }

class UtilityServices extends AppServices {
  const UtilityServices({required super.ref});

  Future<List<String>> getDistinctOptions(String prefKey) async {
    switch (prefKey) {
      case siteTypePrefKey:
        return await SiteQuery(dbAccess).getDistinctSiteTypes();
      case habitatTypePrefKey:
        return await SiteQuery(dbAccess).getDistinctHabitatTypes();
      case depositionalContinentalSubtypePrefKey:
        return await SiteQuery(
          dbAccess,
        ).getDistinctDepositionalContinentalSubtypes();
      case depositionalMarineSubtypePrefKey:
        return await SiteQuery(
          dbAccess,
        ).getDistinctDepositionalMarineSubtypes();
      case standardPreservationTypePrefKey:
        return await SiteQuery(dbAccess).getDistinctStandardPreservationTypes();
      case datumPrefKey:
        return await CoordinateQuery(dbAccess).getDistinctDatums();
      case collMethodPrefKey:
        return await CollMethodQuery(dbAccess).getDistinctMethods();
      case collMethodPaleoPrefKey:
        return await CollMethodQuery(dbAccess).getDistinctMethods();
      case collRolePrefKey:
        return await CollPersonnelQuery(dbAccess).getDistinctRoles();
      case specimenTypePrefKey:
        return await SpecimenPartQuery(dbAccess).getDistinctTypes();
      case treatmentPrefKey:
        return await SpecimenPartQuery(dbAccess).getDistinctTreatments();
      case conditionPrefKey:
        return await SpecimenQuery(dbAccess).getDistinctConditions();
      case symbiontInteractionTypePrefKey:
        return await SymbiontQuery(dbAccess).getDistinctInteractionTypes();
      case symbiontCategoryPrefKey:
        return await SymbiontQuery(dbAccess).getDistinctCategories();
      case symbiontDetectionMethodPrefKey:
        return await SymbiontQuery(dbAccess).getDistinctDetectionMethods();
      case symbiontPreparationMethodPrefKey:
        return await SymbiontQuery(dbAccess).getDistinctPreparationMethods();
      case preparationHistoryMethodPrefKey:
        return await PreparationHistoryQuery(dbAccess).getDistinctMethods();
      case symbiontAnatomicalLocationPrefKey:
        return await SymbiontQuery(dbAccess).getDistinctAnatomicalLocations();
      case symbiontStoragePrefKey:
        return await SymbiontQuery(dbAccess).getDistinctStorageValues();
      case symbiontTreatmentPrefKey:
        return await SymbiontQuery(dbAccess).getDistinctTreatments();
      default:
        return [];
    }
  }

  Future<void> getAllOptions(String prefKey) async {
    await matchDatabaseOptions(prefKey, mode: DatabaseMatchMode.overrideAll);
  }

  Future<void> matchDatabaseOptions(
    String prefKey, {
    required DatabaseMatchMode mode,
  }) async {
    List<String> data = await getDistinctOptions(prefKey);
    final settings = ref.read(userConfigSettingsServiceProvider);

    if (mode == DatabaseMatchMode.overrideAll) {
      final options = data.isEmpty ? getDefaultOptionsList(prefKey) : data;
      await settings.replaceOptions(prefKey, options);
    } else {
      final configured = await settings.loadOptions(
        prefKey,
        getDefaultOptionsList(prefKey),
      );
      await settings.replaceOptions(
        prefKey,
        mergeVocabularyOptions(configured, data),
      );
    }
    _invalidateOptions(prefKey);
  }

  Future<void> addOption(String prefKey, String option) async {
    await ref
        .read(userConfigSettingsServiceProvider)
        .addOption(prefKey, option);
    _invalidateOptions(prefKey);
  }

  Future<void> removeOption(
    BuildContext context,
    String prefKey,
    String option,
  ) async {
    List<String> distinctOptions = await getDistinctOptions(prefKey);
    if (distinctOptions.contains(option)) {
      final tableField = _getTableField(prefKey);
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Cannot Delete Value'),
            content: Text(
              'The value "$option" is used in "$tableField". '
              'You cannot delete it because it is already used in '
              'the database.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
      return;
    }

    await ref
        .read(userConfigSettingsServiceProvider)
        .removeOption(prefKey, option);
    _invalidateOptions(prefKey);
  }

  Future<void> removeAllOptions(String prefKey) async {
    await ref.read(userConfigSettingsServiceProvider).clearOptions(prefKey);
    _invalidateOptions(prefKey);
  }

  void _invalidateOptions(String prefKey) {
    ref.invalidate(userDefinedFieldProvider(prefKey));
  }

  String _getTableField(String prefKey) {
    switch (prefKey) {
      case siteTypePrefKey:
        return 'site::type';
      case habitatTypePrefKey:
        return 'site::habitat';
      case depositionalContinentalSubtypePrefKey:
        return 'fossilSite::depositionalContinent';
      case depositionalMarineSubtypePrefKey:
        return 'fossilSite::depositionalMarine';
      case standardPreservationTypePrefKey:
        return 'fossilSite::standardPreservationType';
      case datumPrefKey:
        return 'coordinate::datum';
      case collMethodPrefKey:
        return 'collMethod::method';
      case collMethodPaleoPrefKey:
        return 'collMethod::method';
      case collRolePrefKey:
        return 'collPersonnel::role';
      case specimenTypePrefKey:
        return 'specimenPart::type';
      case treatmentPrefKey:
        return 'specimenPart::treatment';
      case conditionPrefKey:
        return 'specimen::condition';
      case symbiontInteractionTypePrefKey:
        return 'symbiont::interactionType';
      case symbiontCategoryPrefKey:
        return 'symbiont::category';
      case symbiontDetectionMethodPrefKey:
        return 'symbiont::detectionMethod';
      case symbiontPreparationMethodPrefKey:
        return 'symbiont::preparationMethod';
      case preparationHistoryMethodPrefKey:
        return 'preparationHistory::preparationMethod';
      case symbiontAnatomicalLocationPrefKey:
        return 'symbiont::anatomicalLocation';
      case symbiontStoragePrefKey:
        return 'symbiont::storage';
      case symbiontTreatmentPrefKey:
        return 'symbiont::treatment';
      default:
        return 'unknown::field';
    }
  }
}

String get listTileSeparator => " · ";

int getCrossAxisCount(double screenWidth, int elementSize) {
  int crossAxisCount = 1;
  double safeWidth = screenWidth - 48;
  while (safeWidth > elementSize) {
    crossAxisCount++;
    safeWidth -= elementSize;
  }
  return crossAxisCount;
}

String getSystemDateTime() {
  DateTime currentDate = DateTime.now();
  return InvariantFormats.timestamp.format(currentDate);
}

({String date, String time}) parseDate(String? date) {
  if (date == null) return (date: '', time: '');

  DateTime? parsedDate = DateTime.tryParse(date);

  if (parsedDate == null) return (date: '', time: '');

  String formattedDate = DateFormat.yMMMMd().format(parsedDate);
  String formattedTime = DateFormat.jm().format(parsedDate);
  return (date: formattedDate, time: formattedTime);
}

extension TimeOfDayFormatter on TimeOfDay {
  String toTimeStd() {
    final hour = this.hour.toString().padLeft(2, '0');
    final minute = this.minute.toString().padLeft(2, '0');
    final second = '00';
    return '$hour:$minute:$second';
  }

  String toTimeDisplay() {
    final hour = hourOfPeriod.toString();
    final minute = this.minute.toString().padLeft(2, '0');
    final amPM = period.name.toUpperCase();
    return '$hour:$minute $amPM';
  }
}

// Given a datetime, format it for display to the user (yMMMd)
String dateTimeToDateDisplay(DateTime? inputDateTime) {
  if (inputDateTime == null) return '';
  return DateFormat.yMMMd().format(inputDateTime);
}

// Given a TimeOfDay, format it for display to the user (h:m a)
String timeOfDayToTimeDisplay(TimeOfDay? inputTimeOfDay) {
  if (inputTimeOfDay == null) return '';
  return inputTimeOfDay.toTimeDisplay();
}

// Given a datetime, format it for storage (yyyy-MM-dd)
String dateTimeToDateStd(DateTime? inputDateTime) {
  if (inputDateTime == null) return '';
  return InvariantFormats.date.format(inputDateTime);
}

// Given a TimeOfDay, format it for storage (h:m:s)
String timeOfDayToTimeStd(TimeOfDay? inputTimeOfDay) {
  if (inputTimeOfDay == null) return '';
  return inputTimeOfDay.toTimeStd();
}

// Given a date string in the standard storage format (yyyy-MM-dd)
// return a string in the standard display format (yMMMd)
String? dateStdToDateDisplay(String? inputDateString) {
  if (inputDateString == null) return '';
  DateTime? parsedDate = InvariantFormats.date.tryParse(inputDateString);
  if (parsedDate == null) return '';
  return DateFormat.yMMMd().format(parsedDate);
}

// Given a time string in the standard storage format (H:m:s)
// return a string in the standard display format (h:m a), assuming a local timezone
String? timeStdToTimeDisplay(String? inputTimeString) {
  if (inputTimeString == null) return '';
  DateTime? parsedTime = InvariantFormats.time.tryParse(inputTimeString);
  if (parsedTime == null) return '';
  return TimeOfDay.fromDateTime(parsedTime).toTimeDisplay();
}

// Given a date string in the standard format (yyyy-MM-dd) return a DateTime
DateTime? dateStdToDateTime(String? inputDateString) {
  if (inputDateString == null) return null;
  return InvariantFormats.date.tryParse(inputDateString);
}

// Given a time string in the standard storage format (H:m:s)
// return a TimeOfDay, assuming a local timezone
TimeOfDay? timeStdToTimeOfDay(String? inputTimeString) {
  if (inputTimeString == null) return null;
  DateTime? parsedTime = InvariantFormats.time.tryParse(inputTimeString);
  if (parsedTime == null) return null;
  return TimeOfDay.fromDateTime(parsedTime);
}

// Insert only unique values
List<String> getDistinctList(List<String?> list) {
  // Get unique value and remove empty string
  List<String> newList = list
      .toSet()
      .toList()
      .map((e) => e ?? '')
      .where((element) => element.isNotEmpty)
      .toList();

  return newList;
}

bool isListContains(List<String> list, String value) {
  return list.any((e) => e.toLowerCase() == value.toLowerCase());
}

enum TextCaseFmt { anyCase, sentenceCase, titleCase, upperCase, lowerCase }

extension StringExtension on String {
  String toSentenceCase() {
    try {
      return '${this[0].toUpperCase()}${substring(1).toLowerCase()}';
    } catch (e) {
      return '';
    }
  }

  /// Replace any "|", ";", "/", "," with middot "·"
  String toCommonName() {
    final spacedMiddot = ' · ';
    return replaceAll('|', spacedMiddot)
        .replaceAll(';', spacedMiddot)
        .replaceAll('/', spacedMiddot)
        .replaceAll(',', spacedMiddot);
  }

  String toTitleCase() {
    try {
      return split(' ').map((word) => word.toSentenceCase()).join(' ');
    } catch (e) {
      return '';
    }
  }

  String toTextCaseFmt(TextCaseFmt textCaseFmt) {
    switch (textCaseFmt) {
      case TextCaseFmt.anyCase:
        return this;
      case TextCaseFmt.sentenceCase:
        return toSentenceCase();
      case TextCaseFmt.titleCase:
        return toTitleCase();
      case TextCaseFmt.lowerCase:
        return toLowerCase();
      case TextCaseFmt.upperCase:
        return toUpperCase();
    }
  }
}

extension NullableStringExtension on String? {
  bool isContain(String value) {
    if (this == null || this!.isEmpty) {
      return false;
    }

    return this!.toLowerCase().contains(value.toLowerCase());
  }

  bool isMatch(String value) {
    if (this == null || this!.isEmpty) {
      return false;
    }
    return this!.toLowerCase() == value.toLowerCase();
  }

  bool isMatchExact(String value) {
    if (this == null || this!.isEmpty) {
      return false;
    }

    return this! == value;
  }
}

List<bool> checkListNumberContinuous(List<int> listNum) {
  List<bool> result = [];
  for (int i = 0; i < listNum.length - 1; i++) {
    if (listNum[i] + 1 == listNum[i + 1]) {
      result.add(true);
    } else {
      result.add(false);
    }
  }
  return result;
}

extension DoubleExtension on double {
  String truncateZero() {
    if (toString().endsWith('.0')) {
      // Remove trailing .0
      return toString().substring(0, toString().length - 2);
    } else {
      return toString();
    }
  }

  /// Truncate trailing zeros if exist in a decimal number.
  /// Otherwise, return the number as is.
  /// [fractionDigits] is the number of digits after the decimal point.
  String truncateZeroFixed(int fractionDigits) {
    if (toString().endsWith('.0')) {
      // Remove trailing .0
      return toStringAsFixed(
        fractionDigits,
      ).substring(0, toString().length - 2);
    } else {
      return toStringAsFixed(fractionDigits);
    }
  }
}
