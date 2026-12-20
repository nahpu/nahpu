import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nahpu/services/record_exchange/coordinate_exchange_service.dart';
import 'package:nahpu/services/database/coordinate_queries.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/types/coordinate_import.dart';

void main() {
  test('coordinate QR payload round-trips every persisted field', () {
    const coordinate = CoordinateData(
      id: 8,
      nameId: 'Camp A',
      decimalLatitude: 12.3,
      decimalLongitude: -45.6,
      elevationInMeter: 78,
      endDecimalLatitude: 12.4,
      endDecimalLongitude: -45.5,
      minimumDepthInMeters: 5,
      maximumDepthInMeters: 40,
      datum: 'WGS84',
      uncertaintyInMeters: 4,
      gpsUnit: 'GPS 1',
      notes: 'ridge',
      siteID: 9,
    );

    final decoded = CoordinateExchangeService.decodeQr(
      CoordinateExchangeService.encodeQr(coordinate),
    );

    expect(decoded.toJson(), coordinate.toJson());
    expect(decoded.endDecimalLatitude, 12.4);
    expect(decoded.endDecimalLongitude, -45.5);
    expect(decoded.minimumDepthInMeters, 5);
    expect(decoded.maximumDepthInMeters, 40);
  });

  test('coordinate QR without aquatic fields still decodes', () {
    final decoded = CoordinateExchangeService.decodeQr(
      '{"nahpu_coordinate":1,"data":{"id":1,"nameId":"Camp",'
      '"decimalLatitude":1.5,"decimalLongitude":2.5}}',
    );

    expect(decoded.endDecimalLatitude, isNull);
    expect(decoded.minimumDepthInMeters, isNull);
  });

  test('coordinate QR rejects an incomplete or invalid end position', () {
    for (final end in [
      '"endDecimalLatitude":12.4',
      '"endDecimalLongitude":-45.5',
      '"endDecimalLatitude":95.0,"endDecimalLongitude":-45.5',
    ]) {
      expect(
        () => CoordinateExchangeService.decodeQr(
          '{"nahpu_coordinate":1,"data":{"id":1,'
          '"decimalLatitude":12.3,"decimalLongitude":-45.6,$end}}',
        ),
        throwsFormatException,
        reason: end,
      );
    }
  });

  test('coordinate QR rejects an invalid depth range', () {
    for (final depth in [
      '"minimumDepthInMeters":40.0,"maximumDepthInMeters":5.0',
      '"minimumDepthInMeters":-1.0',
      '"maximumDepthInMeters":-3.0',
    ]) {
      expect(
        () => CoordinateExchangeService.decodeQr(
          '{"nahpu_coordinate":1,"data":{"id":1,'
          '"decimalLatitude":12.3,"decimalLongitude":-45.6,$depth}}',
        ),
        throwsFormatException,
        reason: depth,
      );
    }
  });

  test('coordinate QR rejects unsupported payload versions', () {
    expect(
      () => CoordinateExchangeService.decodeQr(
        '{"nahpu_coordinate":2,"data":{}}',
      ),
      throwsFormatException,
    );
  });

  test('coordinate export filename is sanitized with an id fallback', () {
    expect(
      CoordinateExchangeService.defaultFileName(
        const CoordinateData(id: 4, nameId: '  Camp / Ridge.geojson  '),
      ),
      'camp-ridge',
    );
    expect(
      CoordinateExchangeService.defaultFileName(
        const CoordinateData(id: 17, nameId: '***'),
      ),
      'coordinate-17',
    );
    expect(
      CoordinateExchangeService.defaultCoordinatesFileName(),
      'coordinates',
    );
  });

  test('coordinate file imports use the configured default datum', () {
    final companions = CoordinateExchangeService.companionsForSite(
      const [
        CoordinateImportRecord(
          nameId: 'Imported coordinate',
          decimalLatitude: 12.3,
          decimalLongitude: 45.6,
          gpsUnit: 'Garmin 64s',
          notes: 'Ridge waypoint',
        ),
      ],
      9,
      defaultDatum: 'NAD83',
    );

    expect(companions.single.datum, const Value('NAD83'));
    expect(companions.single.gpsUnit, const Value('Garmin 64s'));
    expect(companions.single.notes, const Value('Ridge waypoint'));
  });

  test('project coordinate query excludes other projects', () async {
    final database = Database.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(database.close);
    final siteA = await database
        .into(database.site)
        .insert(const SiteCompanion(projectUuid: Value('project-a')));
    final siteB = await database
        .into(database.site)
        .insert(const SiteCompanion(projectUuid: Value('project-b')));
    await database
        .into(database.coordinate)
        .insert(
          CoordinateCompanion(nameId: const Value('A'), siteID: Value(siteA)),
        );
    await database
        .into(database.coordinate)
        .insert(
          CoordinateCompanion(nameId: const Value('B'), siteID: Value(siteB)),
        );

    final coordinates = await CoordinateQuery(
      database,
    ).getCoordinatesByProject('project-a');

    expect(coordinates.map((coordinate) => coordinate.nameId), ['A']);
  });
}
