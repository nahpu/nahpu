import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nahpu/screens/shared/actions/buttons.dart';
import 'package:nahpu/screens/shared/forms/fields.dart';
import 'package:nahpu/screens/shared/forms/forms.dart';
import 'package:nahpu/screens/shared/layout/layout.dart';
import 'package:nahpu/services/common/utility_services.dart';
import 'package:nahpu/services/database/database.dart';
import 'package:nahpu/services/localization/l10n.dart';
import 'package:nahpu/services/providers/settings.dart';
import 'package:nahpu/services/providers/specimens.dart';
import 'package:nahpu/services/settings/controlled_vocabulary_services.dart';
import 'package:nahpu/services/specimens/preparation_history_services.dart';
import 'package:nahpu/services/types/controllers.dart';
import 'package:nahpu/styles/design_tokens.dart';

/// Tallest the entry list grows before it scrolls inside the card.
const double _maxHistoryListHeight = 254;

/// The dated preparation steps of a specimen, stored in `preparationHistory`.
class PreparationHistoryFields extends ConsumerWidget {
  const PreparationHistoryFields({
    super.key,
    required this.specimenUuid,
    required this.useHorizontalLayout,
  });

  final bool useHorizontalLayout;
  final String specimenUuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(preparationHistoryProvider(specimenUuid));
    return FormCard(
      title: context.l10n.specimenPreparationHistory,
      child: entries.when(
        data: (data) => data.isEmpty
            ? EmptyPreparationHistory(specimenUuid: specimenUuid)
            : PreparationHistoryList(specimenUuid: specimenUuid, entries: data),
        loading: () => const Padding(
          padding: EdgeInsets.all(NahpuSpacing.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => Padding(
          padding: const EdgeInsets.all(NahpuSpacing.lg),
          child: Text(context.l10n.specimenPreparationLoadError),
        ),
      ),
    );
  }
}

class PreparationHistoryList extends StatefulWidget {
  const PreparationHistoryList({
    super.key,
    required this.specimenUuid,
    required this.entries,
  });

  final String specimenUuid;
  final List<PreparationHistoryData> entries;

  @override
  State<PreparationHistoryList> createState() => _PreparationHistoryListState();
}

class _PreparationHistoryListState extends State<PreparationHistoryList> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _maxHistoryListHeight),
          // The card paints a tinted box; a transparent Material keeps the
          // tiles' ink above it.
          child: Material(
            type: MaterialType.transparency,
            child: CommonScrollbar(
              scrollController: _scrollController,
              child: ListView.builder(
                shrinkWrap: true,
                controller: _scrollController,
                itemCount: widget.entries.length,
                itemBuilder: (context, index) => PreparationHistoryTile(
                  specimenUuid: widget.specimenUuid,
                  entry: widget.entries[index],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: NahpuSpacing.sm),
        AddPreparationHistoryButton(specimenUuid: widget.specimenUuid),
        const SizedBox(height: NahpuSpacing.sm),
      ],
    );
  }
}

class EmptyPreparationHistory extends StatelessWidget {
  const EmptyPreparationHistory({super.key, required this.specimenUuid});

  final String specimenUuid;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NahpuSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.specimenPreparationHistoryEmpty,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: NahpuSpacing.sm),
          AddPreparationHistoryButton(specimenUuid: specimenUuid),
        ],
      ),
    );
  }
}

/// Adds a preparation step, or edits [entry] when it is set.
class PreparationHistoryForm extends ConsumerStatefulWidget {
  const PreparationHistoryForm({
    super.key,
    required this.specimenUuid,
    this.entry,
  });

  final String specimenUuid;
  final PreparationHistoryData? entry;

  @override
  PreparationHistoryFormState createState() => PreparationHistoryFormState();
}

class PreparationHistoryFormState
    extends ConsumerState<PreparationHistoryForm> {
  late final PreparationHistoryCtrModel _prepHistoryCtr = widget.entry == null
      ? PreparationHistoryCtrModel.empty()
      : PreparationHistoryCtrModel.fromData(widget.entry!);
  bool _isSaving = false;

  @override
  void dispose() {
    _prepHistoryCtr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isEditing = widget.entry != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing
              ? l10n.specimenPreparationStepEditTitle
              : l10n.specimenPreparationStepAddTitle,
        ),
        automaticallyImplyLeading: false,
        actions: [
          if (isEditing)
            IconButton(
              tooltip: l10n.commonDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _isSaving ? null : _confirmDelete,
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ScrollableConstrainedLayout(
            child: Column(
              children: [
                FormSection(
                  title: l10n.specimenPreparationStep,
                  child: Column(
                    children: [
                      PreparationDate(prepHistoryCtr: _prepHistoryCtr),
                      PreparationMethodField(prepHistoryCtr: _prepHistoryCtr),
                      PreparationNoteField(prepHistoryCtr: _prepHistoryCtr),
                    ],
                  ),
                ),
                const SizedBox(height: NahpuSpacing.lg),
                FormButton(
                  isEditing: isEditing,
                  onSubmitted: _isSaving ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final services = PreparationHistoryServices(ref: ref);
    final id = _prepHistoryCtr.id;
    final date = _prepHistoryCtr.prepDateCtr.date;
    final method = _prepHistoryCtr.prepMethodCtr;
    final notes = _prepHistoryCtr.prepNoteCtr.text;
    try {
      if (id == null) {
        await services.addEntry(
          widget.specimenUuid,
          date: date,
          method: method,
          notes: notes,
        );
      } else {
        await services.updateEntry(
          widget.specimenUuid,
          id,
          date: date,
          method: method,
          notes: notes,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _confirmDelete() {
    final id = _prepHistoryCtr.id;
    if (id == null) return;
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => DeleteAlerts(
        title: l10n.specimenPreparationDeleteTitle,
        deletePrompt: l10n.specimenPreparationDeletePrompt,
        onDelete: () async {
          await PreparationHistoryServices(
            ref: ref,
          ).deleteEntry(widget.specimenUuid, id);
          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          if (mounted) Navigator.of(context).pop();
        },
      ),
    );
  }
}

/// Picks the method from the preparation history vocabulary in settings.
class PreparationMethodField extends ConsumerStatefulWidget {
  const PreparationMethodField({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  ConsumerState<PreparationMethodField> createState() =>
      _PreparationMethodFieldState();
}

class _PreparationMethodFieldState
    extends ConsumerState<PreparationMethodField> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = widget.prepHistoryCtr.prepMethodCtr;
    final available =
        ref
            .watch(
              effectiveUserDefinedFieldProvider(
                preparationHistoryMethodPrefKey,
              ),
            )
            .asData
            ?.value ??
        const <String>[];
    final options = includeCurrentVocabularyValue(available, current);
    return DropdownButtonFormField<String?>(
      key: ValueKey(options.join('\u0000')),
      isExpanded: true,
      initialValue: current,
      decoration: InputDecoration(
        labelText: l10n.specimenPreparationMethod,
        hintText: l10n.specimenPreparationMethodHint,
      ),
      items: options
          .map(
            (value) => DropdownMenuItem(
              value: value,
              child: CommonDropdownText(text: value),
            ),
          )
          .toList(),
      onChanged: (String? newValue) {
        setState(() => widget.prepHistoryCtr.prepMethodCtr = newValue);
      },
    );
  }
}

class PreparationDate extends StatelessWidget {
  const PreparationDate({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  Widget build(BuildContext context) {
    return CommonDateField(
      labelText: context.l10n.specimenPreparationDate,
      hintText: context.l10n.specimenPreparationDateHint,
      controller: prepHistoryCtr.prepDateCtr,
      initialDate: prepHistoryCtr.prepDateCtr.dateTime ?? DateTime.now(),
      lastDate: DateTime.now(),
      onTap: () {},
      onClear: () {},
    );
  }
}

class PreparationNoteField extends StatelessWidget {
  const PreparationNoteField({super.key, required this.prepHistoryCtr});

  final PreparationHistoryCtrModel prepHistoryCtr;

  @override
  Widget build(BuildContext context) {
    return CommonTextField(
      controller: prepHistoryCtr.prepNoteCtr,
      maxLines: 2,
      labelText: context.l10n.specimenPreparationNotes,
      hintText: context.l10n.specimenPreparationNotesHint,
      isLastField: true,
    );
  }
}

class PreparationHistoryTile extends StatelessWidget {
  const PreparationHistoryTile({
    super.key,
    required this.specimenUuid,
    required this.entry,
  });

  final String specimenUuid;
  final PreparationHistoryData entry;

  @override
  Widget build(BuildContext context) {
    final notes = entry.preparationNotes ?? '';
    final dateText = dateStdToDateDisplay(entry.preparationDate) ?? '';
    return ListTile(
      title: Text(
        entry.preparationMethod ??
            context.l10n.specimenPreparationUnknownMethod,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [dateText, notes].where((value) => value.isNotEmpty).join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              PreparationHistoryForm(specimenUuid: specimenUuid, entry: entry),
        ),
      ),
    );
  }
}

class AddPreparationHistoryButton extends StatelessWidget {
  const AddPreparationHistoryButton({super.key, required this.specimenUuid});

  final String specimenUuid;

  @override
  Widget build(BuildContext context) {
    return PrimaryButton(
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => PreparationHistoryForm(specimenUuid: specimenUuid),
          ),
        );
      },
      label: context.l10n.specimenPreparationHistoryAddStep,
      icon: Icons.add,
    );
  }
}
