import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/services/types/symbionts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nahpu/services/common/utility_services.dart';
import 'package:nahpu/services/types/events.dart';
import 'package:nahpu/services/types/sites.dart';
import 'package:nahpu/services/types/export.dart';
import 'package:nahpu/services/types/map_layers.dart';
import 'package:nahpu/services/providers/map_renderer.dart';
import 'package:nahpu/services/types/project_tools.dart';
import 'package:nahpu/services/settings/user_config_settings_service.dart';
import 'package:nahpu/services/settings/bundled_preset_service.dart';
import 'package:nahpu/src/rust/api/config.dart' as rust_config;

// App settings keys (UI/Device states)
// Used for keeping track of user preferences and app states
// Not required for research reproducibility. Cannot be exported/imported.
// Internally, we call it `App Settings`
const String themeModePrefKey = 'themeMode';
const String catalogFmtPrefKey = 'catalogFmt';
const String spatialBasemapStylePrefKey = 'spatialBasemapStyle';
const String fieldIdModeDefaultMigratedPrefKey = 'fieldIdModeDefaultMigrated';
const String symbiontVocabularyDefaultsSeededPrefKey =
    'symbiontVocabularyDefaultsSeeded';

/// The UI language code, kept apart from [regionalFormatPrefKey] so labels
/// and date formats can differ. Missing follows the device.
const String appLanguagePrefKey = 'appLanguage';

/// The intl locale for on-screen dates and numbers. Missing matches the
/// UI language.
const String regionalFormatPrefKey = 'regionalFormat';

/// Prefix for the per-viewer record sort. Each record viewer stores its own
/// field and direction, so sorting sites does not reorder specimens.
const String recordSortPrefKey = 'recordSort';

/// Whether the data table saves each edit as it is committed.
const String dataTableAutoSavePrefKey = 'dataTableAutoSave';

/// The tools shown in the project dashboard dock, by [ProjectTool] name.
const String projectToolsPrefKey = 'projectTools';

/// The [ProjectTool.listVersion] a saved tool list was last migrated to.
const String projectToolsVersionPrefKey = 'projectToolsVersion';

/// The tissue check setup: target field, value, box layout, and box number.
const String tissueCheckPrefKey = 'tissueCheck';

// User Configs keys (Project-level settings)
// User defined fields, formats, presets, and other user-configured fields.
// Required for research reproducibility. Can be exported/imported.
// Internally, we call it `User Configs`
const String siteTypePrefKey = 'siteTypes';
const String siteTypeFmtPrefKey = 'siteTypeFmt';
const String habitatTypePrefKey = 'habitatTypes';
const String habitatTypeFmtPrefKey = 'habitatTypeFmt';
const String siteGeographyFieldsPrefKey = 'siteGeographyFields';
const String depositionalContinentalSubtypePrefKey =
    'depositionalContinentalSubtypes';
const String depositionalContinentalSubtypeFmtPrefKey =
    'depositionalContinentalSubtypeFmt';
const String depositionalMarineSubtypePrefKey = 'depositionalMarineSubtypes';
const String depositionalMarineSubtypeFmtPrefKey =
    'depositionalMarineSubtypeFmt';
const String standardPreservationTypePrefKey = 'standardPreservationTypes';
const String standardPreservationTypeFmtPrefKey = 'standardPreservationTypeFmt';
const String datumPrefKey = 'datums';
const String datumFmtPrefKey = 'datumFmt';
const String collMethodPrefKey = 'collEventMethods';
const String collMethodFmtPrefKey = 'collEventMethodFmt';
const String collMethodPaleoPrefKey = 'collPaleoEventMethods';
const String collMethodPaleoFmtPrefKey = 'collPaleoEventMethodFmt';
const String collActivityPrefKey = 'collEventActivities';
const String collActivityFmtPrefKey = 'collEventActivityFmt';
const String collRolePrefKey = 'collPersonnelRoles';
const String collRoleFmtPrefKey = 'collPersonnelRoleFmt';
const String environmentalDataFieldsPrefKey = 'environmentalDataFields';
const String specimenTypePrefKey = 'specimenTypes';
const String specimenTypeFmtPrefKey = 'specimenTypeFmt';
const String treatmentPrefKey = 'specimenTreatment';
const String treatmentFmtPrefKey = 'treatmentFmt';
const String conditionPrefKey = 'specimenConditions';
const String conditionFmtPrefKey = 'conditionFmt';
const String specimenSexPrefKey = 'specimenSexes';
const String idMethodPrefKey = 'idMethods';
const String idMethodFmtPrefKey = 'idMethodFmt';
const String lifeStagePrefKey = 'lifeStages';
const String lifeStageFmtPrefKey = 'lifeStageFmt';
const String fieldIdModePrefKey = 'fieldIdMode';
const String projectFieldIdAutoIncrementPrefKey = 'projectFieldIdAutoIncrement';
const String symbiontIdPrefixPrefKey = 'symbiontIdPrefix';
const String symbiontIdNumberPrefKey = 'symbiontIdNumber';
const String symbiontCategoryPrefKey = 'symbiontCategories';
const String symbiontCategoryFmtPrefKey = 'symbiontCategoryFmt';
const String symbiontInteractionTypePrefKey = 'symbiontInteractionTypes';
const String symbiontInteractionTypeFmtPrefKey = 'symbiontInteractionTypeFmt';
const String symbiontDetectionMethodPrefKey = 'symbiontDetectionMethods';
const String symbiontDetectionMethodFmtPrefKey = 'symbiontDetectionMethodFmt';
const String preparationHistoryMethodPrefKey = 'preparationHistoryMethods';
const String preparationHistoryMethodFmtPrefKey = 'preparationHistoryMethodFmt';
const String symbiontPreparationMethodPrefKey = 'symbiontPreparationMethods';
const String symbiontPreparationMethodFmtPrefKey =
    'symbiontPreparationMethodFmt';
const String symbiontAnatomicalLocationPrefKey = 'symbiontAnatomicalLocations';
const String symbiontAnatomicalLocationFmtPrefKey =
    'symbiontAnatomicalLocationFmt';
const String symbiontStoragePrefKey = 'symbiontStorage';
const String symbiontStorageFmtPrefKey = 'symbiontStorageFmt';
const String symbiontTreatmentPrefKey = 'symbiontTreatments';
const String symbiontTreatmentFmtPrefKey = 'symbiontTreatmentFmt';

// Document Export settings
// User-configurable export presets and PDF document settings.
const String exportPresetPrefKey = 'exportPresets';

final settingProvider = Provider<SharedPreferences>((ref) {
  return throw UnimplementedError();
});

/// The data table's auto-save choice, kept on this device. Off by default,
/// so edits wait for Save until the user opts in.
final dataTableAutoSaveProvider =
    NotifierProvider<DataTableAutoSaveNotifier, bool>(
      DataTableAutoSaveNotifier.new,
    );

class DataTableAutoSaveNotifier extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(settingProvider).getBool(dataTableAutoSavePrefKey) ?? false;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(settingProvider).setBool(dataTableAutoSavePrefKey, value);
  }
}

/// The tools shown in the project dashboard dock, kept on this device.
/// Never edited means [ProjectTool.defaults].
final projectToolsProvider =
    NotifierProvider<ProjectToolsNotifier, List<ProjectTool>>(
      ProjectToolsNotifier.new,
    );

class ProjectToolsNotifier extends Notifier<List<ProjectTool>> {
  @override
  List<ProjectTool> build() {
    final prefs = ref.watch(settingProvider);
    final saved = prefs.getStringList(projectToolsPrefKey);
    final tools = ProjectTool.decode(saved);
    final version = prefs.getInt(projectToolsVersionPrefKey) ?? 0;
    if (saved == null || version >= ProjectTool.listVersion) return tools;
    final migrated = ProjectTool.migrate(tools, from: version);
    // Saves once, so a tool the user turns off later stays off.
    Future.microtask(() => set(migrated));
    return migrated;
  }

  Future<void> setEnabled(ProjectTool tool, bool isEnabled) async {
    await set(
      isEnabled ? [...state, tool] : state.where((e) => e != tool).toList(),
    );
  }

  Future<void> set(Iterable<ProjectTool> tools) async {
    state = ProjectTool.sortTools(tools);
    final prefs = ref.read(settingProvider);
    await prefs.setStringList(projectToolsPrefKey, ProjectTool.encode(state));
    await prefs.setInt(projectToolsVersionPrefKey, ProjectTool.listVersion);
  }

  Future<void> reset() async {
    state = ProjectTool.defaults;
    await ref.read(settingProvider).remove(projectToolsPrefKey);
  }
}

final userConfigSettingsServiceProvider = Provider<UserConfigSettingsService>(
  (ref) => const UserConfigSettingsService(),
);

final themeSettingProvider = AsyncNotifierProvider<ThemeSetting, ThemeMode>(
  ThemeSetting.new,
);

class ThemeSetting extends AsyncNotifier<ThemeMode> {
  Future<ThemeMode> _fetchSetting() async {
    final prefs = ref.watch(settingProvider);
    final savedTheme = prefs.getString(themeModePrefKey);

    // Set to default system theme if no setting is found
    final ThemeMode currentTheme = _matchThemeMode(savedTheme);
    if (savedTheme == null) {
      await prefs.setString(
        themeModePrefKey,
        _matchThemeModeToString(currentTheme),
      );
    }

    return currentTheme;
  }

  @override
  Future<ThemeMode> build() async {
    return await _fetchSetting();
  }

  Future<void> setTheme(String mode) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      String value = mode.toLowerCase();
      final prefs = ref.watch(settingProvider);
      final themeMode = _matchThemeMode(value);
      await prefs.setString(themeModePrefKey, value);
      return themeMode;
    });
  }

  ThemeMode _matchThemeMode(String? savedTheme) {
    if (savedTheme != null) {
      switch (savedTheme) {
        case 'dark':
          return ThemeMode.dark;
        case 'light':
          return ThemeMode.light;
        case 'system':
          return ThemeMode.system;
      }
    }
    return ThemeMode.system;
  }

  String _matchThemeModeToString(ThemeMode theme) {
    switch (theme) {
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.light:
        return 'light';
      case ThemeMode.system:
        return 'system';
    }
  }
}

final spatialBasemapStyleProvider =
    AsyncNotifierProvider<SpatialBasemapStyleSetting, SpatialBasemapStyle>(
      SpatialBasemapStyleSetting.new,
    );

class SpatialBasemapStyleSetting extends AsyncNotifier<SpatialBasemapStyle> {
  @override
  Future<SpatialBasemapStyle> build() async {
    final prefs = ref.watch(settingProvider);
    final saved = prefs.getString(spatialBasemapStylePrefKey);
    final style = availableBasemapStyles(
      usesFlutterMap: !mapLibreIsExpected,
    ).where((candidate) => candidate.name == saved).firstOrNull;
    final resolved = style ?? SpatialBasemapStyle.automatic;
    if (style == null) {
      await prefs.setString(spatialBasemapStylePrefKey, resolved.name);
    }
    return resolved;
  }

  Future<void> setStyle(SpatialBasemapStyle style) async {
    final prefs = ref.read(settingProvider);
    await prefs.setString(spatialBasemapStylePrefKey, style.name);
    state = AsyncValue.data(style);
  }
}

List<String> getDefaultOptionsList(String prefKey) {
  switch (prefKey) {
    case habitatTypePrefKey:
      return defaultHabitatTypes;
    case siteTypePrefKey:
      return defaultSiteTypes;
    case siteGeographyFieldsPrefKey:
      return defaultVisibleSiteGeographyFields;
    case depositionalContinentalSubtypePrefKey:
      return defaultDepositionalContinentalSubtypes;
    case depositionalMarineSubtypePrefKey:
      return defaultDepositionalMarineSubtypes;
    case standardPreservationTypePrefKey:
      return defaultStandardPreservationTypes;
    case datumPrefKey:
      return defaultDatums;
    case collMethodPrefKey:
      return defaultCollMethods;
    case collMethodPaleoPrefKey:
      return defaultPaleoCollMethods;
    case collActivityPrefKey:
      return defaultCollActivities;
    case collRolePrefKey:
      return defaultCollRoles;
    case environmentalDataFieldsPrefKey:
      return defaultVisibleEnvironmentalDataFields;
    case specimenTypePrefKey:
      return defaultSpecimenType;
    case treatmentPrefKey:
      return defaultTreatment;
    case conditionPrefKey:
      return defaultCondition;
    case specimenSexPrefKey:
      return defaultSpecimenSexLabels;
    case idMethodPrefKey:
      return defaultIdMethods;
    case lifeStagePrefKey:
      return defaultLifeStages;
    case symbiontCategoryPrefKey:
      return defaultSymbiontCategories;
    case symbiontInteractionTypePrefKey:
      return defaultSymbiontInteractionTypes;
    case symbiontDetectionMethodPrefKey:
      return defaultSymbiontDetectionMethods;
    case symbiontPreparationMethodPrefKey:
      return defaultSymbiontPreparationMethods;
    case preparationHistoryMethodPrefKey:
      return defaultPreparationMethod;
    case symbiontAnatomicalLocationPrefKey:
      return defaultSymbiontAnatomicalLocations;
    case symbiontStoragePrefKey:
      return defaultSymbiontStorage;
    case symbiontTreatmentPrefKey:
      return defaultSymbiontTreatments;
    default:
      return [];
  }
}

// App-wide settings notifiers are kept alive, like [themeSettingProvider].
// They are written by one-off `ref.read`s from transient screens such as the
// create-project wizard; auto-disposing them tears the notifier down between
// the read and the write, leaving `set` running on a disposed Ref.
final catalogFmtNotifierProvider =
    AsyncNotifierProvider<CatalogFmtNotifier, CatalogFmt>(
      CatalogFmtNotifier.new,
    );

class CatalogFmtNotifier extends AsyncNotifier<CatalogFmt> {
  Future<CatalogFmt> _fetchSetting() async {
    final prefs = ref.watch(settingProvider);
    final savedFmt = prefs.getString(catalogFmtPrefKey);

    // Set to default general mammals if no setting is found
    final CatalogFmt currentFmt = matchTaxonGroupToCatFmt(savedFmt);
    if (savedFmt == null) {
      await prefs.setString(
        catalogFmtPrefKey,
        matchCatFmtToTaxonGroup(currentFmt),
      );
    }

    return currentFmt;
  }

  @override
  FutureOr<CatalogFmt> build() async {
    return await _fetchSetting();
  }

  Future<void> set(CatalogFmt fmt) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final prefs = ref.watch(settingProvider);
      final value = prefs.getString(catalogFmtPrefKey);
      final setFmt = matchTaxonGroupToCatFmt(value);
      if (setFmt == fmt) return fmt;
      await prefs.setString(catalogFmtPrefKey, matchCatFmtToTaxonGroup(fmt));
      return fmt;
    });
  }
}

final userDefinedFieldProvider = FutureProvider.family
    .autoDispose<List<String>, String>((ref, prefKey) {
      return ref
          .watch(userConfigSettingsServiceProvider)
          .loadOptions(prefKey, getDefaultOptionsList(prefKey));
    });

final textCaseFmtProvider = FutureProvider.family
    .autoDispose<TextCaseFmt, String>((ref, prefKey) async {
      final defaultFormat = prefKey == conditionFmtPrefKey
          ? TextCaseFmt.sentenceCase
          : TextCaseFmt.anyCase;
      final format = await ref
          .watch(userConfigSettingsServiceProvider)
          .loadTextCaseFormat(prefKey, defaultFormat.name);
      return TextCaseFmt.values.byName(format);
    });

final fieldIdModeNotifierProvider =
    AsyncNotifierProvider<FieldIdModeNotifier, FieldIdMode>(
      FieldIdModeNotifier.new,
    );

class FieldIdModeNotifier extends AsyncNotifier<FieldIdMode> {
  Future<FieldIdMode> _fetchSettings() async {
    // Read the preferences before the first await, so the fetch never reaches
    // for `ref` across an async gap.
    final prefs = ref.watch(settingProvider);
    final fieldIdModeString = await rust_config.getUserConfigString(
      key: fieldIdModePrefKey,
    );

    final fieldIdMode = FieldIdMode.values.byName(
      fieldIdModeString ?? FieldIdMode.personnel.name,
    );
    final defaultMigrated =
        prefs.getBool(fieldIdModeDefaultMigratedPrefKey) ?? false;
    if (!defaultMigrated) {
      await prefs.setBool(fieldIdModeDefaultMigratedPrefKey, true);
      if (fieldIdModeString == null || fieldIdMode == FieldIdMode.project) {
        await rust_config.setUserConfigString(
          key: fieldIdModePrefKey,
          value: FieldIdMode.personnel.name,
        );
        return FieldIdMode.personnel;
      }
    }
    if (fieldIdModeString == null) {
      await rust_config.setUserConfigString(
        key: fieldIdModePrefKey,
        value: FieldIdMode.personnel.name,
      );
    }

    return fieldIdMode;
  }

  @override
  Future<FieldIdMode> build() async {
    return await _fetchSettings();
  }

  Future<void> set(FieldIdMode mode) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final fieldIdModeString = await rust_config.getUserConfigString(
        key: fieldIdModePrefKey,
      );
      final setFieldIdMode = FieldIdMode.values.byName(
        fieldIdModeString ?? FieldIdMode.personnel.name,
      );

      if (setFieldIdMode == mode) return mode;

      await rust_config.setUserConfigString(
        key: fieldIdModePrefKey,
        value: mode.name,
      );
      return mode;
    });
  }
}

final projectFieldIdAutoIncrementProvider =
    AsyncNotifierProvider<ProjectFieldIdAutoIncrementNotifier, bool>(
      ProjectFieldIdAutoIncrementNotifier.new,
    );

class ProjectFieldIdAutoIncrementNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final value = await rust_config.getUserConfigString(
      key: projectFieldIdAutoIncrementPrefKey,
    );
    if (value == null) {
      await rust_config.setUserConfigString(
        key: projectFieldIdAutoIncrementPrefKey,
        value: false.toString(),
      );
      return false;
    }
    return value == true.toString();
  }

  Future<void> set(bool value) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await rust_config.setUserConfigString(
        key: projectFieldIdAutoIncrementPrefKey,
        value: value.toString(),
      );
      return value;
    });
  }
}

final exportPresetNotifierProvider =
    AsyncNotifierProvider.autoDispose<
      ExportPresetNotifier,
      Map<String, ExportPresetModel>
    >(ExportPresetNotifier.new);

class ExportPresetNotifier
    extends AsyncNotifier<Map<String, ExportPresetModel>> {
  static const _presetPayloadKey = '__nahpu_record_export_preset_v2__';

  Future<Map<String, ExportPresetModel>> _fetchSettings() async {
    final presets = await rust_config.getAllRecordExportPresets();
    final Map<String, ExportPresetModel> mapped = {};
    final legacyPresetNames = <String>[];
    for (var entry in presets) {
      final preset = _mapConfigToModel(entry.preset);
      if (preset == null) {
        legacyPresetNames.add(entry.name);
      } else {
        mapped[entry.name] = preset;
      }
    }
    // v1 presets do not have the required record type and mapping metadata.
    // Remove them deliberately rather than silently treating them as specimen
    // presets with guessed behavior.
    for (final name in legacyPresetNames) {
      await rust_config.deleteRecordExportPreset(name: name);
    }
    return mapped;
  }

  @override
  Future<Map<String, ExportPresetModel>> build() async {
    return await _fetchSettings();
  }

  Future<void> savePreset(String name, ExportPresetModel preset) async {
    try {
      await rust_config.setRecordExportPreset(
        name: name,
        preset: toConfig(preset),
      );
      final current = state.asData?.value ?? await _fetchSettings();
      state = AsyncValue.data({...current, name: preset});
    } on Object catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
      rethrow;
    }
  }

  Future<void> deletePreset(String name) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await rust_config.deleteRecordExportPreset(name: name);
      return await _fetchSettings();
    });
  }

  /// Renames a preset without risking deletion before its replacement exists.
  ///
  /// redb does not currently expose a transactional rename operation, so write
  /// the replacement first and delete the old key only after that succeeds.
  Future<void> renamePreset(
    String previousName,
    String nextName,
    ExportPresetModel preset,
  ) async {
    if (previousName == nextName) {
      await savePreset(nextName, preset);
      return;
    }

    final current = state.asData?.value ?? await _fetchSettings();
    if (current.containsKey(nextName)) {
      throw StateError('A preset named "$nextName" already exists.');
    }

    try {
      await rust_config.setRecordExportPreset(
        name: nextName,
        preset: toConfig(preset),
      );
      await rust_config.deleteRecordExportPreset(name: previousName);
      state = AsyncValue.data(
        {...current}
          ..remove(previousName)
          ..[nextName] = preset,
      );
    } on Object catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
      rethrow;
    }
  }

  ExportPresetModel? _mapConfigToModel(rust_config.ConfigExportPreset config) {
    final payload = config.fields[_presetPayloadKey];
    if (payload == null) return null;
    try {
      return ExportPresetModel.fromJson(
        Map<String, dynamic>.from(jsonDecode(payload) as Map),
      );
    } on FormatException {
      return null;
    } on Object {
      return null;
    }
  }

  /// The stored form of [model], shared with the bundled preset loader.
  static rust_config.ConfigExportPreset toConfig(ExportPresetModel model) {
    return rust_config.ConfigExportPreset(
      fields: {_presetPayloadKey: jsonEncode(model.toJson())},
      combinedFields: const [],
    );
  }
}

final bundledPresetServiceProvider = Provider<BundledPresetService>(
  (ref) => const BundledPresetService(),
);

/// Bundled presets for a catalog format, with whether each is already saved.
final bundledPresetStatusProvider = FutureProvider.autoDispose
    .family<List<BundledPresetStatus>, CatalogFmt?>(
      (ref, catalogFmt) => ref
          .watch(bundledPresetServiceProvider)
          .statuses(catalogFmt: catalogFmt),
    );

/// Every bundled preset, including those for each catalog format.
final allBundledPresetStatusProvider =
    FutureProvider.autoDispose<List<BundledPresetStatus>>(
      (ref) =>
          ref.watch(bundledPresetServiceProvider).statuses(allFormats: true),
    );
