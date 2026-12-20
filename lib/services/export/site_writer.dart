import 'dart:io';
import 'dart:convert';

import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/export/common.dart';
import 'package:nahpu/services/export/media_writer.dart';
import 'package:nahpu/services/common/io_services.dart';
import 'package:nahpu/services/sites/site_services.dart';
import 'package:nahpu/services/types/export.dart';
import 'package:nahpu/services/types/geography.dart';
import 'package:nahpu/src/rust/api/export.dart';

class SiteWriterServices extends AppServices {
  const SiteWriterServices({
    required super.ref,
    this.useFieldNamesOnly = false,
    this.selectedColumns,
    this.customColumnNames,
  });

  final bool useFieldNamesOnly;
  final List<String>? selectedColumns;
  final Map<String, String>? customColumnNames;

  /// Columns of the site export, in order.
  static const List<String> header = [...siteExportList, 'media::media'];

  Future<void> writeSiteDelimited(File filePath, ExportFmt format) async {
    List<Map<String, dynamic>> jsonList = [];

    for (var content in await getSiteRows()) {
      Map<String, dynamic> row = {};
      for (int i = 0; i < header.length; i++) {
        if (selectedColumns == null || selectedColumns!.contains(header[i])) {
          String key = customColumnNames?.containsKey(header[i]) == true
              ? customColumnNames![header[i]]!
              : useFieldNamesOnly
              ? header[i].split('::').last
              : header[i];
          row[key] = content[i];
        }
      }
      jsonList.add(row);
    }

    String jsonContent = jsonEncode(jsonList);
    List<String> filteredHeader = selectedColumns == null
        ? header
        : header.where((h) => selectedColumns!.contains(h)).toList();

    final writer = RecordWriter(
      jsonContent: jsonContent,
      outputPath: filePath.path,
      columnNames: customColumnNames != null
          ? filteredHeader.map((e) => customColumnNames![e] ?? e).toList()
          : useFieldNamesOnly
          ? filteredHeader.map((e) => e.split('::').last).toList()
          : filteredHeader,
      exportFormat: format.name,
      concatenateMultiEntries: true,
    );
    await writer.write();
  }

  /// One row per project site, aligned with [header].
  Future<List<List<String>>> getSiteRows() async {
    List<SiteRecord> siteList = await SiteServices(ref: ref).getAllSites();
    List<List<String>> rows = [];
    for (var site in siteList) {
      rows.add(await getSiteRow(site.id));
    }
    return rows;
  }

  /// One site's export row, aligned with [header].
  Future<List<String>> getSiteRow(int siteId) async {
    List<String> siteDetails = await getSiteDetails(siteId);
    String mediaDetails = await _getSiteMedia(siteId);
    return [...siteDetails, mediaDetails];
  }

  Future<String> _getSiteMedia(int? siteID) async {
    String mediaDetails = await MediaWriterServices(
      ref: ref,
    ).getSiteMedias(siteID);

    return mediaDetails;
  }

  Future<List<String>> getSiteDetails(int? siteID) async {
    int emptySite = siteExportList.length;
    if (siteID == null) {
      return List.filled(emptySite, '');
    } else {
      SiteRecord? data = await _getSiteData(siteID);
      if (data == null) {
        return List.filled(emptySite, '');
      } else {
        final attribute = await SiteServices(ref: ref).getSiteAttribute(siteID);
        final fossil = await FossilSiteServices(ref: ref).getFossilSite(siteID);
        final fossilJson = fossil?.toJson() ?? const <String, dynamic>{};
        String verbatimLocality = _createVerbatimLocality(data);

        List<String> siteDelimited = _getSiteDelimited(data);
        String coordinates = await getCoordinates(siteID);
        List<String> siteDetails = [
          data.siteID.toString(),
          attribute?.habitatType ?? '',
          attribute?.microhabitat ?? '',
          attribute?.habitatCondition ?? '',
          attribute?.habitatDescription ?? '',
          attribute?.canopyCover ?? '',
          ...siteDelimited,
          verbatimLocality,
          coordinates,
          for (final field in fossilSiteExportList)
            fossilJson[field.split('::').last]?.toString() ?? '',
        ];
        return siteDetails;
      }
    }
  }

  Future<String> getVerbatimLocality(int? siteID) async {
    if (siteID == null) {
      return '';
    } else {
      SiteRecord? data = await _getSiteData(siteID);
      if (data == null) {
        return '';
      } else {
        String verbatimLocality = _createVerbatimLocality(data);
        return verbatimLocality;
      }
    }
  }

  Future<SiteRecord?> _getSiteData(int? siteID) async {
    return await SiteServices(ref: ref).getSite(siteID);
  }

  Future<String> getCoordinates(int? siteID) async {
    if (siteID == null) {
      return '';
    }
    List<CoordinateData> coordinateList = await CoordinateServices(
      ref: ref,
    ).getCoordinatesBySiteID(siteID);
    String coordinateDetails = coordinateList
        .map((e) => _getCoordinateData(e).join())
        .join(writerSeparator);

    return coordinateDetails;
  }

  Future<List<String>> getCoordinateById(int? coordinateId) async {
    if (coordinateId == null) {
      return [''];
    }
    CoordinateData? data = await CoordinateServices(
      ref: ref,
    ).getCoordinateById(coordinateId);
    return formatCoordinate(data);
  }

  List<String> formatCoordinate(CoordinateData? data) {
    if (data == null) {
      return [''];
    }
    return _getCoordinateData(data);
  }

  List<String> _getCoordinateData(CoordinateData data) {
    String nameId = data.nameId != null ? '${data.nameId};' : 'No name';
    String latLong =
        data.decimalLatitude != null && data.decimalLongitude != null
        ? '${data.decimalLatitude},${data.decimalLongitude};'
        : 'Unknown Lat/Long;';
    String elevation =
        data.elevationInMeter != null || data.elevationInMeter == 0
        ? '${data.elevationInMeter}m;'
        : 'Unknown elevation;';
    String uncertainty =
        data.uncertaintyInMeters != null || data.uncertaintyInMeters == 0
        ? '${data.uncertaintyInMeters}m;'
        : 'Unknown uncertainty;';
    String datum = data.datum != null ? '${data.datum};' : 'Unknown datum;';
    String gpsUnit = data.gpsUnit != null
        ? '${data.gpsUnit}'
        : 'Unknown GPS unit';
    final notes = data.notes?.isNotEmpty == true ? '${data.notes}' : '';
    return [nameId, latLong, elevation, uncertainty, datum, gpsUnit, notes];
  }

  List<String> _getSiteDelimited(SiteRecord data) {
    String country = data.country != null ? '${data.country}' : '';
    String islandGroup = data.islandGroup ?? '';
    String stateProvince = data.stateProvince != null
        ? '${data.stateProvince}'
        : '';
    String county = data.county != null ? '${data.county}' : '';
    String municipality = data.municipality != null
        ? '${data.municipality}'
        : '';
    String specificLocality = data.locality != null
        ? data.locality!.trim()
        : '';
    String siteRemark = data.remark != null ? '${data.remark}' : '';
    return [
      country,
      islandGroup,
      stateProvince,
      county,
      municipality,
      specificLocality,
      siteRemark,
    ];
  }

  String _createVerbatimLocality(SiteRecord data) {
    String country = data.country != null ? '${data.country}: ' : '';
    String stateProvince = data.stateProvince != null
        ? '${data.stateProvince}; '
        : '';
    String county = data.county != null ? '${data.county}; ' : '';
    String municipality = data.municipality != null
        ? '${data.municipality}; '
        : '';
    String specificLocality = data.locality != null
        ? data.locality!.trim()
        : '';
    return '$country$stateProvince$county$municipality$specificLocality';
  }
}
