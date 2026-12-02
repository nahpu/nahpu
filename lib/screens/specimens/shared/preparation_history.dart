import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nahpu/services/types/controllers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/screens/shared/forms/fields.dart';
import 'package:nahpu/screens/shared/forms/forms.dart';
import 'package:nahpu/screens/shared/layout/layout.dart';

class PreparationHistoryFields extends ConsumerStatefulWidget {
  const PreparationHistoryFields({
    super.key,
    required this.specimenUuid,
    required this.useHorizontalLayout,
  });

  final bool useHorizontalLayout;
  final String specimenUuid;

  @override
  PreparationHistoryFieldsState createState() =>
      PreparationHistoryFieldsState();
}

class PreparationHistoryFieldsState
    extends ConsumerState<PreparationHistoryFields> {
  final _prepHistoryCtr = PreparationHistoryCtrModel.empty();

  @override
  void dispose() {
    _prepHistoryCtr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormCard(
      title: 'Preparation History',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AdaptiveLayout(
            useHorizontalLayout: widget.useHorizontalLayout,
            children: [
              PreparationDate(prepHistoryCtr: _prepHistoryCtr),
              PreparationMethodField(prepHistoryCtr: _prepHistoryCtr),
            ],
          ),
          CommonPadding(
            child: PreparationNoteField(prepHistoryCtr: _prepHistoryCtr),
          ),
        ],
      ),
    );
  }
}

class PreparationMethodField extends ConsumerWidget {
  const PreparationMethodField({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DropdownButtonFormField<String?>(
      initialValue: prepHistoryCtr.prepMethodCtr,
      decoration: const InputDecoration(
        labelText: 'Preparation method',
        hintText: 'Enter preparation method',
      ),
      items: defaultPreparationMethod
          .map(
            (e) => DropdownMenuItem(
              value: e,
              child: CommonDropdownText(text: e),
            ),
          )
          .toList(),
      onChanged: (String? newValue) {
        prepHistoryCtr.prepMethodCtr = newValue;
      },
    );
  }
}

class PreparationDate extends ConsumerWidget {
  const PreparationDate({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CommonDateField(
      labelText: 'Preparation date',
      hintText: 'Enter date',
      controller: prepHistoryCtr.prepDateCtr,
      initialDate: DateTime.now(),
      lastDate: DateTime.now(),
      onTap: () {},
      onClear: () {},
    );
  }
}

class PreparationNoteField extends ConsumerWidget {
  const PreparationNoteField({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextField(
      controller: prepHistoryCtr.prepNoteCtr,
      decoration: const InputDecoration(
        labelText: 'Prep. notes',
        hintText: 'Enter notes on this preparation step',
      ),
    );
  }
}
