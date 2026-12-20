import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/types/controllers.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/screens/shared/common/common.dart';
import 'package:nahpu/screens/shared/layout/layout.dart';
import 'package:nahpu/screens/specimens/invertebrates/attributes.dart';
import 'package:nahpu/screens/specimens/birds/attributes.dart';
import 'package:nahpu/screens/specimens/mammalian/attributes.dart';
import 'package:nahpu/screens/specimens/herpetofauna/attributes.dart';
import 'package:nahpu/screens/specimens/fishes/attributes.dart';
import 'package:nahpu/screens/specimens/fossils/attributes.dart';
import 'package:nahpu/screens/specimens/shared/capture_records.dart';
import 'package:nahpu/screens/specimens/shared/general_records.dart';
import 'package:nahpu/screens/specimens/shared/media.dart';
import 'package:nahpu/screens/specimens/shared/preparation_history.dart';
import 'package:nahpu/screens/specimens/shared/specimen_parts.dart';
import 'package:nahpu/screens/specimens/shared/taxonomy.dart';
import 'package:nahpu/styles/catalog_pages.dart';

class MainForms extends ConsumerStatefulWidget {
  const MainForms({
    super.key,
    required this.catalogFmt,
    required this.specimenUuid,
    required this.specimenCtr,
  });

  final CatalogFmt catalogFmt;
  final String specimenUuid;
  final SpecimenFormCtrModel specimenCtr;

  @override
  MainFormsState createState() => MainFormsState();
}

class MainFormsState extends ConsumerState<MainForms> {
  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPaleoCatalogFmt = ref
        .watch(catalogFmtNotifierProvider)
        .when(
          data: (format) => format == CatalogFmt.paleontology,
          loading: () => false,
          error: (_, _) => false,
        );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        bool useHorizontalLayout = c.maxWidth > 600;
        return FocusDetectedLayout(
          children: [
            AdaptiveMainLayout(
              useHorizontalLayout: useHorizontalLayout,
              height: topSpecimenRecordHeight,
              children: [
                GeneralRecordField(
                  specimenUuid: widget.specimenUuid,
                  specimenCtr: widget.specimenCtr,
                  useHorizontalLayout: useHorizontalLayout,
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TaxonomicForm(
                      useHorizontalLayout: useHorizontalLayout,
                      specimenUuid: widget.specimenUuid,
                    ),
                    if (!isPaleoCatalogFmt)
                      CaptureRecordFields(
                        specimenUuid: widget.specimenUuid,
                        useHorizontalLayout: useHorizontalLayout,
                        specimenCtr: widget.specimenCtr,
                      ),
                    if (isPaleoCatalogFmt)
                      PreparationHistoryFields(
                        specimenUuid: widget.specimenUuid,
                        useHorizontalLayout: useHorizontalLayout,
                      ),
                  ],
                ),
              ],
            ),
            AdaptiveMainLayout(
              useHorizontalLayout: useHorizontalLayout,
              height: bottomSpecimenRecordHeight,
              children: [
                SpecimenAttributeForms(
                  catalogFmt: widget.catalogFmt,
                  specimenUuid: widget.specimenUuid,
                  useHorizontalLayout: useHorizontalLayout,
                ),
                PartDataForm(
                  specimenUuid: widget.specimenUuid,
                  catalogFmt: widget.catalogFmt,
                ),
              ],
            ),
            SpecimenMediaForm(specimenUuid: widget.specimenUuid),
            const BottomPadding(),
          ],
        );
      },
    );
  }
}

class SpecimenAttributeForms extends StatelessWidget {
  const SpecimenAttributeForms({
    super.key,
    required this.catalogFmt,
    required this.specimenUuid,
    required this.useHorizontalLayout,
  });

  final CatalogFmt catalogFmt;
  final String specimenUuid;
  final bool useHorizontalLayout;

  @override
  Widget build(BuildContext context) {
    switch (catalogFmt) {
      case CatalogFmt.ornithology:
        return BirdAttributeForms(
          useHorizontalLayout: useHorizontalLayout,
          specimenUuid: specimenUuid,
        );
      case CatalogFmt.mammalogy:
        return MammalAttributeForms(
          useHorizontalLayout: useHorizontalLayout,
          specimenUuid: specimenUuid,
        );
      case CatalogFmt.herpetology:
        return HerpAttributeForms(
          useHorizontalLayout: useHorizontalLayout,
          specimenUuid: specimenUuid,
        );
      case CatalogFmt.invertebrateZoology:
      case CatalogFmt.aquaticInvertebrates:
        return InvertebrateAttributeForms(
          useHorizontalLayout: useHorizontalLayout,
          specimenUuid: specimenUuid,
        );
      case CatalogFmt.paleontology:
        return FossilAttributeForms(
          useHorizontalLayout: useHorizontalLayout,
          specimenUuid: specimenUuid,
        );
      case CatalogFmt.ichthyology:
        return FishAttributeForms(
          useHorizontalLayout: useHorizontalLayout,
          specimenUuid: specimenUuid,
        );
    }
  }
}
