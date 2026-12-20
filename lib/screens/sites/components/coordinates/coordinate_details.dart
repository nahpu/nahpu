part of '../coordinates.dart';

class CoordinateMenu extends ConsumerStatefulWidget {
  const CoordinateMenu({
    super.key,
    required this.coordinateId,
    required this.siteId,
    required this.coordinate,
  });

  final int coordinateId;
  final int siteId;
  final CoordinateData coordinate;

  @override
  CoordinateMenuState createState() => CoordinateMenuState();
}

class CoordinateMenuState extends ConsumerState<CoordinateMenu> {
  @override
  Widget build(BuildContext context) {
    return AdaptiveMenuButton<CoordinatePopUpMenuItems>(
      tooltip: context.l10n.siteCoordinateActions,
      icon: const Icon(Icons.more_vert),
      itemBuilder: _items,
      onSelected: _onSelected,
    );
  }

  List<AdaptiveMenuItem<CoordinatePopUpMenuItems>> _items() => [
    AdaptiveMenuItem(
      value: CoordinatePopUpMenuItems.edit,
      icon: Icons.edit_outlined,
      label: context.l10n.commonEdit,
    ),
    AdaptiveMenuItem(
      value: CoordinatePopUpMenuItems.qr,
      icon: Icons.qr_code_outlined,
      label: context.l10n.homeProjectShowQr,
      hasDividerBefore: true,
    ),
    AdaptiveMenuItem(
      value: CoordinatePopUpMenuItems.copy,
      icon: Icons.copy_outlined,
      label: context.l10n.siteCopy,
    ),
    AdaptiveMenuItem(
      value: CoordinatePopUpMenuItems.open,
      icon: Icons.open_in_browser_outlined,
      label: context.l10n.siteOpenInMap,
    ),
    AdaptiveMenuItem(
      value: CoordinatePopUpMenuItems.details,
      icon: Icons.info_outline,
      label: context.l10n.homeProjectDetails,
      hasDividerBefore: true,
    ),
  ];

  Future<void> _onSelected(CoordinatePopUpMenuItems item) async {
    switch (item) {
      case CoordinatePopUpMenuItems.details:
        _showDetails();
        break;
      case CoordinatePopUpMenuItems.edit:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => EditCoordinate(
              coordinateId: widget.coordinateId,
              siteId: widget.siteId,
              coordCtr: CoordinateCtrModel.fromData(widget.coordinate),
            ),
          ),
        );
        break;
      case CoordinatePopUpMenuItems.copy:
        await Clipboard.setData(ClipboardData(text: _latLong));
        if (context.mounted) {
          _showCopiedSnackBar();
        }
        break;
      case CoordinatePopUpMenuItems.open:
        await _launchGoogleMap();
        break;
      case CoordinatePopUpMenuItems.qr:
        showCoordinateQrDialog(context, widget.coordinate);
        break;
    }
  }

  void _showDetails() {
    final useHorizontalLayout = MediaQuery.sizeOf(context).width > 600.0;
    if (useHorizontalLayout) {
      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: Text(
              context.l10n.siteCoordinateDetails,
              textAlign: TextAlign.center,
            ),
            content: SizedBox(
              width: 880,
              height: 460,
              child: CoordinateDetails(coordinate: widget.coordinate),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.commonClose),
              ),
            ],
          );
        },
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) {
          return Container(
            width: double.infinity,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    context.l10n.siteCoordinateDetails,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(height: 2),
                Expanded(
                  child: CoordinateDetails(coordinate: widget.coordinate),
                ),
              ],
            ),
          );
        },
      );
    }
  }

  void _showCopiedSnackBar() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.siteCopiedToClipboard)));
  }

  Future<void> _launchGoogleMap() async {
    const host = 'www.google.com';
    const path = 'maps/search/';
    final queryParameters = {'api': '1', 'query': _latLong};
    Uri url = Uri.https(host, path, queryParameters);
    if (kDebugMode) print(url.toString());
    final error = context.l10n.associatedCouldNotOpen('$url');
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw error;
    }
  }

  String get _latLong {
    return '${widget.coordinate.decimalLatitude},'
        '${widget.coordinate.decimalLongitude}';
  }
}

class CoordinateDetails extends ConsumerStatefulWidget {
  const CoordinateDetails({super.key, required this.coordinate});

  final CoordinateData coordinate;

  @override
  CoordinateDetailsState createState() => CoordinateDetailsState();
}

class CoordinateDetailsState extends ConsumerState<CoordinateDetails> {
  String? _dmsLatitude;
  String? _dmsLongitude;

  String? _depthRangeLabel(BuildContext context) {
    final minimum = widget.coordinate.minimumDepthInMeters;
    final maximum = widget.coordinate.maximumDepthInMeters;
    final l10n = context.l10n;
    if (minimum != null && maximum != null) {
      return l10n.siteDepthRange(
        minimum.truncateZero(),
        maximum.truncateZero(),
      );
    }
    if (minimum != null) return l10n.siteDepthMinimum(minimum.truncateZero());
    if (maximum != null) return l10n.siteDepthMaximum(maximum.truncateZero());
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadDms();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final map = _CoordinateDetailMap(coordinate: widget.coordinate);
        final details = _buildDetails(context);
        if (constraints.maxWidth >= NahpuBreakpoints.compact) {
          final columns = Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: details),
              const SizedBox(width: NahpuSpacing.xl),
              Expanded(child: map),
            ],
          );
          return Padding(
            padding: const EdgeInsets.all(NahpuSpacing.md),
            child: constraints.hasBoundedHeight
                ? columns
                : SizedBox(height: _wideMapHeight, child: columns),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NahpuSpacing.xl,
                NahpuSpacing.md,
                NahpuSpacing.xl,
                0,
              ),
              child: SizedBox(height: _mapHeight, child: map),
            ),
            if (constraints.hasBoundedHeight)
              Expanded(child: details)
            else
              details,
          ],
        );
      },
    );
  }

  Widget _buildDetails(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildDetailRow(
            context,
            Icons.tag_outlined,
            context.l10n.projectStatsColumnName,
            widget.coordinate.nameId ?? context.l10n.siteNoName,
          ),
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.pin_drop_outlined,
            'Latitude',
            widget.coordinate.decimalLatitude != null
                ? '${widget.coordinate.decimalLatitude} (${_dmsLatitude ?? context.l10n.projectLoading})'
                : 'N/A',
          ),
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.pin_drop_outlined,
            'Longitude',
            widget.coordinate.decimalLongitude != null
                ? '${widget.coordinate.decimalLongitude} (${_dmsLongitude ?? context.l10n.projectLoading})'
                : 'N/A',
          ),
          if (widget.coordinate.endDecimalLatitude != null ||
              widget.coordinate.endDecimalLongitude != null) ...[
            const Divider(height: 16),
            _buildDetailRow(
              context,
              Icons.pin_drop_outlined,
              context.l10n.siteEndLatitude,
              widget.coordinate.endDecimalLatitude?.toString() ?? 'N/A',
            ),
            const Divider(height: 16),
            _buildDetailRow(
              context,
              Icons.pin_drop_outlined,
              context.l10n.siteEndLongitude,
              widget.coordinate.endDecimalLongitude?.toString() ?? 'N/A',
            ),
          ],
          if (widget.coordinate.verbatimCoordinateSystem != null) ...[
            const Divider(height: 16),
            _buildDetailRow(
              context,
              Icons.text_fields_outlined,
              context.l10n.siteOriginalCoordinate,
              [
                    widget.coordinate.verbatimLatitude,
                    widget.coordinate.verbatimLongitude,
                    widget.coordinate.verbatimCoordinates,
                  ]
                  .whereType<String>()
                  .where((value) => value.isNotEmpty)
                  .join(', '),
            ),
            const Divider(height: 16),
            _buildDetailRow(
              context,
              Icons.grid_on_outlined,
              context.l10n.siteOriginalFormat,
              widget.coordinate.verbatimCoordinateSystem!,
            ),
          ],
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.landscape_outlined,
            'Elevation',
            widget.coordinate.elevationInMeter != null
                ? '${widget.coordinate.elevationInMeter?.truncateZero()} m'
                : 'N/A',
          ),
          if (_depthRangeLabel(context) case final depth?) ...[
            const Divider(height: 16),
            _buildDetailRow(
              context,
              Icons.water_outlined,
              context.l10n.siteDepth,
              depth,
            ),
          ],
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.map_outlined,
            'Datum',
            widget.coordinate.datum ?? 'N/A',
          ),
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.circle_outlined,
            context.l10n.siteUncertainty,
            widget.coordinate.uncertaintyInMeters != null &&
                    widget.coordinate.uncertaintyInMeters != 0
                ? '±${widget.coordinate.uncertaintyInMeters} m'
                : 'N/A',
          ),
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.settings_input_antenna_outlined,
            'GPS Unit',
            widget.coordinate.gpsUnit != null &&
                    widget.coordinate.gpsUnit!.isNotEmpty
                ? widget.coordinate.gpsUnit!
                : 'N/A',
          ),
          const Divider(height: 16),
          _buildDetailRow(
            context,
            Icons.notes_outlined,
            context.l10n.labelEnvironmentalNotes,
            widget.coordinate.notes != null &&
                    widget.coordinate.notes!.isNotEmpty
                ? widget.coordinate.notes!
                : '',
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            size: 22,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadDms() async {
    final lat = widget.coordinate.decimalLatitude;
    final lon = widget.coordinate.decimalLongitude;
    if (lat != null && lon != null) {
      try {
        final dmsLat = await ddToDms(dd: lat, axis: CoordinateAxis.latitude);
        final dmsLon = await ddToDms(dd: lon, axis: CoordinateAxis.longitude);
        if (mounted) {
          setState(() {
            _dmsLatitude = _formatDms(dmsLat);
            _dmsLongitude = _formatDms(dmsLon);
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _dmsLatitude = 'N/A';
            _dmsLongitude = 'N/A';
          });
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _dmsLatitude = 'N/A';
          _dmsLongitude = 'N/A';
        });
      }
    }
  }

  String _formatDms(DmsCoordinateFfi dms) {
    String dir = _formatDirection(dms.direction);
    return '${dms.degrees}°${dms.minutes}\'${dms.seconds.toStringAsFixed(1)}" $dir';
  }

  String _formatDirection(CardinalDirection direction) {
    switch (direction) {
      case CardinalDirection.north:
        return 'N';
      case CardinalDirection.south:
        return 'S';
      case CardinalDirection.east:
        return 'E';
      case CardinalDirection.west:
        return 'W';
    }
  }
}

/// Height of the detail map when the layout stacks it above the details.
const double _mapHeight = 220;

/// Height of the two-column layout when its parent leaves the height unbounded.
const double _wideMapHeight = 320;

class _CoordinateDetailMap extends StatelessWidget {
  const _CoordinateDetailMap({required this.coordinate});

  final CoordinateData coordinate;

  @override
  Widget build(BuildContext context) {
    final name = coordinate.nameId?.trim() ?? '';
    final point = CoordinateMapPoint(
      id: coordinate.id ?? 0,
      name: name.isNotEmpty ? name : context.l10n.siteUnnamedCoordinate,
      latitude: coordinate.decimalLatitude,
      longitude: coordinate.decimalLongitude,
    );
    final endLatitude = coordinate.endDecimalLatitude;
    final endLongitude = coordinate.endDecimalLongitude;
    final points = [
      point,
      if (endLatitude != null && endLongitude != null)
        CoordinateMapPoint(
          id: -(point.id == 0 ? 1 : point.id),
          name: name.isNotEmpty
              ? context.l10n.siteCoordinateEndName(name)
              : context.l10n.siteEndOfSample,
          latitude: endLatitude,
          longitude: endLongitude,
        ),
    ];
    return CoordinateLocationMap(
      points: points,
      selectedPointId: point.id,
      onPointSelected: (_) {},
    );
  }
}
