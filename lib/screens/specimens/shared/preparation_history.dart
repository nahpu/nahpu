import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nahpu/services/types/controllers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nahpu/services/types/specimens.dart';
import 'package:nahpu/screens/shared/actions/buttons.dart';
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
  final List<PreparationHistoryCtrModel> _prepHistoryEntries = [];
  @override
  void dispose() {
    for (final ctr in _prepHistoryEntries) {
      ctr.dispose();
    }
    super.dispose();
  }

  void _addEntry(PreparationHistoryCtrModel ctr) {
    setState(() {
      _prepHistoryEntries.add(ctr);
    });
  }

  @override
  Widget build(BuildContext context) {
    ScrollController scrollController = ScrollController();
    return FormCard(
      title: 'Preparation History',
      child: SizedBox(
        height: 254,
        child: _prepHistoryEntries.isEmpty
            ? EmptyPreparationHistory(onEntryAdded: _addEntry)
            : Column(
                mainAxisAlignment: MainAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: CommonScrollbar(
                      scrollController: scrollController,
                      child: ListView.builder(
                        shrinkWrap: true,
                        controller: scrollController,
                        itemCount: _prepHistoryEntries.length,
                        itemBuilder: (context, index) {
                          return PreparationHistoryTile(
                            prepHistoryCtr: _prepHistoryEntries[index],
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  AddPreparationHistoryButton(onEntryAdded: _addEntry),
                ],
              ),
      ),
    );
  }
}

class EmptyPreparationHistory extends StatelessWidget {
  const EmptyPreparationHistory({super.key, required this.onEntryAdded});

  final ValueChanged<PreparationHistoryCtrModel> onEntryAdded;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text('No history entry added'),
        const SizedBox(height: 8),
        AddPreparationHistoryButton(onEntryAdded: onEntryAdded),
      ],
    );
  }
}

class NewPreparationHistory extends ConsumerStatefulWidget {
  const NewPreparationHistory({super.key, required this.onEntryAdded});

  final ValueChanged<PreparationHistoryCtrModel> onEntryAdded;

  @override
  NewPreparationHistoryState createState() => NewPreparationHistoryState();
}

class NewPreparationHistoryState extends ConsumerState<NewPreparationHistory> {
  final _prepHistoryCtr = PreparationHistoryCtrModel.empty();
  bool _isSaved = false;

  @override
  void dispose() {
    if (!_isSaved) _prepHistoryCtr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Entry'),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: ScrollableConstrainedLayout(
          child: Column(
            children: [
              FormSection(
                title: 'Preparation step',
                child: Column(
                  children: [
                    PreparationDate(prepHistoryCtr: _prepHistoryCtr),
                    PreparationMethodField(prepHistoryCtr: _prepHistoryCtr),
                    PreparationNoteField(prepHistoryCtr: _prepHistoryCtr),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FormButton(
                isEditing: false,
                onSubmitted: () {
                  _isSaved = true;
                  widget.onEntryAdded(_prepHistoryCtr);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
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
    return CommonTextField(
      controller: prepHistoryCtr.prepNoteCtr,
      maxLines: 2,
      labelText: 'Preparation notes',
      hintText: 'Enter notes on the preparation step',
      isLastField: true,
    );
  }
}

class PreparationHistoryTile extends StatelessWidget {
  const PreparationHistoryTile({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  Widget build(BuildContext context) {
    final prepNote = prepHistoryCtr.prepNoteCtr.text;
    return ListTile(
      title: Text(prepHistoryCtr.prepMethodCtr ?? 'Unknown method'),
      subtitle: Text(prepHistoryCtr.prepDateCtr.text),
      trailing: prepNote.isEmpty
          ? null
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                prepNote,
                maxLines: 2,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
              ),
            ),
    );
  }
}

class AddPreparationHistoryButton extends StatelessWidget {
  const AddPreparationHistoryButton({super.key, required this.onEntryAdded});

  final ValueChanged<PreparationHistoryCtrModel> onEntryAdded;

  @override
  Widget build(BuildContext context) {
    return PrimaryButton(
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                NewPreparationHistory(onEntryAdded: onEntryAdded),
          ),
        );
      },
      label: 'Add entry',
      icon: Icons.add,
    );
  }
}
